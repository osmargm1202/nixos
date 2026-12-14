{ pkgs }:
let
  source = pkgs.fetchFromGitHub {
    owner = "mylinuxforwork";
    repo = "dotfiles";
    rev = "543bafd3971c34bbca5d90df9de2237ffe843c7a";
    hash = "sha256-XjzpZ8CiVftlgvjaN4EQacZMCEIx/J+Xu6LpCKUqSms=";
  };
  shellHub = pkgs.fetchFromGitHub {
    owner = "Snowblind019";
    repo = "Shell-Hub";
    rev = "43ca874ba1d0b200587bca5e1f9fb5d5d7832fc2";
    hash = "sha256-qit3T6p9eHDn0G9QVw8RjQxPdO71BucRWCriKPSlg/M=";
  };
  appSwitcher = pkgs.fetchFromGitHub {
    owner = "anshifmonz";
    repo = "hypr-app-switcher";
    rev = "8aca39560652c8f1f724d29517e9ba1cee3d9b83";
    hash = "sha256-/bMQU/mJw0jCx/vbTZ8x9oSvi/dATWMiiJMBsRxJECI=";
  };
  dock = pkgs.fetchFromGitHub {
    owner = "mylinuxforwork";
    repo = "ml4w-dock";
    rev = "52e9d5a10817abe79989e19a53c93e0c4a7a2673";
    hash = "sha256-VnXqjsQXYNSe7srDFEDUMphUSVYdxPT+goWDymkY8Ms=";
  };
  settings = pkgs.fetchFromGitHub {
    owner = "mylinuxforwork";
    repo = "ml4w-dotfiles-settings";
    rev = "9199d4b76fafce81fe68aab67ee8f29136e4ec6d";
    hash = "sha256-CEZD6A6t2om/eCtolmEUdf5fII24H08xXh5iIPn5nVI=";
  };
in
pkgs.runCommand "ml4w-shell-hub-profile" { nativeBuildInputs = [ pkgs.patch pkgs.jq ]; } ''
  cp -r ${source}/dotfiles .
  chmod -R u+w dotfiles
  for patchfile in qs-name per-monitor-workspaces; do
    patch -p1 < "${shellHub}/recipes/patches/ml4w/$patchfile.patch"
  done

  mkdir -p "$out"/{quickshell,hypr,bin,matugen/templates}
  cp -r dotfiles/.config/quickshell "$out/quickshell/ml4w"
  # The shared Hyprland layout adds a 5 px top gap after the layer's reserved zone.
  substituteInPlace "$out/quickshell/ml4w/StatusbarApp/StatusbarWindow.qml" \
    --replace-fail 'readonly property int windowGap: 16' 'readonly property int windowGap: 5' \
    --replace-fail '    WlrLayershell.layer: WlrLayer.Top' '    WlrLayershell.namespace: "ml4w-statusbar"
    WlrLayershell.layer: WlrLayer.Top'
  cp -r dotfiles/.config/{ml4w,rofi} "$out/"
  cp dotfiles/.config/hypr/{hyprlock,colors}.conf "$out/hypr/"
  cp dotfiles/.config/hypr/scripts/screenshot.sh "$out/ml4w/scripts/ml4w-screenshot"
  ln -s ${appSwitcher} "$out/quickshell/hypr-app-switcher"
  cp -R ${dock} "$out/dock"
  mkdir -p "$out/settings/profile"
  cp -R ${settings}/lib/. "$out/settings/"
  cp ${settings}/bin/ml4w-dotfiles-settings "$out/bin/"
  ln -s "$out/dock/bin/ml4w-dock" "$out/bin/ml4w-dock"
  chmod -R u+w "$out/dock" "$out/settings" "$out/bin/ml4w-dotfiles-settings"
  patchShebangs "$out/dock/bin" "$out/bin/ml4w-dotfiles-settings"
  substituteInPlace "$out/dock/DockApp/DockSettings.qml" \
    --replace-fail '~/.config/hypr/scripts/launcher.sh' 'rofi -show drun -replace -i -config ~/.config/rofi/config.rasi' \
    --replace-fail '~/.config/ml4w-dock/colors.json' '~/.config/ml4w/colors/colors.json'
  substituteInPlace "$out/dock/DockApp/DockWindow.qml" \
    --replace-fail '    WlrLayershell.layer: WlrLayer.Top' '    WlrLayershell.namespace: "ml4w-dock"
    WlrLayershell.layer: WlrLayer.Top' \
    --replace-fail 'const monitors = Hyprland.monitors.values' 'const primary = Quickshell.env("ORGM_ML4W_PRIMARY");
        const preferred = screens.find(screen => screen.name === primary);
        if (preferred) return preferred;
        const monitors = Hyprland.monitors.values'
  substituteInPlace "$out/settings/quickshell/SettingsApp/SettingsWindow.qml" \
    --replace-fail 'Quickshell.env("HOME") + "/.local/bin/ml4w-dotfiles-settings"' '"ml4w-dotfiles-settings"'
  # Expose settings backed by writable files in the isolated ML4W profile.
  jq 'map(.settings |= map(select(.file | startswith("~/.config/ml4w/settings/")) | select(.post_command == null))
      | select(.settings | length > 0))' \
    dotfiles/.config/ml4w-dotfiles-settings/com.ml4w.dotfiles/settings.json > "$out/settings/profile/settings.json"
  substituteInPlace "$out/quickshell/ml4w/StatusbarApp/SystemTrayModule.qml" \
    --replace-fail 'source: trayItem.modelData.icon' 'source: {
                        const icon = String(trayItem.modelData.icon || "");
                        const prefix = "image://icon/";
                        if (icon.startsWith(prefix) && !icon.includes("?"))
                            return Quickshell.iconPath(icon.slice(prefix.length), true) || Quickshell.iconPath("application-x-executable", true);
                        return icon || Quickshell.iconPath("application-x-executable", true);
                    }'
  substituteInPlace "$out/quickshell/ml4w/SidebarApp/SidebarWindow.qml" \
    --replace-fail '    WlrLayershell.layer: WlrLayer.Overlay' '    WlrLayershell.namespace: "ml4w-sidebar"
    WlrLayershell.layer: WlrLayer.Overlay' \
    --replace-fail 'command: ["bash", "-c", "test -f ~/.config/ml4w/settings/gamemode-enabled && echo 0 || echo 1"]' 'id: gameStateProc
                                    command: ["hypr-game-mode", "status"]' \
    --replace-fail 'gamemodeSwitch.checked = (this.text.trim() === "0")' 'gamemodeSwitch.checked = (this.text.trim() === "activated")' \
    --replace-fail 'Quickshell.execDetached(["bash", "-c", Quickshell.env("HOME") + "/.config/hypr/scripts/gamemode.sh"])' 'Quickshell.execDetached(["hypr-game-mode", "toggle"])' \
    --replace-fail 'text: "Hypridle"' 'text: "Caffeine"' \
    --replace-fail 'command: ["bash", "-c", "pgrep -x hypridle >/dev/null && echo 1 || echo 0"]' 'command: ["orgm-shell-preview", "caffeine-ml4w", "status"]' \
    --replace-fail 'hypridleSwitch.checked = (this.text.trim() === "1")' 'hypridleSwitch.checked = (this.text.trim() === "activated")' \
    --replace-fail 'onTriggered: hypridleStateProc.running = true' 'onTriggered: {
                                        hypridleStateProc.running = true;
                                        gameStateProc.running = true;
                                    }' \
    --replace-fail 'Quickshell.execDetached(["bash", "-c", Quickshell.env("HOME") + "/.config/hypr/scripts/hypridle.sh toggle"])' 'Quickshell.execDetached(["orgm-shell-preview", "caffeine-ml4w", "toggle"])'
  for tool in ${pkgs.awww} ${pkgs.grimblast} ${pkgs.gum} ${pkgs.imagemagick} ${pkgs.matugen} ${pkgs.pinta}; do
    for binary in "$tool"/bin/*; do ln -s "$binary" "$out/bin/"; done
  done
  # Run ML4W's wallpaper and palette workflow within its own configuration.
  sed -i -e '/^    reload_\(waybar\|pywalfox\|swaync\)$/d' \
    -e '/qs -p.*ml4w-dotfiles-settings.*theme-manager reload/d' \
    -e 's/qs ipc call theme-manager/qs --config ml4w ipc call theme-manager/' \
    -e '/^    theme_pref=$(grep/c\    theme_pref=$(gsettings get org.gnome.desktop.interface color-scheme | grep -c prefer-dark)' \
    "$out/ml4w/scripts/ml4w-wallpaper"
  awk '/^\[/ { keep = /^\[(config|templates\.(colorsjson|primary|secondary|on_surface|on_primary))\]$/ } keep' \
    dotfiles/.config/matugen/config.toml > "$out/matugen/config.toml"
  cp dotfiles/.config/matugen/templates/{colors.json,primary,secondary,onsurface,onprimary} "$out/matugen/templates/"
  patchShebangs "$out/ml4w/scripts"
''
