{
  writeShellApplication,
  coreutils,
  lib,
}:

writeShellApplication {
  name = "orgm-carpetas";
  runtimeInputs = [ coreutils ];
  text = lib.removePrefix "#!/bin/sh\n" (
    builtins.readFile ../../server/dotfiles/.local/bin/orgm-carpetas
  );
}
