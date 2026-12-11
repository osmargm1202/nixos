{ lib, pkgs }:
pkgs.writeShellApplication {
  name = "i3-screenshot";
  runtimeInputs = [ pkgs.ksnip pkgs.coreutils ];
  text = lib.removePrefix "#!/usr/bin/env bash\n" (
    builtins.readFile ../../../dotfiles/config/profiles/i3/.local/bin/i3-screenshot
  );
}
