{
  config,
  inputs,
  lib,
  pkgs,
  userName,
  ...
}:
let
  apiKeysFile = ../../secrets/shared/api-keys.yaml;
  apiKeyLines = lib.splitString "\n" (builtins.readFile apiKeysFile);
  # Only install API secrets still present in the encrypted YAML file.
  sharedSecrets = lib.filterAttrs (
    name: _: lib.any (lib.hasPrefix "${name}:") apiKeyLines
  ) {
    OPENCODE_API_KEY = { };
    MINIMAX_API_KEY = { };
    ANTHROPIC_API_KEY = { };
    STITCH_API_KEY = { };
    INSFORGE_API_KEY = { };
    INSFORGE_API_BASE_URL = { };
    AVANTE_ANTHROPIC_API_KEY = { };
    ORGM_TOKEN = { };
    UV_PUBLISH_TOKEN = { };
    NEXTCLOUD_USER = { };
    NEXTCLOUD_PASS = { };
  };
in
{
  config = lib.mkIf (builtins.elem "sops" config.orgm.user.programs) {
  home-manager.users.${userName} = { config, lib, ... }: {
    imports = [ inputs.sops-nix.homeManagerModules.sops ];

    sops = {
      # A private local copy is available before online-account mounts.
      # Seed from the recovery identity only when no host override exists.
      age.keyFile = "${config.xdg.configHome}/sops/age/keys.txt";
      defaultSopsFile = apiKeysFile;

      secrets = sharedSecrets // {
        WINDOWS_RDP_USER_OSMAR_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_OSMAR_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_USER_LENOVO_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_LENOVO_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_USER_TONY_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_TONY_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_USER_HP_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_HP_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_USER_HPEBOOK = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_HPEBOOK = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_USER_INTEGRA_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
        WINDOWS_RDP_PASSWORD_INTEGRA_WINDOWS = {
          sopsFile = ../../secrets/shared/windows-rdp.yaml;
          mode = "0400";
        };
      };
    };

    home.sessionVariables = {
      WINDOWS_RDP_OSMAR_WINDOWS_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_OSMAR_WINDOWS.path;
      WINDOWS_RDP_OSMAR_WINDOWS_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_OSMAR_WINDOWS.path;
      WINDOWS_RDP_LENOVO_WINDOWS_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_LENOVO_WINDOWS.path;
      WINDOWS_RDP_LENOVO_WINDOWS_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_LENOVO_WINDOWS.path;
      WINDOWS_RDP_TONY_WINDOWS_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_TONY_WINDOWS.path;
      WINDOWS_RDP_TONY_WINDOWS_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_TONY_WINDOWS.path;
      WINDOWS_RDP_HP_WINDOWS_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_HP_WINDOWS.path;
      WINDOWS_RDP_HP_WINDOWS_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_HP_WINDOWS.path;
      WINDOWS_RDP_HPEBOOK_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_HPEBOOK.path;
      WINDOWS_RDP_HPEBOOK_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_HPEBOOK.path;
      WINDOWS_RDP_INTEGRA_WINDOWS_USER_FILE = config.sops.secrets.WINDOWS_RDP_USER_INTEGRA_WINDOWS.path;
      WINDOWS_RDP_INTEGRA_WINDOWS_PASSWORD_FILE = config.sops.secrets.WINDOWS_RDP_PASSWORD_INTEGRA_WINDOWS.path;
    };
    home.activation.initializeSopsAgeKey = lib.hm.dag.entryBefore [ "sops-nix" ] ''
      key_file="${config.xdg.configHome}/sops/age/keys.txt"
      default_key_file="${config.home.homeDirectory}/Nextcloud/Documentos/keys/age.txt"

      if [ -L "$key_file" ] && [ ! -e "$key_file" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$key_file"
      fi

      if [ ! -e "$key_file" ] && [ -r "$default_key_file" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$key_file")"
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/chmod 700 "$(${pkgs.coreutils}/bin/dirname "$key_file")"
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 600 "$default_key_file" "$key_file"
      fi
    '';
  };
  };
}
