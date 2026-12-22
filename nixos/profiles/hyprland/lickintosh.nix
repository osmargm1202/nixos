# Lickintosh (macOS-style Quickshell shell) with its Poseidon water-glass
# compositor plugin. The plugin is a small C++ library built against the same
# Hyprland as the session; the shell itself is plain QML.
{ pkgs, hyprlandPkgs, hyprland }:
let
  src = pkgs.fetchFromGitHub {
    owner = "kelian-4";
    repo = "lickintosh";
    rev = "f7bc2ea31aae2d52419de85c87e9a12d08d0ebf3"; # 2026-12-19, Poseidon merge
    hash = "sha256-iSfBuDtPzMpzdrhVyhmb/oTR7DFIl43uYkIDm4OMCHA=";
  };
  plugin = hyprlandPkgs.stdenv.mkDerivation {
    pname = "lickintosh-blur";
    version = "0.1.0";
    inherit src;
    sourceRoot = "source/plugin";
    nativeBuildInputs = hyprland.nativeBuildInputs ++ (with hyprlandPkgs; [ cmake ninja pkg-config wayland-scanner ]);
    buildInputs = hyprland.buildInputs ++ (with hyprlandPkgs; [ hyprland lua5_4 libGL wayland libdrm libinput libxkbcommon pixman libgbm systemdLibs ]);
    cmakeFlags = [ "-DBUILD_TEST_CLIENT=OFF" ];
    dontWrapQtApps = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 lickintosh_blur.so "$out/lib/lickintosh_blur.so"
      runHook postInstall
    '';
  };
  qmlModule = pkgs.stdenv.mkDerivation {
    pname = "lickintosh-blur-qml";
    version = "0.1.0";
    inherit src;
    sourceRoot = "source/plugin/qml";
    nativeBuildInputs = with pkgs; [ cmake ninja pkg-config wayland-scanner qt6.wrapQtAppsHook ];
    buildInputs = with pkgs; [ qt6.qtbase qt6.qtdeclarative wayland libGL ];
    cmakeFlags = [ "-DLICKINTOSH_QML_INSTALL_DIR=qml" "-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON" ];
  };
in
pkgs.runCommand "lickintosh-shell-hub-profile" { } ''
  mkdir -p "$out"
  cp -r ${src}/src "$out/quickshell"
  chmod -R u+w "$out/quickshell"
  # Not needed to run the shell: README images (one kept as the picker preview) and the cursor theme.
  cp ${src}/src/assets/readme/dock.gif "$out/preview.gif"
  rm -rf "$out/quickshell/assets/readme" "$out/quickshell/assets/MacOS-Tahoe-Cursor"
  mkdir -p "$out/plugins" "$out/qml" "$out/qt-plugins" "$out/bin"
  # Wallpaper thumbnails and the colour picker need these; the rest is on the system PATH.
  for tool in ${pkgs.imagemagick} ${pkgs.hyprpicker}; do
    for binary in "$tool"/bin/*; do ln -s "$binary" "$out/bin/"; done
  done
  # Qt modules the shell imports that quickshell's own wrapper does not ship.
  for module in ${pkgs.qt6.qtmultimedia} ${pkgs.qt6.qtgraphs}; do
    for entry in "$module"/lib/qt-6/qml/*; do ln -s "$entry" "$out/qml/"; done
    for entry in "$module"/lib/qt-6/plugins/*; do
      if [ -d "$out/qt-plugins/$(basename "$entry")" ]; then continue; fi
      ln -s "$entry" "$out/qt-plugins/"
    done
  done
  ln -s ${plugin}/lib/lickintosh_blur.so "$out/plugins/lickintosh_blur.so"
  cp -r ${qmlModule}/qml/. "$out/qml/" 2>/dev/null || cp -r ${qmlModule}/lib/qt6/qml/. "$out/qml/"
  cp ${src}/LICENSE "$out/"
''
