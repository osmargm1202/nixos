{ config, lib, ... }:

{
  services.sunshine = lib.mkIf
    (builtins.elem config.networking.hostName [ "orgm" "osmar" ] && builtins.elem "sunshine" config.orgm.user.programs) {
    enable = true;
    autoStart = true;
    capSysAdmin = true; # Required for reliable DRM/KMS capture on Wayland.
    openFirewall = true;
  };
}
