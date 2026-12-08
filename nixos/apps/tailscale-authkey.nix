# Join the tailnet without an interactive login, using a reusable auth key kept
# in sops (secrets/shared/tailscale.yaml, key `tailscale_key`).
#
# The key expires (90 days). To rotate: create a new reusable key in the Tailscale
# admin console, run `sops secrets/shared/tailscale.yaml`, replace the value and
# rebuild. Already-joined machines keep working: the key is only used while a
# machine is not logged in.
#
# The system sops identity must exist at /var/lib/sops-nix/key.txt (activation
# runs before the user's ~/.config is available). Wiring stays inactive until the
# encrypted file is tracked by git, so a missing file never breaks evaluation.
{ config, inputs, lib, ... }:
let
  cfg = config.orgm.tailscale.authKey;
  secretFile = ../../secrets/shared/tailscale.yaml;
in
{
  imports = [ inputs.sops-nix.nixosModules.sops ];

  options.orgm.tailscale.authKey.enable = lib.mkEnableOption "passwordless Tailscale join from the sops auth key";

  config = lib.mkIf (cfg.enable && builtins.pathExists secretFile) {
    sops.age.keyFile = lib.mkDefault "/var/lib/sops-nix/key.txt";
    sops.secrets.tailscale_key = {
      sopsFile = secretFile;
      key = "tailscale_key";
    };
    services.tailscale.authKeyFile = config.sops.secrets.tailscale_key.path;
  };
}
