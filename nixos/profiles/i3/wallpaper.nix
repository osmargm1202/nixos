{ pkgs, lib }:
pkgs.writeShellApplication {
  name = "i3-light-wallpaper";
  runtimeInputs = [ pkgs.feh pkgs.findutils pkgs.coreutils ];
  text = lib.removePrefix "#!/usr/bin/env bash\n" (
    builtins.readFile ../../../dotfiles/config/profiles/i3-lightweight/.local/bin/i3-wallpaper
  );
}
