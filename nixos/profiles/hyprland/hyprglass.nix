{
  stdenv,
  hyprland,
  pkg-config,
  pixman,
  libdrm,
  wayland,
  wayland-scanner,
  fetchFromGitHub,
}:
stdenv.mkDerivation {
  pname = "hyprglass";
  version = "1.2.0";

  src = fetchFromGitHub {
    owner = "hyprnux";
    repo = "hyprglass";
    rev = "56714382e7ee6a46826bc8586f6d68b662c60c8a";
    hash = "sha256-yWfeuLNVhoLYDmrFrZ8YDoHSFObwvKoplwHvTulPWTs=";
  };

  nativeBuildInputs = hyprland.nativeBuildInputs ++ [
    pkg-config
    wayland-scanner
  ];
  buildInputs = hyprland.buildInputs ++ [
    hyprland
    pixman
    libdrm
    wayland
  ];

  enableParallelBuilding = true;
  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    make -j"$NIX_BUILD_CORES" HYPRGLASS_VERSION="$version"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 hyprglass.so "$out/lib/hyprglass.so"
    runHook postInstall
  '';
}
