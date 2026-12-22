{ pkgs }:
let
  profiles = ../../../dotfiles/config/profiles;
  hyprland = "${profiles}/hyprland/.local";
  wayland = "${profiles}/wayland/.local";
  quickshell = import ../sway/quickshell.nix { inherit pkgs; };
  minflair = import ./minflair-shell-hub.nix { inherit pkgs; };
in
pkgs.runCommand "orgm-shell-hub" {
  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = [ pkgs.bash pkgs.python3 ];
} ''
  mkdir -p "$out/bin" "$out/libexec" "$out/lib/orgm-wayland"
  for script in orgm-shell-preview orgm-hyde orgm-hyprland orgm-hyprland-desktop hypr-wallpaper; do
    install -m755 "${hyprland}/bin/$script" "$out/libexec/"
  done
  install -m755 ${wayland}/bin/orgm-skwd-wallpaper "$out/libexec/"
  cat > "$out/libexec/cliphist" <<'EOF'
  #!${pkgs.bash}/bin/bash
  if [[ -n "''${ORGM_CLIPHIST_DB:-}" ]]; then
    exec ${pkgs.cliphist}/bin/cliphist -db-path "$ORGM_CLIPHIST_DB" "$@"
  fi
  exec ${pkgs.cliphist}/bin/cliphist "$@"
  EOF
  chmod +x "$out/libexec/cliphist"
  install -m644 ${hyprland}/lib/orgm-wayland/hyprland.py ${wayland}/lib/orgm-wayland/*.py "$out/lib/orgm-wayland/"
  cp -r ${profiles}/wayland/.config/quickshell/orgm-wallpapers "$out/"
  patchShebangs "$out/libexec"
  makeWrapper "$out/libexec/orgm-shell-preview" "$out/bin/orgm-shell-hub" \
    --set ORGM_SHELL_HUB_CONFIG "$out/orgm-wallpapers" \
    --set ORGM_MINFLAIR_ASSETS "${minflair}" \
    --prefix PATH : "$out/libexec:${pkgs.lib.makeBinPath [ quickshell pkgs.python3 ]}"
  ln -s orgm-shell-hub "$out/bin/orgm-shell-preview"
''
