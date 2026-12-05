#!/usr/bin/env python3
"""Check the GDM overlay and live GNOME background settings in an isolated bus."""
import json
import os
from pathlib import Path
import shlex
import struct
import subprocess
import sys
import tempfile
import time
import zlib

ROOT = Path(__file__).resolve().parents[1]
PROJECTION = r'''s: let
  c=s.config; hm=c.home-manager.users.osmarg;
in {
  service={inherit (c.systemd.user.services."org.gnome.Shell@gdm") overrideStrategy restartIfChanged serviceConfig environment;};
  userService=c.systemd.user.services ? "org.gnome.Shell@user";
  serverService=c.specialisation.server.configuration.systemd.user.services ? "org.gnome.Shell@gdm";
  background=hm.dconf.settings."org/gnome/desktop/background" or {};
  sync=hm.systemd.user.services.orgm-gdm-wallpaper;
  schemas="${s.pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${s.pkgs.gsettings-desktop-schemas.name}/glib-2.0/schemas";
  gsettings="${s.pkgs.glib.bin}/bin/gsettings";
}'''


def write_png(path, pixel):
    def chunk(kind, data):
        return struct.pack("!I", len(data)) + kind + data + struct.pack("!I", zlib.crc32(kind + data))
    header = struct.pack("!IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
                     chunk(b"IDAT", zlib.compress(b"\0" + pixel)) + chunk(b"IEND", b""))


def follow_settings(config):
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        light, dark, target = [directory / name for name in ("light photo.png", "dark.png", "public.png")]
        write_png(light, b"\x11\x33\x55")
        write_png(dark, b"\x77\x99\xbb")
        env = dict(os.environ, GSETTINGS_SCHEMA_DIR=config["schemas"])
        media = "org.gnome.desktop.background"
        interface = "org.gnome.desktop.interface"

        def set_value(schema, key, value):
            subprocess.run([config["gsettings"], "set", schema, key, value], env=env, check=True)

        def wait_update(previous=None):
            for _ in range(40):
                if target.is_file():
                    data = target.read_bytes()
                    if data != previous:
                        assert data.startswith(b"\x89PNG\r\n\x1a\n")
                        assert target.stat().st_mode & 0o777 == 0o644
                        return data
                time.sleep(0.1)
            raise AssertionError("the published wallpaper did not update")

        set_value(media, "picture-uri", light.as_uri())
        set_value(media, "picture-uri-dark", dark.as_uri())
        set_value(interface, "color-scheme", "default")
        executable = shlex.split(config["sync"]["Service"]["ExecStart"][0])[0]
        process = subprocess.Popen([executable, str(target)], env=env)
        try:
            light_png = wait_update()
            set_value(interface, "color-scheme", "prefer-dark")
            dark_png = wait_update(light_png)
            set_value(media, "picture-uri-dark", light.as_uri())
            assert wait_update(dark_png) == light_png
            slideshow = directory / "slideshow.xml"
            slideshow.write_text('<background><static><duration>60</duration>'
                                 f'<file>{dark}</file></static></background>')
            set_value(media, "picture-uri-dark", slideshow.as_uri())
            assert wait_update(light_png) == dark_png
        finally:
            process.terminate()
            process.wait(timeout=5)


if len(sys.argv) > 1 and sys.argv[1] == "--isolated":
    follow_settings(json.loads(sys.argv[2]))
    sys.exit(0)

flake = sys.argv[1] if len(sys.argv) > 1 else str(ROOT)
for host in ("x13", "envy", "osmar"):
    config = json.loads(subprocess.check_output([
        "nix", "eval", "--impure", "--json", f"path:{flake}#nixosConfigurations.{host}", "--apply", PROJECTION
    ]))
    assert "picture-uri" not in config["background"]
    assert "picture-uri-dark" not in config["background"]
    assert not config["userService"] and not config["serverService"]
    assert config["sync"]["Unit"]["PartOf"] == ["gnome-session.target"]
    assert config["sync"]["Install"]["WantedBy"] == ["gnome-session.target"]
    service = config["service"]
    assert service["overrideStrategy"] == "asDropin" and not service["restartIfChanged"]
    assert service["environment"] == {}
    overlay = service["serviceConfig"]["Environment"].split("=", 2)[2]
    for variant in ("dark", "light"):
        css = (Path(overlay) / f"gnome-shell-{variant}.css").read_text()
        assert 'background-image: url("file:///var/lib/orgm-gdm/osmarg/background.png")' in css
    assert not (Path(overlay) / "gnome-shell-high-contrast.css").exists()

with tempfile.TemporaryDirectory() as home:
    env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=home, XDG_DATA_HOME=home, GIO_USE_VFS="local")
    env.pop("GSETTINGS_BACKEND", None)
    subprocess.run(["dbus-run-session", "--", sys.executable, __file__, "--isolated",
                    json.dumps(config)], env=env, check=True)
print("PASS: GDM-only overlay, light/dark and live wallpaper changes on a private dconf bus")
