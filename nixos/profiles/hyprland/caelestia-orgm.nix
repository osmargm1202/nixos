{ pkgs }:
let
  rev = "2d0cc55f2af8daedc527612b735165f070beab90";
  source = pkgs.fetchFromGitHub {
    inherit rev;
    owner = "osmargm1202";
    repo = "shell";
    hash = "sha256-bBBtFeKOsayFeX2BZZez4+WYfqbM78JGPE4RD3FGIUI=";
  };
  cliSource = pkgs.fetchFromGitHub {
    owner = "osmargm1202";
    repo = "caelestia-cli";
    rev = "890e6865362e1c41c0c77982c07136e82cdbbe78";
    hash = "sha256-iV8HPhN4OogRDi7KYVSS/7AMZ/QCXTWjIwQc7SSVbwo=";
  };
  m3shapes = pkgs.fetchFromGitHub {
    owner = "soramanew";
    repo = "m3shapes";
    rev = "bdc327b29f95394a732baf3c9b19658ba23755b6";
    hash = "sha256-kfHyzZaPHgqZML48OA+5JwBOsLdQJ2ci/aGPShvUB4Y=";
  };
  upstream = pkgs.callPackage (source + "/nix") {
    inherit rev m3shapes;
    # The profile delegates Wallpaper Engine downloads to Skwd.
    steamcmd = pkgs.emptyDirectory;
    quickshell = import ../sway/quickshell.nix { inherit pkgs; };
    extraRuntimeDeps = [ pkgs.libsecret ];
    caelestia-cli = (pkgs.callPackage (cliSource + "/default.nix") {
      rev = "1.1.3";
      caelestia-shell = null;
    }).overrideAttrs (old: {
      preBuild = (old.preBuild or "") + ''
        export SETUPTOOLS_SCM_PRETEND_VERSION=1.1.3
      '';
    });
    withCli = true;
  };
  # The fork ships RelWithDebInfo by default. The QML plugin only needs release
  # binaries and this avoids keeping large debugging objects during its build.
  plugin = upstream.plugin.overrideAttrs (old: {
    cmakeBuildType = "Release";
    postPatch = (old.postPatch or "") + ''
      sed -i -E \
        -e 's/^target_precompile_headers/target_compile_options/' \
        -e 's/^[[:space:]]*<([^>]+)>$/    "SHELL:-include \1"/' \
        plugin/cmake/pch.cmake
    '';
  });
  shell = upstream.overrideAttrs (old: {
    pname = "caelestia-shell-orgm";
    buildInputs = map (package: if package == upstream.plugin then plugin else package) old.buildInputs;
    postPatch = (old.postPatch or "") + ''
      # The compositor session already owns the authentication agent.
      substituteInPlace shell.qml --replace-fail '    PolkitModule {}' ""
      substituteInPlace services/ShellState.qml \
        --replace-fail 'if (Hypr.monitorFor(s.modelData) === mon)' 'if (s.modelData.name === mon?.name)' \
        --replace-fail 'if (Hypr.monitorFor(c.modelData) === mon)' 'if (c.modelData.name === mon?.name)'
      sed -i '/function forActive/,/^    }/s/return null;/return states.instances[0] ?? null;/' services/ShellState.qml
      sed -i '/function componentsForActive/,/^    }/s/return null;/return components.instances[0] ?? null;/' services/ShellState.qml
      substituteInPlace modules/Shortcuts.qml \
        --replace-fail 'return Object.keys(screenState)' 'return Object.keys(screenState ?? {})' \
        --replace-fail 'if (typeof screenState[drawer]' 'if (typeof screenState?.[drawer]' \
        --replace-fail '        target: "launcher"' '        function openWindows(): void {
            root.openLauncherAction("windows");
        }

        function openWallpapers(): void {
            root.openLauncherAction("wallpaper");
        }

        target: "launcher"'
      substituteInPlace services/Wallpapers.qml \
        --replace-fail '        target: "wallpaper"' '        function random(): void {
            root.setRandom();
        }

        target: "wallpaper"'
      substituteInPlace utils/Icons.qml \
        --replace-fail 'const icon = DesktopEntries.heuristicLookup(name)?.icon;
            if (fallback !== "undefined")
                return Quickshell.iconPath(icon, fallback);
            return Quickshell.iconPath(icon);' 'const icon = DesktopEntries.heuristicLookup(name)?.icon || name;
        return Quickshell.iconPath(icon, true)
            || Quickshell.iconPath(fallback || "application-x-executable", true)
            || Quickshell.iconPath("application-x-executable", true);' \
        --replace-fail '        if (icon.includes("?path=")) {
                const [name, path] = icon.split("?path=");
                icon = Qt.resolvedUrl(`''${path}/''${name.slice(name.lastIndexOf("/") + 1)}`);
            }
            return icon;' '        const prefix = "image://icon/";
        if (icon.startsWith(prefix) && !icon.includes("?"))
            return Quickshell.iconPath(icon.slice(prefix.length), true) || Quickshell.iconPath("application-x-executable", true);
        return icon || Quickshell.iconPath("application-x-executable", true);'
      # Keep the native toggle and auto-enable rules tied to the compositor state.
      substituteInPlace services/GameMode.qml \
        --replace-fail '    property alias enabled: props.enabled' '    property alias enabled: props.enabled
    readonly property string orgmStatePath: Quickshell.env("ORGM_HYPR_STATE_HOME") ? Quickshell.env("ORGM_HYPR_STATE_HOME") + "/hypr/game-mode" : ""
    property bool orgmReady: false
    property bool orgmSyncing: false

    function syncOrgmState(active: bool): void {
        orgmSyncing = true;
        props.enabled = active;
        if (active && GlobalConfig.utilities.gameModeAutoKeepAwake)
            IdleInhibitor.enabled = true;
        orgmSyncing = false;
        orgmReady = true;
    }

    FileView {
        path: root.orgmStatePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.syncOrgmState(text().trim() === "activated")
        onLoadFailed: if (root.orgmStatePath) root.syncOrgmState(false)
    }' \
        --replace-fail '    function setDynamicConfs(): void {' '    function setDynamicConfs(): void {
        if (orgmStatePath) return;' \
        --replace-fail '    onEnabledChanged: {' '    onEnabledChanged: {
        if (orgmStatePath) {
            if (orgmReady && !orgmSyncing)
                Quickshell.execDetached(["hypr-game-mode", enabled ? "on" : "off"]);
            return;
        }'
      substituteInPlace modules/launcher/services/Apps.qml \
        --replace-fail 'command: [...GlobalConfig.general.apps.terminal,' \
          'command: [...root.appScope, ...GlobalConfig.general.apps.terminal,' \
        --replace-fail 'entry.execute();' \
          'Quickshell.execDetached({ command: [...root.appScope, ...entry.command], workingDirectory: entry.workingDirectory });' \
        --replace-fail 'id: root' \
          'id: root
          readonly property var appScope: ["systemd-run", "--user", "--scope", "--quiet", "--collect", "--", "env", "-u", "XDG_CONFIG_HOME", "-u", "XDG_STATE_HOME", "-u", "XDG_CACHE_HOME"]'
    '';
  });
in
pkgs.writeShellScriptBin "orgm-caelestia-shell" ''
  export PATH="${pkgs.lib.makeBinPath [ pkgs.satty ]}:$PATH"
  export QML_IMPORT_PATH="${pkgs.qt6.qtmultimedia}/lib/qt-6/qml''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
  export QT_PLUGIN_PATH="${pkgs.qt6.qtmultimedia}/lib/qt-6/plugins''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
  exec ${shell}/bin/caelestia-shell "$@"
''
