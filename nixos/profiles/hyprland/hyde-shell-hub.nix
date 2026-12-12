{ pkgs }:
let
  source = pkgs.fetchFromGitHub {
    owner = "HyDE-Project";
    repo = "HyDE";
    rev = "cc824554ac63417d58253ea6764dc0045d963dce";
    hash = "sha256-WpsZmb4R9aePm958Xck50EOB0w36Xf7mFBbt+flB74o=";
  };
  wallpaper = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/HyDE-Project/hyde-themes/4c4bda0ce67385fe865dc42be75b8931608793c6/Configs/.config/hyde/themes/Tokyo%20Night/wallpapers/tokyo_pink.png";
    hash = "sha256-UZn2wThR9fMIF9AD6oTQVxebhx41aqpenmvGYdoFfFE=";
  };
in
pkgs.runCommand "hyde-shell-hub-profile" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  mkdir -p "$out/waybar" "$out/bin" "$out/lib" "$out/share"
  cp -r ${source}/Configs/.local/share/waybar/styles "$out/waybar/"
  cp ${source}/Configs/.config/waybar/includes/{global,border-radius}.css "$out/waybar/"
  chmod u+w "$out/waybar/styles/defaults.css"
  substituteInPlace "$out/waybar/styles/defaults.css" \
    --replace-fail '../../../../.config/waybar/includes/' '../'
  cp ${source}/Configs/.config/waybar/theme.css "$out/waybar/default.css"
  cp ${source}/Configs/.config/rofi/theme.rasi "$out/default.rasi"
  cp -r ${source}/Configs/.local/lib/hyde "$out/lib/"
  cp -r ${source}/Configs/.local/share/{hyde,wallbash} "$out/share/"
  cp ${source}/Configs/.local/bin/hyde-shell "$out/bin/"
  install -m755 ${./hyde-native.sh} "$out/bin/hyde-native"
  chmod -R u+w "$out/lib/hyde" "$out/share"
  mkdir -p "$out/lib/hyde/screenshot"
  ln -s ${pkgs.grimblast}/bin/grimblast "$out/lib/hyde/screenshot/grimblast"
  substituteInPlace "$out/lib/hyde/theme.import.py" \
    --replace-fail '["hyde-shell", "reload"]' '["orgm-hyde", "refresh-themes"]'
  substituteInPlace "$out/lib/hyde/theme.select.sh" \
    --replace-fail '"$LIB_DIR/hyde/theme.switch.sh" -s "$rofiSel"' 'orgm-hyde select-theme "$rofiSel"' \
    --replace-fail '-theme "''${ROFI_THEME_STYLE:-selector}"' '-theme "$ORGM_HYDE_ROFI/selector.rasi"'
  substituteInPlace "$out/lib/hyde/theme.patch.sh" \
    --replace-fail '["Sddm"]="/usr/share/sddm/themes"' '["Sddm"]="$HOME/.local/share/sddm/themes"'
  # Selecting history in a desktop shortcut must neither log its contents
  # nor delete the entry from the database shared with the other profiles.
  substituteInPlace "$out/lib/hyde/cliphist.sh" \
    --replace-fail '    echo "$selected_item"' '    :' \
    --replace-fail '        echo -e "$selected_item\t" | cliphist delete' '        :'
  for style in selector clipboard style_1; do
    substituteInPlace "$out/share/hyde/rofi/themes/$style.rasi" \
      --replace-fail '@theme "~/.config/rofi/theme.rasi"' '@theme "theme.rasi"' \
      --replace-quiet '@theme "~/.cache/hyde/wallbash/wallbash.rasi"' ""
  done
  patchShebangs "$out"
  cp ${source}/Source/assets/showcase_1.png "$out/preview.png"
  cp ${wallpaper} "$out/default.png"
  ln -s ${pkgs.awww}/bin/{awww,awww-daemon} ${pkgs.fzf}/bin/fzf \
    ${pkgs.imagemagick}/bin/magick ${pkgs.chafa}/bin/chafa "$out/bin/"
''
