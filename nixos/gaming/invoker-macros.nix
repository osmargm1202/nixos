# Dota 2 Invoker practice macros: one numpad key types "orbs + R" for a spell.
#
# Practice aid for the demo hero / bot lobby, to see the orb sequence and the
# rhythm of a human invoke. Do not use it in real matches.
#
# xremap decides WHEN it is active (only while a window of class `dota2` is
# focused; Hyprland natively, GNOME through the xremap shell extension). A small
# script types the keys with ydotool and a short random pause between them,
# because xremap cannot pause between the keys of a sequence.
{ config, lib, options, pkgs, userName, ... }:
let
  cfg = config.orgm.gaming.invoker;

  # Spell -> orbs. Q = Quas, W = Wex, E = Exort, R = Invoke (typed by the script).
  # Tiers follow the hero level (1: 5-11, 2: 12-18, 3: 19-30). Keys are the numpad,
  # which Dota does not bind by default; change keys or orbs here.
  spells = [
    { key = "KEY_KP1"; orbs = "EEE"; name = "Sun Strike"; }
    { key = "KEY_KP2"; orbs = "EEQ"; name = "Forge Spirit"; }
    { key = "KEY_KP3"; orbs = "QQQ"; name = "Cold Snap"; }
    { key = "KEY_KP4"; orbs = "EEW"; name = "Chaos Meteor"; }
    { key = "KEY_KP5"; orbs = "WWE"; name = "Alacrity"; }
    { key = "KEY_KP6"; orbs = "QQW"; name = "Ghost Walk"; }
    { key = "KEY_KP7"; orbs = "WWQ"; name = "Tornado"; }
    { key = "KEY_KP8"; orbs = "WWW"; name = "EMP"; }
    { key = "KEY_KP9"; orbs = "QQE"; name = "Ice Wall"; }
    { key = "KEY_KP0"; orbs = "QWE"; name = "Deafening Blast"; }
  ];

  macro = pkgs.writeShellApplication {
    name = "invoker-macro";
    runtimeInputs = [ pkgs.coreutils pkgs.util-linux pkgs.ydotool ];
    text = ''
      # invoker-macro EEQ  ->  E E Q R, human-like timing (Linux input codes).
      orbs="''${1:-}"
      case "$orbs" in
        [QWE][QWE][QWE]) ;;
        *) echo "usage: invoker-macro <three orbs of Q/W/E>" >&2; exit 2 ;;
      esac
      # Same path the NixOS ydotool module uses (do not read it from config: recursion).
      export YDOTOOL_SOCKET="''${YDOTOOL_SOCKET:-/run/ydotoold/socket}"
      declare -A code=([Q]=16 [W]=17 [E]=18 [R]=19)

      # One macro at a time: ignores key repeat and presses during a running one.
      exec 9>"''${XDG_RUNTIME_DIR:-/tmp}/invoker-macro.lock"
      flock -n 9 || exit 0

      pause() { sleep "$(printf '0.%03d' $(( $1 + RANDOM % ($2 - $1 + 1) )))"; }
      tap() {
        ydotool key "''${code[$1]}:1"
        pause 15 45          # key held 15-45 ms
        ydotool key "''${code[$1]}:0"
      }

      for orb in $(printf '%s' "$orbs" | fold -w1); do
        tap "$orb"
        pause 70 150         # 70-150 ms between orbs
      done
      tap R
    '';
  };

  xremapConfig = pkgs.writeText "xremap-invoker.yml" (builtins.toJSON {
    keymap = [{
      name = "Invoker practice (Dota 2)";
      application.only = [ "dota2" ];
      remap = lib.listToAttrs (map (spell: lib.nameValuePair spell.key {
        launch = [ (lib.getExe macro) spell.orbs ];
      }) spells);
    }];
  });

  gnomeExtension = pkgs.gnomeExtensions.xremap;
  hasGnomeExtensionList = lib.hasAttrByPath [ "orgm" "gnome" "focusShortcutExtensions" ] options;
in
{
  options.orgm.gaming.invoker.enable = lib.mkEnableOption "Invoker practice macros for Dota 2 (xremap + ydotool)";

  config = lib.mkIf cfg.enable ({
    programs.ydotool.enable = true;
    # uinput: xremap's virtual keyboard. ydotool: the ydotoold socket.
    users.users.${userName}.extraGroups = [ "uinput" "input" config.programs.ydotool.group ];
    environment.systemPackages = [ macro ] ++ lib.optional config.services.desktopManager.gnome.enable gnomeExtension;

    # User service so it inherits the session (HYPRLAND_INSTANCE_SIGNATURE, D-Bus for GNOME).
    systemd.user.services.invoker-xremap = {
      description = "xremap: Invoker practice macros (active only in Dota 2)";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      startLimitIntervalSec = 0;
      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.xremap} --watch=device ${xremapConfig}";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  } // lib.optionalAttrs hasGnomeExtensionList {
    orgm.gnome.focusShortcutExtensions = lib.mkIf config.services.desktopManager.gnome.enable [ gnomeExtension.extensionUuid ];
  });
}
