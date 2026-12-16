# Herramientas y necesidades de runtime compartidas por los AI CLIs.
# Los binarios con paquete local se gestionan mediante Nix; los demás CLIs
# conservan sus instaladores oficiales y reciben aquí su entorno de ejecución.
{ lib, ... }:
{
  # Hosts that only use Claude Code and Codex (no Pi, Oh My Pi, OpenCode or Copilot
  # runtime support) set `orgm.ai.extraAgents = false`.
  options.orgm.ai.extraAgents = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Install the runtime needs of Pi, Oh My Pi, OpenCode and Copilot next to Claude Code and Codex.";
  };

  imports = [
    ./claude.nix
    ./codex.nix
    ./copilot.nix
    ./agent-memory.nix
    ./pi.nix
    ./opencode.nix
    ./omp.nix
  ];
}
