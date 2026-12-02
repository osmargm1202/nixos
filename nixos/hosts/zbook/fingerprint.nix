{ config, lib, pkgs, ... }:
let
  driver = pkgs.callPackage ./vfs495-driver.nix { };
in
{
  # Limit biometric auth to the display manager and session locks. NixOS
  # otherwise adds pam_fprintd to services such as sudo and console login.
  options.security.pam.services = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule {
      config.fprintAuth = lib.mkForce false;
    });
  };

  config = {
    services.fprintd = {
      enable = true;
      tod = {
        enable = true;
        inherit driver;
      };
    };
    systemd.services.fprintd.environment.VFS495_COMMANDS =
      "${driver}/share/vfs495-driver/commands.bin";
    orgm.sway.fingerprint.enable = true;
    security.pam.services =
      let
        fingerprint = {
          control = "sufficient";
          modulePath = "${config.services.fprintd.package}/lib/security/pam_fprintd.so";
          args = [ "timeout=10" "max_tries=1" ];
        };
      in
      {
        # SDDM's own auth stack delegates password auth to the login
        # substack. Add the biometric rule here, outside generic login.
        sddm.rules.auth.zbook-fingerprint = fingerprint // {
          order = config.security.pam.services.sddm.rules.auth.login.order - 10;
        };
        i3lock.rules.auth.zbook-fingerprint = fingerprint // {
          order = config.security.pam.services.i3lock.rules.auth.unix.order - 10;
        };
      };
  };
}
