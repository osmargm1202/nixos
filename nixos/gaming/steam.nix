{
  config,
  lib,
  pkgs,
  userName ? "osmarg",
  ...
}:
let
  i3SystemComposer = builtins.elem config.networking.hostName [ "orgm" "osmar" ];
  nvidiaGameOffload = lib.attrByPath [ "orgm" "lenovo" "windowsVfio" "enable" ] false config == false
    && lib.attrByPath [ "hardware" "nvidia" "prime" "offload" "enable" ] false config;
  nvidiaOffloadEnv = {
    __NV_PRIME_RENDER_OFFLOAD = "1";
    __NV_PRIME_RENDER_OFFLOAD_PROVIDER = "NVIDIA-G0";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    __VK_LAYER_NV_optimus = "NVIDIA_only";
  };
  gamescopeCommand = if nvidiaGameOffload then "nvidia-game gamescope" else "gamescope";
  nvidiaGame = import ./nvidia-game.nix { inherit pkgs; };
in

{
  options.orgm.gaming.gamescopeTty1.enable = lib.mkEnableOption "Gamescope Steam Gaming Mode on tty1";

  config = lib.mkMerge [
    {
      programs.gamemode.enable = true;

      programs.steam = {
        enable = true;
        remotePlay.openFirewall = true;
        dedicatedServer.openFirewall = true;
        gamescopeSession.enable = true;
        package = lib.mkIf (nvidiaGameOffload || i3SystemComposer) (pkgs.steam.override (
          lib.optionalAttrs nvidiaGameOffload { extraEnv = nvidiaOffloadEnv; }
          // lib.optionalAttrs i3SystemComposer {
            # Steam web windows can render black in the compositor-free i3 session.
            extraArgs = lib.removeSuffix "\n" ''
              $(if [ "''${XDG_CURRENT_DESKTOP:-}" = i3 ]; then printf '%s' -system-composer; fi)
            '';
          }
        ));
      };

      environment.systemPackages = (with pkgs; [
        mangohud
        gamescope
        protonup-qt
        steam-run
      ]) ++ lib.optional nvidiaGameOffload nvidiaGame;
    }
    (lib.mkIf config.orgm.gaming.gamescopeTty1.enable {
      programs.bash.loginShellInit = lib.mkForce ''
        if [[ $- == *i* && -r "$HOME/.bashrc" ]]; then
          . "$HOME/.bashrc"
        fi
        if [[ $- == *i* && "$USER" = "${userName}" && "$(tty)" = /dev/tty1 && -z "$DISPLAY" && -z "$WAYLAND_DISPLAY" ]]; then
          exec ${gamescopeCommand} -e -- steam -gamepadui
        fi
      '';

      systemd.services = {
        "getty@tty1".serviceConfig.ExecStart = lib.mkForce [
          ""
          "${pkgs.util-linux}/sbin/agetty --autologin ${userName} --noclear %I $TERM"
        ];
        "autovt@tty1".serviceConfig.ExecStart = lib.mkForce [
          ""
          "${pkgs.util-linux}/sbin/agetty --autologin ${userName} --noclear %I $TERM"
        ];
      };
    })
  ];
}
