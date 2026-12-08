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
in
{
  virtualisation.waydroid.enable = true;

  # Waydroid's udhcpd/dnsmasq answers on waydroid0; forwarding to Wi-Fi is NATed by
  # waydroid-net. The module already trusts the interface in the firewall.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  environment.systemPackages = [
    setup
    launcher
  ];
}
