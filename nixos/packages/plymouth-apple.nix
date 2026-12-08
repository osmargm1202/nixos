{
  lib,
  runCommand,
  imagemagick,
  nerd-fonts,
  plymouth,
  logo,
}:
runCommand "plymouth-apple-bgrt" {
  nativeBuildInputs = [ imagemagick ];
  passthru.themeName = "apple-bgrt";
  meta.description = "Stock BGRT spinner with an Apple fallback and NixOS watermark";
} ''
  theme="$out/share/plymouth/themes/apple-bgrt"
  mkdir -p "$theme"
  cp ${plymouth}/share/plymouth/themes/spinner/*.png "$theme/"
  cp ${plymouth}/share/plymouth/themes/bgrt/bgrt.plymouth "$theme/apple-bgrt.plymouth"
  sed -i "s|^ImageDir=.*|ImageDir=$theme|" "$theme/apple-bgrt.plymouth"

  # Apple firmware does not export a BGRT boot logo, so the bgrt theme falls
  # back to this image: the Apple glyph (nf-fa-apple, U+F179), white on black.
  magick -background none -fill white \
    -font ${nerd-fonts.symbols-only}/share/fonts/truetype/NerdFonts/Symbols/SymbolsNerdFontMono-Regular.ttf \
    -pointsize 260 label:"$(printf '\357\205\271')" \
    -trim +repage -resize x160 -bordercolor none -border 10 \
    "$theme/bgrt-fallback.png"
  cp ${lib.escapeShellArg logo} "$theme/watermark.png"
''
