# Declarative Wi-Fi profiles for the office networks (ORGM5G, ORGM, ARCH): the machine joins
# them by itself, in that order of preference, with no manual `nmcli` step.
#
# The passphrases live in sops (secrets/shared/wifi.yaml, key `wifi_env`, a dotenv block with
# WIFI_ORGM5G_PSK, WIFI_ORGM_PSK and WIFI_ARCH_PSK). NetworkManager's ensureProfiles reads that
# file at boot and writes the profiles to /run/NetworkManager/system-connections (tmpfs), so no
# passphrase reaches the Nix store or the repo. Edit them with `sops secrets/shared/wifi.yaml`.
#
# Requires the system sops identity at /var/lib/sops-nix/key.txt (see tailscale-authkey.nix).
# A profile created by hand with the same name (nmcli) keeps working but is shadowed by the
# higher autoconnect priority here; delete it with `nmcli connection delete <name>` if desired.
{ config, inputs, lib, ... }:
let
  cfg = config.orgm.wifi.profiles;
  secretFile = ../../secrets/shared/wifi.yaml;
  profile = { id, uuid, ssid, passVar, priority }: {
    connection = {
      inherit id uuid;
      type = "wifi";
      autoconnect = "true";
      autoconnect-priority = toString priority;
    };
    wifi = { mode = "infrastructure"; inherit ssid; };
    wifi-security = { key-mgmt = "wpa-psk"; psk = "$" + passVar; };
    ipv4.method = "auto";
    ipv6 = { method = "auto"; addr-gen-mode = "stable-privacy"; };
  };
in
{
  imports = [ inputs.sops-nix.nixosModules.sops ];

  options.orgm.wifi.profiles.enable =
    lib.mkEnableOption "the declarative ORGM5G, ORGM and ARCH Wi-Fi profiles (passphrases from sops)";

  config = lib.mkIf (cfg.enable && builtins.pathExists secretFile) {
    sops.age.keyFile = lib.mkDefault "/var/lib/sops-nix/key.txt";
    sops.secrets.wifi_env = {
      sopsFile = secretFile;
      key = "wifi_env";
      restartUnits = [ "NetworkManager-ensure-profiles.service" ];
    };

    networking.networkmanager.ensureProfiles = {
      environmentFiles = [ config.sops.secrets.wifi_env.path ];
      profiles = {
        ORGM5G = profile { id = "ORGM5G"; uuid = "65641f57-fed1-4268-94f6-12a806df3cc6"; ssid = "ORGM5G"; passVar = "WIFI_ORGM5G_PSK"; priority = 30; };
        ORGM = profile { id = "ORGM"; uuid = "f5e7e891-3cef-4ebd-aa47-fdffaa2d4083"; ssid = "ORGM"; passVar = "WIFI_ORGM_PSK"; priority = 20; };
        ARCH = profile { id = "ARCH"; uuid = "6185816c-6aff-4619-8348-2faec97a921b"; ssid = "ARCH"; passVar = "WIFI_ARCH_PSK"; priority = 10; };
      };
    };
  };
}
