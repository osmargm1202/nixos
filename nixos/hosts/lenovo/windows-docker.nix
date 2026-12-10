# lenovo-server: Windows 11 (dockur) with the NVIDIA T500 passed through by VFIO,
# owned by rootful Docker and one system unit. Replaces the rootless Podman
# supervisor (windows-autostart.nix) on this host; Envy and the Lenovo desktop
# configurations keep the Podman one. See docs/windows-vm.md («Lenovo server: Docker»).
#
# Rootful on purpose: the guest's RAM has to be locked for the IOMMU (memlock) and
# the VFIO group handed to QEMU; under rootless Podman both depended on the
# limits of whichever session started the container and broke after the
# 2026-12-07 power loss.
{
  config,
  lib,
  pkgs,
  userName,
  ...
}:
let
  home = config.users.users.${userName}.home;
  dir = "${home}/Apps/windows";
  storage = "${dir}/windows";
  gpuBdf = "0000:01:00.0";
  # Same image the guest has run since 2026-10 (dockur 5.16 + SPICE modules),
  # moved from rootless Podman with `podman save | docker load`. Never pulled or
  # built by the unit: a different dockur release would boot the existing disk
  # with a different QEMU/firmware layout.
  image = "localhost/lenovo-windows-dockur:5.16";
  docker = "${config.virtualisation.docker.package}/bin/docker";
  project = [ "-p" "lenovo-windows" "-f" "${composeFile}" ];

  virtioInputIso = pkgs.runCommand "virtio-input.iso" { nativeBuildInputs = [ pkgs.xorriso ]; } ''
    mkdir -p "$out"
    xorriso -as mkisofs -V virtio-win -o "$out/virtio-input.iso" -graft-points \
      vioinput/w11/amd64=${pkgs.virtio-win}/vioinput/w11/amd64
  '';

  # JSON is valid Compose YAML. `$VFIO_GROUP` is resolved at start from sysfs.
  composeFile = pkgs.writeText "lenovo-windows-compose.yml" (builtins.toJSON {
    name = "lenovo-windows";
    # passt hands this address to Windows. Never 172.16/12: the SCADA LAN
    # 172.18.0.0/24 (VILSERVER1) arrives through Tailscale routes, and Docker's
    # default 172.18.0.0/16 bridge was shadowed by it (2026-12-07: no network).
    networks.default.ipam.config = [ { subnet = "10.251.10.0/24"; } ];
    services.windows = {
      inherit image;
      pull_policy = "never";
      container_name = "lenovo-windows";
      hostname = "lenovo-windows";
      restart = "no"; # systemd owns the lifecycle
      environment = {
        VERSION = "11";
        RAM_SIZE = "4G";
        CPU_CORES = "6";
        DISK_SIZE = "64G";
        DISK_NAME = "data";
        DISK_FMT = "raw";
        # Same user-mode network the guest had under Podman (passt). Windows keeps
        # its NIC/MAC (stored in /storage/windows.mac) and its network profile.
        NETWORK = "passt";
        # Exactly what the guest ran with since 2026-10 (dockur 5.16): USB takes a
        # device model there, so "yes" breaks QEMU; mouse/keyboard go in ARGUMENTS.
        USB = "no";
        ARGUMENTS = lib.concatStringsSep " " [
          "-machine q35,kernel_irqchip=split"
          "-device intel-iommu,intremap=on,caching-mode=on,aw-bits=39"
          "-object memory-backend-file,id=looking-glass,mem-path=/dev/kvmfr0,size=134217728,share=on"
          "-device ivshmem-plain,memdev=looking-glass"
          "-device vfio-pci,host=${lib.removePrefix "0000:" gpuBdf}"
          "-spice port=5901,addr=0.0.0.0,disable-ticketing=on"
          "-audiodev spice,id=spice-audio"
          "-device ich9-intel-hda"
          "-device hda-duplex,audiodev=spice-audio"
          "-device virtio-mouse-pci"
          "-device virtio-keyboard-pci"
        ];
      };
      devices = [
        "/dev/kvm"
        "/dev/net/tun"
        "/dev/vfio/vfio"
        "/dev/vfio/\${VFIO_GROUP:?}"
        "/dev/kvmfr0"
      ];
      cap_add = [ "NET_ADMIN" ];
      ulimits.memlock = { soft = -1; hard = -1; };
      # Docker publishes ports past the NixOS firewall: loopback only. RDP and the
      # agent are reached through the guest's own Tailscale node (lenovo-windows);
      # web console: ssh -L 8006:127.0.0.1:8006 lenovo.
      ports = [
        "127.0.0.1:8006:8006"
        "127.0.0.1:3389:3389/tcp"
        "127.0.0.1:3389:3389/udp"
        "127.0.0.1:5901:5901"
      ];
      volumes = [
        "${storage}:/storage"
        "${home}:/shared"
        "${dir}/oem:/oem"
        "${virtioInputIso}/virtio-input.iso:/drivers.iso:ro"
      ];
      # dockur asks Windows to shut down (ACPI) and waits up to 115 s.
      stop_grace_period = "130s";
    };
  });

  preflight = pkgs.writeShellApplication {
    name = "lenovo-windows-preflight";
    runtimeInputs = [ pkgs.coreutils pkgs.psmisc ];
    text = ''
      disk=${storage}/data.img
      # dockur installs a fresh Windows when the disk is missing: never let it.
      if [[ ! -f "$disk" || ! -s "$disk" ]]; then
        echo "missing Windows disk $disk; refusing to start (no automatic install)" >&2
        exit 1
      fi
      # Our own guest survived a docker restart (live-restore) or a lost compose
      # client: let `compose up` re-attach to it instead of failing on the busy disk.
      if [[ "$(${docker} inspect -f '{{.State.Running}}' lenovo-windows 2>/dev/null)" == true ]]; then
        exit 0
      fi
      if fuser -s "$disk" 2>/dev/null; then
        echo "$disk is open by another process (rootless Podman guest still running?)" >&2
        exit 1
      fi
      driver=$(basename "$(readlink -f /sys/bus/pci/devices/${gpuBdf}/driver)")
      if [[ "$driver" != vfio-pci ]]; then
        echo "T500 ${gpuBdf} is bound to '$driver', not vfio-pci (wrong boot entry?)" >&2
        exit 1
      fi
      if ! ${docker} image inspect ${image} >/dev/null 2>&1; then
        echo "image ${image} is not loaded; see docs/windows-vm.md (Lenovo server: Docker)" >&2
        exit 1
      fi
    '';
  };

  start = pkgs.writeShellApplication {
    name = "lenovo-windows-start";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      VFIO_GROUP=$(basename "$(readlink -f /sys/bus/pci/devices/${gpuBdf}/iommu_group)")
      export VFIO_GROUP
      # Attached: the unit lives as long as the guest, and QEMU logs go to the journal.
      exec ${docker} compose ${lib.escapeShellArgs project} up --no-build --pull never --no-log-prefix --abort-on-container-exit
    '';
  };

  stop = pkgs.writeShellApplication {
    name = "lenovo-windows-stop";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      VFIO_GROUP=$(basename "$(readlink -f /sys/bus/pci/devices/${gpuBdf}/iommu_group)")
      export VFIO_GROUP
      exec ${docker} compose ${lib.escapeShellArgs project} stop --timeout 130
    '';
  };
in
{
  orgm.lenovo.windowsRuntime = "docker";

  # Docker replaces Podman's docker alias on this host. Podman stays installed
  # only so the old rootless images (orgm-automation) can still be exported.
  virtualisation.podman.dockerCompat = lib.mkForce false;
  virtualisation.podman.dockerSocket.enable = lib.mkForce false;
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = false; # the Windows image is local-only: never prune it
    daemon.settings = {
      # A daemon restart (rebuild) must not stop Windows.
      live-restore = true;
      # Keep every Docker network away from 172.16.0.0/12 (SCADA LAN via Tailscale).
      bip = "10.251.0.1/24";
      default-address-pools = [ { base = "10.251.0.0/16"; size = 24; } ];
      log-driver = "json-file";
      log-opts = {
        max-size = "20m";
        max-file = "3";
      };
    };
  };
  systemd.services.docker.unitConfig.RequiresMountsFor = [ "/home" ];
  users.users.${userName}.extraGroups = [ "docker" ];

  systemd.services.lenovo-windows = {
    description = "Windows VM (dockur, T500 VFIO) on Docker";
    # No wantedBy: the VM is started on demand (`systemctl start lenovo-windows`), never at boot.
    # wants, not requires: a docker restart must not propagate a stop to Windows.
    wants = [ "docker.service" "network-online.target" ];
    after = [ "docker.service" "network-online.target" ];
    unitConfig.RequiresMountsFor = [ storage ];
    # A rebuild never restarts or stops the guest; apply changes with
    # `systemctl restart lenovo-windows` at a chosen moment.
    restartIfChanged = false;
    stopIfChanged = false;
    serviceConfig = {
      Type = "simple";
      ExecStartPre = "${preflight}/bin/lenovo-windows-preflight";
      ExecStart = "${start}/bin/lenovo-windows-start";
      ExecStop = "${stop}/bin/lenovo-windows-stop";
      Restart = "on-failure";
      # `docker compose up` ends with 130 when the unit is stopped by hand.
      SuccessExitStatus = 130;
      RestartSec = "30s";
      TimeoutStartSec = "5min";
      TimeoutStopSec = "200s";
      KillMode = "mixed";
    };
  };

  environment.etc."orgm/windows-vm-compose.yml".source = composeFile;
  system.build.lenovoWindowsCompose = composeFile;
}
