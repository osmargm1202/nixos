{ pkgs }:
pkgs.symlinkJoin {
  name = "i3-tools-${pkgs.i3.version}";
  paths = [ pkgs.i3 ];
  # Multi-desktop hosts register their own i3 session with the display manager.
  postBuild = ''
    rm -r "$out/share/xsessions"
  '';
}
