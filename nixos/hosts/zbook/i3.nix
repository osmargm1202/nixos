{ lib, pkgs, userName, ... }:
let
  i3 = ../../../dotfiles/config/profiles/i3;
  lightweight = ../../../dotfiles/config/profiles/i3-lightweight;
  target = "orgm-i3-light-session.target";
  rofi = pkgs.rofi.override { plugins = [ pkgs.rofi-calc ]; };
  themedRofi = pkgs.writeShellApplication {
    name = "rofi";
    runtimeInputs = [ pkgs.xrandr pkgs.gawk ];
    text = ''
      export ORGM_I3_ROFI_BIN=${lib.getExe rofi}
    '' + lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile "${lightweight}/.local/bin/rofi");
  };
  i3Menu = pkgs.writeShellApplication {
    name = "i3-rofi";
    runtimeInputs = [ rofi pkgs.xrandr pkgs.gawk ];
    text = lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile "${lightweight}/.local/bin/i3-rofi");
  };
  hotkeys = pkgs.writeShellApplication {
    name = "i3-hotkeys";
    runtimeInputs = [ i3Menu pkgs.coreutils pkgs.gawk ];
    text = ''
      export I3_CONFIG_FILE="$I3_LIGHT_CONFIG"
    '' + lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile "${i3}/.local/bin/i3-hotkeys");
  };
  clipboard = pkgs.writeShellApplication {
    name = "i3-clipboard";
    runtimeInputs = [ themedRofi pkgs.clipcat pkgs.systemd pkgs.coreutils pkgs.gnused ];
    text = lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile "${i3}/.local/bin/i3-clipboard");
  };
in
{
  imports = [ ../../profiles/i3/light-session.nix ];

  orgm.i3LightSession = {
    enable = true;
    terminal = pkgs.xterm;
    rofi = themedRofi;
    extraConfig = ''
      workspace_auto_back_and_forth yes
      client.focused          #7aa2f7 #1a1b26 #c0caf5 #7aa2f7 #1a1b26
      client.focused_inactive #1f2335 #1a1b26 #a9b1d6 #292e42 #1a1b26
      client.unfocused        #1f2335 #1a1b26 #565f89 #292e42 #1a1b26
      client.urgent           #f7768e #1a1b26 #ffffff #f7768e #1a1b26

      bindsym $mod+F1 exec --no-startup-id ${lib.getExe hotkeys}
      bindsym $mod+v exec --no-startup-id ${lib.getExe clipboard}
      bindsym $mod+a exec --no-startup-id $term -e orgmai new
      bindsym $mod+Shift+a exec --no-startup-id $term -e orgmai prev
      bindsym $mod+m exec --no-startup-id orgm-browser --new-tab --prompt
      bindsym $mod+Mod1+l exec --no-startup-id ${lib.getExe pkgs.i3lock} -n -c 000000
    '';
  };

  environment.systemPackages = [ pkgs.papirus-icon-theme ];
  home-manager.users.${userName} = {
    xresources.properties = import ../../profiles/i3/xterm-resources.nix;
    xdg.configFile = {
      "rofi/i3-menu.rasi".source = "${i3}/.config/rofi/i3-menu.rasi";
      "rofi/i3-current.rasi".source = "${i3}/.config/rofi/i3-current.rasi";
      "clipcat/clipcat-menu.toml".source = "${i3}/.config/clipcat/clipcat-menu.toml";
    };
  };

  systemd.user.services.i3-clipcat = {
    description = "Clipcat clipboard history for i3";
    wantedBy = [ target ];
    partOf = [ target ];
    unitConfig.ConditionEnvironment = "XDG_SESSION_TYPE=x11";
    serviceConfig = {
      RuntimeDirectory = "clipcat";
      RuntimeDirectoryMode = "0700";
      UMask = "0077";
      UnsetEnvironment = [ "WAYLAND_DISPLAY" "WAYLAND_SOCKET" ];
      ExecStart = "${lib.getExe' pkgs.clipcat "clipcatd"} --no-daemon --config ${lightweight}/.config/clipcat/clipcatd.toml --grpc-socket-path %t/clipcat/grpc.sock --history-file %t/clipcat/history";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };
}
