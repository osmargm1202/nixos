{ inputs, pkgs, ... }:
let
  # tuya-znjdq.patch is written for Home Assistant 2026.5 and no longer applies to
  # the 2026.11 in nixos-26.11; keep the 26.05 build (same version as before).
  haPkgs = inputs.nixpkgs-2605.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  services.home-assistant = {
    enable = true;
    package = haPkgs.home-assistant.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../hosts/orgm/tuya-znjdq.patch ];
    });
    extraComponents = [ "tuya" ];
    config = {
      default_config = { };
      http.server_host = [ "127.0.0.1" "::1" ];
    };
  };
}
