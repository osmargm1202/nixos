"""Publish a PNG of the current GNOME wallpaper for the login screen."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

import gi

gi.require_version("GdkPixbuf", "2.0")
gi.require_version("GnomeBG", "4.0")
from gi.repository import GdkPixbuf, Gio, GLib, GnomeBG


def current_image(path):
    if path.suffix.lower() != ".xml":
        return path
    slideshow = GnomeBG.BGSlideShow.new(str(path))
    if not slideshow.load():
        raise ValueError("could not load the GNOME wallpaper slideshow")
    progress, _, _, before, after = slideshow.get_current_slide(3840, 2160)
    selected = after if after and progress >= 0.5 else before
    if not selected:
        raise ValueError("the GNOME wallpaper slideshow has no current image")
    return path.parent / selected


def publish(source, target):
    with tempfile.TemporaryDirectory(prefix=".wallpaper-", dir=target.parent) as directory:
        png = Path(directory) / "background.png"
        if source.suffix.lower() == ".jxl":
            subprocess.run(["djxl", str(source), str(png)], check=True, timeout=30,
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        else:
            _, width, height = GdkPixbuf.Pixbuf.get_file_info(str(source))
            if max(width, height) > 3840:
                image = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(source), 3840, 3840, True)
            else:
                image = GdkPixbuf.Pixbuf.new_from_file(str(source))
            image.savev(str(png), "png", [], [])
        png.chmod(0o644)
        os.replace(png, target)


def main():
    target = Path(sys.argv[1])
    desktop = Gio.Settings.new("org.gnome.desktop.background")
    interface = Gio.Settings.new("org.gnome.desktop.interface")
    previous = None
    last_error = None

    def refresh(*_):
        nonlocal previous, last_error
        try:
            dark = interface.get_string("color-scheme") == "prefer-dark"
            uri = desktop.get_string("picture-uri-dark" if dark else "picture-uri")
            if not uri or desktop.get_string("picture-options") == "none":
                target.unlink(missing_ok=True)
                previous = None
            else:
                path = Gio.File.new_for_uri(uri).get_path()
                if path is None:
                    raise ValueError("the GNOME wallpaper is not a local file")
                source = current_image(Path(path))
                info = source.stat()
                signature = (source, info.st_ino, info.st_size, info.st_mtime_ns)
                if signature != previous or not target.is_file():
                    publish(source, target)
                    previous = signature
            last_error = None
        except (GLib.Error, OSError, ValueError, subprocess.SubprocessError) as error:
            if str(error) != last_error:
                print(f"GDM wallpaper: {error}", file=sys.stderr, flush=True)
                last_error = str(error)
        return GLib.SOURCE_CONTINUE

    desktop.connect("changed::picture-uri", refresh)
    desktop.connect("changed::picture-uri-dark", refresh)
    desktop.connect("changed::picture-options", refresh)
    interface.connect("changed::color-scheme", refresh)
    refresh()
    # Follow slideshow boundaries and replacements made at the same path.
    GLib.timeout_add_seconds(30, refresh)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
