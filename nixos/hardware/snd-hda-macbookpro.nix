# Cirrus CS8409 audio for 2016-2017 MacBook Pros (e.g. MacBookPro14,1).
# The in-tree snd-hda-codec-cs8409 has no Apple amplifier/jack setup (and broke
# further in 6.17), so speakers AND the headphone jack stay silent. This builds
# davidjo/snd_hda_macbookpro the way its install.cirrus.driver.sh does: take the
# running kernel's own sound/hda sources, overlay the Apple files, patch, build
# one module, and install it under updates/ so it wins over the in-tree one.
{ config, lib, pkgs, ... }:
let
  kernel = config.boot.kernelPackages.kernel;
  kver = kernel.modDirVersion;
  # The kernel's own makeFlags carry O=$(buildRoot) for building the kernel itself.
  moduleFlags = lib.filter (f: !(lib.hasPrefix "O=" f) && !(lib.hasPrefix "--eval" f)) kernel.makeFlags;
  snd-hda-macbookpro = pkgs.stdenv.mkDerivation {
    pname = "snd-hda-codec-cs8409-apple";
    version = "2026-11-14-${kver}";
    src = pkgs.fetchFromGitHub {
      owner = "davidjo";
      repo = "snd_hda_macbookpro";
      rev = "1931615d723899f64b352e9e7ed2368c21c49728";
      hash = "sha256-lpzhaw57AyWO/Kcwc7lhI7ZbW4l6WFYG0saWOjcRmPk=";
    };
    nativeBuildInputs = kernel.moduleBuildDependencies ++ [ pkgs.xz ];
    hardeningDisable = [ "pic" "format" ];
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      mkdir -p build
      tar --strip-components=2 -xf ${kernel.src} --directory=build \
        linux-${kernel.version}/sound/hda
      hda=$PWD/build/hda
      cp makefiles/Makefile        $hda/Makefile
      cp makefiles/Makefile_common $hda/common/Makefile
      cp makefiles/Makefile_codecs $hda/codecs/Makefile
      cp makefiles/Makefile_cirrus $hda/codecs/cirrus/Makefile
      for f in cirrus_apple.h patch_cirrus_boot84.h patch_cirrus_new84.h \
               patch_cirrus_real84.h patch_cirrus_hda_generic_copy.h patch_cirrus_real84_i2c.h; do
        cp patch_cirrus/$f $hda/codecs/cirrus/
      done
      chmod -R u+w build
      # Newer stable kernels turned codec->jacktbl from a snd_array into a linked
      # list (jacktbl/jacktbl_last/jacktbl_used); the Apple code copies hda_jack.c
      # helpers that touch it, so adapt them only when the kernel has the new API.
      if grep -q jacktbl_used ${kernel.dev}/lib/modules/${kver}/source/include/sound/hda_codec.h; then
        patch -p1 -d $hda/codecs/cirrus < ${./snd-hda-macbookpro-jacktbl-list.patch}
      fi
      (cd $hda && patch -b -p1 < ../../patch_cs8409.c.diff && patch -b -p1 < ../../patch_cs8409.h.diff)
      make ${lib.escapeShellArgs moduleFlags} \
        -C ${kernel.dev}/lib/modules/${kver}/build M=$hda \
        CFLAGS_MODULE="-DAPPLE_PINSENSE_FIXUP -DAPPLE_CODECS -DCONFIG_SND_HDA_RECONFIG=1 -Wno-unused-variable -Wno-unused-function" \
        modules
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -D -m644 build/hda/codecs/cirrus/snd-hda-codec-cs8409.ko \
        $out/lib/modules/${kver}/updates/snd-hda-codec-cs8409.ko
      # The kernel's built-in xz decoder only accepts CRC32 and a small dictionary
      # (newer xz defaults fail with "decompression failed with status 6").
      xz -f -C crc32 --lzma2=dict=1MiB $out/lib/modules/${kver}/updates/snd-hda-codec-cs8409.ko
      runHook postInstall
    '';
    meta = {
      description = "Cirrus CS8409 + Apple amplifier driver for MacBook Pro audio";
      license = lib.licenses.gpl2Only;
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  boot.extraModulePackages = [ snd-hda-macbookpro ];
}
