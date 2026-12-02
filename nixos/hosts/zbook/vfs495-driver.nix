{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  meson,
  ninja,
  pkg-config,
  python3,
  glib,
  gusb,
  libfprint-tod,
  openssl,
}:
let
  softpaq = fetchurl {
    url = "https://ftp.hp.com/pub/softpaq/sp84501-85000/sp84530.tar";
    hash = "sha256-3JEo+WVTLdAUDZvPZi73pBgLpf0YLF+AVhGcDpZ8A2Q=";
  };
in
stdenv.mkDerivation {
  pname = "libfprint-2-tod1-vfs495";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "Ahmad-b1995";
    repo = "vfs495-driver";
    rev = "a30ad91b81f56fc1681c9346b2d0103b97c0d277";
    hash = "sha256-0sBYG+zGxwfPhbAO1msqVBQyXLnFDCGg7rRrGXCG6oI=";
  };
  sourceRoot = "source/driver";

  nativeBuildInputs = [ meson ninja pkg-config python3 ];
  buildInputs = [ glib gusb libfprint-tod openssl ];
  doCheck = true;

  postPatch = ''
    substituteInPlace meson.build \
      --replace-fail "install_dir: libfprint_tod.get_variable(pkgconfig: 'tod_driversdir')" \
                     "install_dir: get_option('libdir') / 'libfprint-2/tod-1'"
    patchShebangs tests/umockdev
  '';

  # Extract the reader's command data from the pinned HP archive without
  # running the vendor binary or installing upstream's Debian hooks.
  postInstall = ''
    mkdir -p "$out/share/vfs495-driver"
    python3 "$NIX_BUILD_TOP/$sourceRoot/recipe/build-commands.py" ${softpaq} \
      "$out/share/vfs495-driver/commands.bin"
  '';

  passthru.driverPath = "/lib/libfprint-2/tod-1";
  meta.license = lib.licenses.lgpl21Plus;
}
