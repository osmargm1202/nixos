{ pkgs }:
let
  source = pkgs.fetchFromGitHub {
    owner = "t4lentles5";
    repo = "minflair";
    rev = "c2a7066a55cf0c19ffaa16490577f185e74b8a2f"; # v2.4.0
    hash = "sha256-C8Ht3g670t5DCRitB/Tabz3iiYLvP41aeMwJuiS21Ls=";
  };
  tools = with pkgs; [
    awww brightnessctl cava cliphist grim hyprsunset imagemagick jq
    pamixer playerctl python3 slurp wl-clipboard xxhash
  ];
in
pkgs.runCommand "minflair-shell-hub-profile" { nativeBuildInputs = [ pkgs.patch ]; } ''
  cp -r ${source}/config .
  chmod -R u+w config
  patch -p1 < ${./minflair-shell-hub.patch}

  mkdir -p "$out/bin"
  mv config/quickshell "$out/quickshell"
  cp ${source}/assets/preview.webp "$out/preview.webp"
  cp ${source}/LICENSE "$out/"
  awk -F '\t' '$4 == 0 { print $1 }' "$out/quickshell/components.tsv" > "$out/disabled-components"
  for tool in ${toString tools}; do
    for binary in "$tool"/bin/*; do ln -s "$binary" "$out/bin/"; done
  done
  patchShebangs "$out/quickshell"
''
