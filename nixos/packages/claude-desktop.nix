{ pkgs }:

pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  version = "19.28495.1";

  src = pkgs.fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${finalAttrs.version}_amd64.deb";
    hash = "sha256-7gNp7lCd9oaaYYHqPPJdCBWo+4AomatZUbJi5Gj1sBE=";
  };

  nativeBuildInputs = with pkgs; [
    autoPatchelfHook
    dpkg
    makeWrapper
    wrapGAppsHook3
  ];
  buildInputs = with pkgs; [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libcap_ng
    libgbm
    libseccomp
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    pipewire
    stdenv.cc.cc.lib
    systemdLibs
  ];
  runtimeDependencies = with pkgs; [ libGL libnotify libsecret ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile "$src" | tar --extract --no-same-owner --no-same-permissions
    runHook postUnpack
  '';
  dontBuild = true;
  dontStrip = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib" "$out/share/mime/packages"
    cp -r usr/lib/claude-desktop "$out/lib/"
    cp -r usr/share/{applications,icons,pixmaps} "$out/share/"
    substituteInPlace "$out/share/applications/com.anthropic.Claude.desktop" \
      --replace-fail 'Exec=claude-desktop ' "Exec=$out/bin/claude-desktop "
    install -m644 usr/lib/claude-desktop/resources/linux-mime/com.anthropic.Claude.xml \
      "$out/share/mime/packages/"
    runHook postInstall
  '';

  preFixup = ''
    makeWrapper "$out/lib/claude-desktop/claude-desktop" "$out/bin/claude-desktop" \
      "''${gappsWrapperArgs[@]}" \
      --add-flags --disable-setuid-sandbox \
      --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.xdg-utils pkgs.glib ]}
  '';

  meta = {
    description = "Official Claude desktop application for Linux";
    homepage = "https://code.claude.com/docs/en/desktop-linux";
    license = pkgs.lib.licenses.unfree;
    mainProgram = "claude-desktop";
    platforms = [ "x86_64-linux" ];
  };
})
