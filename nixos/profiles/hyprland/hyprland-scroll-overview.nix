{ lib, fetchFromGitHub, hyprland, mkHyprlandPlugin, lua5_4 }:
let
  sources = {
    "0.55.4" = {
      rev = "cfc23b194ba9378d1606c7aa73060f6ffbe38445";
      hash = "sha256-hjzhIWCmaqVtyCy2ZE1+pM3Q2BvAGuC8zQZSj1AtORA=";
    };
    "0.57.2" = {
      rev = "3f8df16649dc13ddf6015003f05c6739704f69d0";
      hash = "sha256-qDglf+W130IiLabvhaz6R0acai5+Wcg3lkxKy26RDZ0=";
    };
  };
  source = sources.${hyprland.version}
    or (throw "ScrollOverview has no pin for Hyprland ${hyprland.version}");
in
mkHyprlandPlugin {
  pluginName = "hyprland-scroll-overview";
  version = source.rev;
  inherit hyprland;
  src = fetchFromGitHub {
    owner = "yayuuu";
    repo = "hyprland-scroll-overview";
    inherit (source) rev hash;
  };
  buildInputs = [ lua5_4 ];
  postPatch = lib.optionalString (hyprland.version == "0.57.2") ''
    # Keep the native decoration renderer. The optional hyprbars transforms
    # hook global GL calls and crash before the overview is opened.
    substituteInPlace main.cpp \
      --replace-fail '    OverviewWindow::initDecorationRenderer();' "" \
      --replace-fail '    OverviewWindow::cleanupDecorationRenderer();' ""
    substituteInPlace Window.cpp \
      --replace-fail 'if (layer == DECORATION_LAYER_UNDER && isOverviewHyprbarDecoration(deco.get()))' \
                     'if (rectHook && layer == DECORATION_LAYER_UNDER && isOverviewHyprbarDecoration(deco.get()))'
  '';
  dontConfigure = true;
  enableParallelBuilding = true;
  buildPhase = ''
    runHook preBuild
    make all
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 scrolloverview.so "$out/lib/libscrolloverview.so"
    runHook postInstall
  '';
  passthru.hyprlandForPlugin = hyprland;
  meta = {
    description = "Niri-style workspace overview for Hyprland";
    homepage = "https://github.com/yayuuu/hyprland-scroll-overview";
    license = lib.licenses.bsd3;
  };
}
