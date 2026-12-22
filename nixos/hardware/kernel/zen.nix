{ inputs, pkgs, ... }:

{
  boot.kernelPackages = inputs.nixpkgs-zen70.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_zen;
}
