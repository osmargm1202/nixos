{
  config,
  lib,
  pkgs,
  profileName ? null,
  ...
}:

let
  nvidiaPackage = config.hardware.nvidia.package;
  intelMediaRuntime = pkgs.vpl-gpu-rt or pkgs.onevpl-intel-gpu;
  nvidiaGame = import ../../gaming/nvidia-game.nix { inherit pkgs; };
in
{
  imports = [
    ../../hardware/kernel/lts.nix
    ./windows-autostart.nix
    ./external-monitor.nix
  ];

  options.orgm.lenovo = {
    windowsVfio.enable = lib.mkEnableOption "exclusive T500 VFIO passthrough for Windows";
    nvidiaDisabled.enable = lib.mkEnableOption "Intel-only boot profile with NVIDIA disabled";
    # podman: rootless supervisor shared with Envy (windows-autostart.nix, desktop configs).
    # docker: rootful system unit for lenovo-server (windows-docker.nix).
    windowsRuntime = lib.mkOption {
      type = lib.types.enum [ "podman" "docker" ];
      default = "podman";
      description = "Container engine that owns the Lenovo Windows VM.";
    };
  };

  config = {

    # Local equivalent of nixos-hardware's Lenovo ThinkPad P14s Intel Gen 2
    # profile, kept in-repo so Lenovo carries its own host-specific GPU setup.
    boot.blacklistedKernelModules = lib.optionals (!config.hardware.enableRedistributableFirmware) [
      "ath3k"
    ];
    hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
    boot.initrd.kernelModules = [ "i915" ];

    # The internal panel is broken. Keep fbcon from enabling it on a text VT,
    # where a different CRTC assignment can break the compositor's VT restore.
    # External display modes and hotplug remain under the desktop's control.
    boot.kernelParams = [ "video=eDP-1:d" ];

    # A lid event applies system-wide, including when the graphical user
    # session has exited or the active session is a TTY. Keep the ThinkPad
    # available in those states; this deliberately does not change explicit
    # suspend requests or idle handling.
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
    };

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = [
        pkgs.intel-media-driver
        pkgs.intel-compute-runtime
        intelMediaRuntime
      ];
      extraPackages32 = [ pkgs.driversi686Linux.intel-media-driver ];
    };

    # PRIME owns the T500 unless another boot specialisation claims or disables it.
    services.xserver.videoDrivers = lib.mkIf (
      !(config.orgm.lenovo.windowsVfio.enable || config.orgm.lenovo.nvidiaDisabled.enable)
    ) [ "nvidia" ];
    environment.systemPackages =
      lib.mkIf (!(config.orgm.lenovo.windowsVfio.enable || config.orgm.lenovo.nvidiaDisabled.enable))
        [
          nvidiaPackage
          nvidiaGame
        ];
    hardware.nvidia =
      lib.mkIf (!(config.orgm.lenovo.windowsVfio.enable || config.orgm.lenovo.nvidiaDisabled.enable))
        {
          modesetting.enable = true;
          open = lib.mkOverride 990 (nvidiaPackage ? open && nvidiaPackage ? firmware);
          nvidiaSettings = true;
          package = config.boot.kernelPackages.nvidiaPackages.stable;
          powerManagement.enable = true;
          powerManagement.finegrained = true;
          prime = {
            intelBusId = "PCI:0:2:0";
            nvidiaBusId = "PCI:1:0:0";
            offload = {
              enable = lib.mkOverride 990 true;
              enableOffloadCmd = lib.mkIf config.hardware.nvidia.prime.offload.enable true;
            };
          };
        };

    services.tlp.enable = lib.mkDefault (!config.services.power-profiles-daemon.enable);
    services.fstrim.enable = lib.mkDefault true;
    hardware.trackpoint.enable = lib.mkDefault true;
    hardware.trackpoint.emulateWheel = lib.mkDefault config.hardware.trackpoint.enable;
  }
  //
    lib.optionalAttrs
      (builtins.elem profileName [
        "gnome"
        "hyprland"
        "i3"
        "labwc"
      ])
      {
        orgm.sddm = {
          profile = lib.mkDefault "qylock";
          qylockTheme = lib.mkDefault "winter";
        };
      };
}
