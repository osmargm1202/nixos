{ lib, stdenvNoCC, callPackage, python3, ffmpeg, makeWrapper, quickshell,
  qt6, lockQt6 ? qt6, kdePackages, pam, fprintd, systemd, defaultTheme ? "winter", fingerprintEnabled ? false, manageSddm ? true }:
let
  # Destroy removed native lock windows before Qt migrates them to the primary
  # screen. Otherwise mixed-size hotplug fatally breaks ext-session-lock-v1.
  lockQuickshell = quickshell.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./quickshell-session-lock-hotplug.patch ];
    enableParallelBuilding = true;
    # Only the on-demand locker/carousel: no unrelated shell services.
    cmakeFlags = (old.cmakeFlags or [ ]) ++ map (name: "-D${name}=OFF") [
      "HYPRLAND" "SCREENCOPY" "X11" "I3" "WAYLAND_TOPLEVEL_MANAGEMENT"
      "SERVICE_STATUS_NOTIFIER" "SERVICE_PIPEWIRE" "SERVICE_MPRIS"
      "SERVICE_POLKIT" "SERVICE_GREETD" "SERVICE_UPOWER" "SERVICE_NOTIFICATIONS"
      "BLUETOOTH" "NETWORK"
    ];
  });
  source = (callPackage ../../sddm/sddm-qylock.nix { theme = "forest"; }).src;
  qmlPath = qt: lib.makeSearchPath "lib/qt-6/qml" [ qt.qtdeclarative qt.qt5compat qt.qtmultimedia qt.qtsvg ];
  pluginPath = qt: lib.makeSearchPath "lib/qt-6/plugins" [ qt.qtbase qt.qtwayland qt.qt5compat qt.qtmultimedia qt.qtsvg qt.qtimageformats ];
  greeterEnvironment = {
    # Different pinned themes share the mutable current/ URL and Nix store
    # timestamps. A cached QML document can survive a theme switch at that URL.
    QML_DISABLE_DISK_CACHE = "1";
    QML_XHR_ALLOW_FILE_READ = "1";
    # SDDM itself adds its compiled-in component/resource import paths.
    QML_IMPORT_PATH = qmlPath qt6;
    QML2_IMPORT_PATH = qmlPath qt6;
    QT_PLUGIN_PATH = pluginPath qt6;
    QT_MEDIA_BACKEND = "ffmpeg";
  };
in
stdenvNoCC.mkDerivation {
  pname = "orgm-qylock";
  version = "1.0";
  dontUnpack = true;
  nativeBuildInputs = [ python3 ffmpeg makeWrapper ];
  installPhase = ''
    runHook preInstall
    base="$out/share/orgm-qylock"
    mkdir -p "$base/imports" "$base/pam" "$out/bin"
    cp -r ${../../../dotfiles/config/programs/shell/.config/quickshell/orgm-osk} "$base/keyboard"
    ${python3}/bin/python3 ${./qylock-keyboard-themes.py} ${source}/themes "$base/themes" "$base/keyboard"
    ln -s ${source} "$base/upstream"
    cp ${source}/LICENSE "$base/LICENSE"
    ln -s ${lockQuickshell.src} "$base/quickshell-source"
    cp ${./quickshell-session-lock-hotplug.patch} "$base/quickshell-session-lock-hotplug.patch"
    cp -r ${source}/quickshell-lockscreen/imports/SddmComponents "$base/imports/"
    cp -r ${../../../dotfiles/config/profiles/sway/.config/quickshell/orgm-lock} "$base/qml"
    chmod u+w "$base/qml"
    ln -s "$base/keyboard" "$base/qml/keyboard"
    cp -r ${../../../dotfiles/config/profiles/sway/.config/quickshell/orgm-locks} "$base/picker"
    ${python3}/bin/python3 ${./qylock-catalog.py} ${source} "$base"
    cat > "$base/pam/orgm-qylock-pw" <<EOF
    #%PAM-1.0
    auth required ${pam}/lib/security/pam_unix.so
    account required ${pam}/lib/security/pam_unix.so
    EOF
    cat > "$base/pam/orgm-qylock-fp" <<EOF
    #%PAM-1.0
    auth required ${fprintd}/lib/security/pam_fprintd.so timeout=30 max_tries=3
    account required ${pam}/lib/security/pam_unix.so
    EOF
    cp ${../../../dotfiles/config/profiles/sway/.local/bin/orgm-qylock} "$out/bin/orgm-qylock"
    chmod 755 "$out/bin/orgm-qylock"
    patchShebangs "$out/bin/orgm-qylock"
    cp ${./qylock-apply.py} "$out/bin/orgm-qylock-apply"
    substituteInPlace "$out/bin/orgm-qylock-apply" \
      --replace-fail '@package@' "$out" \
      --replace-fail '@default_theme@' '${defaultTheme}' \
      --replace-fail '@manage_sddm@' '${lib.boolToString manageSddm}' \
      --replace-fail '@qt_environment@' '${builtins.toJSON greeterEnvironment}'
    chmod 755 "$out/bin/orgm-qylock-apply"
    patchShebangs "$out/bin/orgm-qylock-apply"
    makeWrapper ${lockQuickshell}/bin/qs "$out/bin/orgm-qylock-qs" \
      --prefix QML2_IMPORT_PATH : "$base/imports:${qmlPath lockQt6}" \
      --prefix QML_IMPORT_PATH : "$base/imports:${qmlPath lockQt6}" \
      --prefix QT_PLUGIN_PATH : '${pluginPath lockQt6}' \
      --prefix PATH : '${lib.makeBinPath [ systemd ]}' \
      --set QML_XHR_ALLOW_FILE_READ 1 --set QT_MEDIA_BACKEND ffmpeg
    OUT="$out" ${python3}/bin/python3 - <<'PY'
    import json, os
    from pathlib import Path
    out = Path(os.environ['OUT'])
    base = out/'share/orgm-qylock'
    data = dict(schema=1, catalog=str(base/'catalog.json'), themes=str(base/'themes'),
        previews=str(base/'previews'), qs=str(out/'bin/orgm-qylock-qs'),
        apply=str(out/'bin/orgm-qylock-apply'), pamDirectory=str(base/'pam'),
        greeter='${kdePackages.sddm}/bin/sddm-greeter-qt6',
        lockQml=str(base/'qml/lock.qml'), pickerQml=str(base/'picker'),
        defaultTheme='${defaultTheme}', fingerprintEnabled=json.loads('${builtins.toJSON fingerprintEnabled}'),
        themeLink='/var/lib/orgm-qylock/sddm/current',
        greeterEnvironment=json.loads('${builtins.toJSON greeterEnvironment}'))
    (base/'runtime.json').write_text(json.dumps(data, indent=2)+'\n')
    PY
    mkdir -p "$out/share/polkit-1/actions"
    cat > "$out/share/polkit-1/actions/org.orgm.qylock.policy" <<EOF
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN" "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
    <policyconfig>
      <vendor>OrgM</vendor>
      <action id="org.orgm.qylock.select">
        <description>Cambiar el tema de inicio y bloqueo</description>
        <message>Autoriza el cambio de tema de Qylock</message>
        <defaults><allow_any>no</allow_any><allow_inactive>no</allow_inactive><allow_active>auth_admin_keep</allow_active></defaults>
        <annotate key="org.freedesktop.policykit.exec.path">$out/bin/orgm-qylock-apply</annotate>
      </action>
    </policyconfig>
    EOF
    runHook postInstall
  '';
  passthru = { inherit source greeterEnvironment; };
  meta = {
    description = "Complete pinned qylock catalog and Quickshell session-lock runtime";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
}
