{ ... }:

{
  imports = [
    ./steam.nix
    ./emulators.nix
    ./sunshine.nix
    ./invoker-macros.nix
  ];

  orgm.gaming.invoker.enable = true;
}
