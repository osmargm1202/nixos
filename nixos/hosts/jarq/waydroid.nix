# Android TV (Waydroid) on Jarq: the projector gets the real Android TV apps
# (Netflix, Max, YouTube, SmartLife...) next to the kiosk instead of replacing it.
#
# Waydroid's container runs as root; the media user only starts its session and
# shows the window. Android's own traffic leaves through the waydroid0 NAT bridge,
# so the orgm-media-egress nftables rules (skuid 1100) do not apply to it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  lanInterface = "wlp2s0";
  # WayDroid-ATV OTA channels: a13-tv (LineageOS 20, steadier on this 2015
  # Broadwell laptop) or a16-tv (LineageOS 23, newer security patches).
  setup = pkgs.writeShellApplication {
    name = "orgm-androidtv-setup";
    runtimeInputs = with pkgs; [ coreutils gnugrep gnused findutils util-linux systemd ];
    text = ''
    channel="''${1:-a13-tv}"
    case "$channel" in a13-tv | a16-tv) ;; *) echo "usage: sudo orgm-androidtv-setup [a13-tv|a16-tv]" >&2; exit 2 ;; esac
    if [ "$(id -u)" != 0 ]; then echo "run with sudo" >&2; exit 1; fi
    ota="https://waydroid-atv.github.io/ota/$channel"
    # Clean state: switching Android versions on top of old data breaks Waydroid.
    ${config.virtualisation.waydroid.package}/bin/waydroid session stop 2>/dev/null || true
    systemctl stop waydroid-container.service
    rm -rf /var/lib/waydroid/overlay* /var/lib/waydroid/data
    systemctl start waydroid-container.service
    ${config.virtualisation.waydroid.package}/bin/waydroid init -f \
      -c "$ota/system" -v "$ota/vendor" -r lineage -s GAPPS
    ${config.virtualisation.waydroid.package}/bin/waydroid upgrade
    # Skip the Bluetooth remote pairing screen: input comes from the touch/web remote.
    grep -q atv.setup.bt_remote_pairing /var/lib/waydroid/waydroid_base.prop 2>/dev/null \
      || echo atv.setup.bt_remote_pairing=false >> /var/lib/waydroid/waydroid_base.prop
    echo "Android TV ($channel) ready. Start it as the media user with: orgm-androidtv"
    '';
  };
  # Session + full-screen window, for the media user inside Sway.
  launcher = pkgs.writeShellApplication {
    name = "orgm-androidtv";
    runtimeInputs = with pkgs; [ coreutils gnugrep gnused ];
    text = ''
      waydroid=${config.virtualisation.waydroid.package}/bin/waydroid
      # The session must stay in this process group: when the unit ends it is stopped.
      $waydroid session start >/dev/null 2>&1 &
      session=$!
      # show-full-ui fails until Android has booted (about 15 s, longer the first time).
      until $waydroid show-full-ui >/dev/null 2>&1; do sleep 2; done
      wait "$session"
    '';
  };
  # Android sits behind waydroid0's NAT, so a phone on the Wi-Fi cannot reach it or
  # see its mDNS. This service (1) DNATs the Google TV remote and Cast ports from the
  # Wi-Fi to Android's current address and (2) republishes the services Android
  # announces on waydroid0 (Cast receiver, Google TV remote) with Jarq's own address.
  exposeScript = pkgs.writers.writePython3Bin "orgm-androidtv-expose" { flakeIgnore = [ "E" "W" ]; } ''
    import re
    import subprocess
    import sys
    import time

    LAN = "${lanInterface}"
    PORTS = [6466, 6467, 8008, 8009, 8443]
    TYPES = ["_googlecast._tcp", "_androidtvremote2._tcp"]
    WAYDROID = "${config.virtualisation.waydroid.package}/bin/waydroid"
    published = {}  # (type, name) -> (txt, Popen)
    android_ip = None


    def unescape(text):
        text = re.sub(r"\\(\d{3})", lambda m: chr(int(m.group(1))), text)
        return re.sub(r"\\(.)", r"\1", text)


    def current_ip():
        out = subprocess.run([WAYDROID, "status"], capture_output=True, text=True).stdout
        m = re.search(r"IP address:\s+(\S+)", out)
        return m.group(1) if m else None


    def apply_nat(ip):
        ports = ", ".join(str(p) for p in PORTS)
        rules = f"""
    add table ip orgm-androidtv
    flush table ip orgm-androidtv
    add chain ip orgm-androidtv pre {{ type nat hook prerouting priority dstnat; policy accept; }}
    add rule ip orgm-androidtv pre iifname "{LAN}" tcp dport {{ {ports} }} dnat to {ip}
    """
        subprocess.run(["${pkgs.nftables}/bin/nft", "-f", "-"], input=rules, text=True, check=True)


    def clear_nat():
        subprocess.run(["${pkgs.nftables}/bin/nft", "delete", "table", "ip", "orgm-androidtv"], capture_output=True)


    def browse(service_type):
        out = subprocess.run(
            ["${pkgs.avahi}/bin/avahi-browse", "-rpt", service_type],
            capture_output=True, text=True, timeout=20,
        ).stdout
        found = {}
        for line in out.splitlines():
            f = line.split(";")
            if len(f) < 10 or f[0] != "=" or f[1] != "waydroid0" or f[2] != "IPv4":
                continue
            if f[7] != android_ip:
                continue  # our own republished records
            name = unescape(f[3])
            txt = [unescape(t) for t in re.findall(r'"((?:[^"\\]|\\.)*)"', ";".join(f[9:]))]
            found[name] = (int(f[8]), txt)
        return found


    def sync_mdns():
        wanted = {}
        for t in TYPES:
            for name, (port, txt) in browse(t).items():
                wanted[(t, "Jarq " + name)] = (port, txt)
        for key in list(published):
            if key not in wanted or published[key][0] != wanted[key]:
                published[key][1].terminate()
                del published[key]
        for (t, name), (port, txt) in wanted.items():
            if (t, name) not in published:
                proc = subprocess.Popen(["${pkgs.avahi}/bin/avahi-publish", "-s", name, t, str(port), *txt])
                published[(t, name)] = ((port, txt), proc)


    while True:
        try:
            ip = current_ip()
            if ip != android_ip:
                android_ip = ip
                if ip:
                    apply_nat(ip)
                    print("Android at", ip, flush=True)
                else:
                    clear_nat()
                    for v in published.values():
                        v[1].terminate()
                    published.clear()
            if android_ip:
                sync_mdns()
        except Exception as e:
            print("error:", e, file=sys.stderr, flush=True)
        time.sleep(10)
  '';
in
{
  virtualisation.waydroid.enable = true;

  # Waydroid's udhcpd/dnsmasq answers on waydroid0; forwarding to Wi-Fi is NATed by
  # waydroid-net. The module already trusts the interface in the firewall.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  systemd.services.orgm-androidtv-expose = {
    description = "Expose Android TV (Cast, Google TV remote) to the Wi-Fi";
    wantedBy = [ "multi-user.target" ];
    after = [ "waydroid-container.service" "avahi-daemon.service" ];
    serviceConfig = {
      ExecStart = "${exposeScript}/bin/orgm-androidtv-expose";
      Restart = "always";
      RestartSec = 5;
      KillMode = "control-group";
    };
  };

  environment.systemPackages = [
    setup
    launcher
  ];
}
