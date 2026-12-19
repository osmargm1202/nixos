# Declarative Wi-Fi profiles (ORGM5G, ORGM at home, ORGM at the office, ARCH): the machine joins
# them by itself, in that order of preference, with no manual `nmcli` step. There are two
# different networks named ORGM (2.4 GHz): the home one shares ORGM5G's passphrase, the office
# one has its own. NetworkManager tries the home profile first and, when the handshake fails
# (wrong key = other network), falls through to the office profile.
#
# The passphrases live in sops (secrets/shared/wifi.yaml, key `wifi_env`, a dotenv block with
# WIFI_ORGM5G_PSK, WIFI_ORGM_OFICINA_PSK and WIFI_ARCH_PSK). NetworkManager's ensureProfiles reads that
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
  profile = { id, uuid, ssid, passVar, priority, retries ? null }: {
    connection = {
      inherit id uuid;
      type = "wifi";
      autoconnect = "true";
      autoconnect-priority = toString priority;
    } // lib.optionalAttrs (retries != null) { autoconnect-retries = toString retries; };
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
        # Home ORGM (2.4 GHz) uses the same passphrase as ORGM5G.
        ORGM = profile { id = "ORGM"; uuid = "f5e7e891-3cef-4ebd-aa47-fdffaa2d4083"; ssid = "ORGM"; passVar = "WIFI_ORGM5G_PSK"; priority = 20; retries = 1; };
        # Office ORGM (2.4 GHz): different network, same name, its own passphrase.
        ORGM-oficina = profile { id = "ORGM-oficina"; uuid = "a62395a5-6388-4ced-a3d1-73725db2bb1c"; ssid = "ORGM"; passVar = "WIFI_ORGM_OFICINA_PSK"; priority = 19; retries = 1; };
        ARCH = profile { id = "ARCH"; uuid = "6185816c-6aff-4619-8348-2faec97a921b"; ssid = "ARCH"; passVar = "WIFI_ARCH_PSK"; priority = 10; };
      };
    };
  };
}
