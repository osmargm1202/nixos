"""Merge the GNOME extension selection at graphical login."""
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio

UUID = "x13-focus-shortcuts@orgm.local"
INCOMPATIBLE = "gnome-ui-tune@itstime.tech"
KEEP_LEGACY = "--keep-legacy-ui-extension"
arguments = sys.argv[1:]
settings = Gio.Settings.new("org.gnome.shell")
enabled = settings.get_strv("enabled-extensions")
wanted = [uuid for uuid in enabled if uuid != INCOMPATIBLE or KEEP_LEGACY in arguments]
required = [UUID, *(arg for arg in arguments if arg != KEEP_LEGACY)]
for uuid in required:
    if uuid not in wanted:
        wanted.append(uuid)
if wanted != enabled:
    settings.set_strv("enabled-extensions", wanted)
disabled = settings.get_strv("disabled-extensions")
remaining = [uuid for uuid in disabled if uuid not in required]
if remaining != disabled:
    settings.set_strv("disabled-extensions", remaining)
Gio.Settings.sync()
