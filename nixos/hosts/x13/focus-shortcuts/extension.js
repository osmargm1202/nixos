import Gio from 'gi://Gio';
import Shell from 'gi://Shell';
import Meta from 'gi://Meta';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const apps = {
    console: 'org.gnome.Console.desktop',
    firefox: 'firefox.desktop',
    files: 'org.gnome.Nautilus.desktop',
};

// Match the same game windows as Hyprland and i3, including Proton's Steam ID.
const games = /^(?:steam_app_[0-9]+|dota2|gamescope|EtG\.x86_64)$/i;

export default class FocusShortcuts extends Extension {
    enable() {
        this._clipboard = Gio.DBusExportedObject.wrapJSObject(
            '<node><interface name="org.orgm.DesktopMenus">' +
            '<method name="ShowClipboard"><arg type="b" direction="out"/></method>' +
            '<method name="GetFocusedApps"><arg type="s" direction="out"/></method>' +
            '</interface></node>', this);
        this._clipboard.export(Gio.DBus.session, '/org/orgm/DesktopMenus');
        const settings = this.getSettings();
        this._attentionSignals = ['window-demands-attention', 'window-marked-urgent'].map(signal =>
            global.display.connect(signal, (_display, window) => {
                if (settings.get_boolean('focus-games-on-attention'))
                    this._activateGame(window);
            }));
        for (const [name, desktopId] of Object.entries(apps)) {
            Main.wm.addKeybinding(name, settings, Meta.KeyBindingFlags.NONE,
                Shell.ActionMode.NORMAL, () => {
                    const app = Shell.AppSystem.get_default().lookup_app(desktopId);
                    if (!app)
                        return;
                    const windows = app.get_windows();
                    windows.sort((a, b) => b.get_user_time() - a.get_user_time());
                    if (windows.length)
                        Main.activateWindow(windows[0]);
                    else if (app.get_state() !== Shell.AppState.STARTING)
                        app.activate();
                });
        }
    }

    _activateGame(window) {
        if (!window || Main.sessionMode.isLocked || Main.sessionMode.isGreeter ||
            window.has_focus() || window.is_skip_taskbar() ||
            !games.test(window.get_wm_class() ?? ''))
            return;

        Main.activateWindow(window);
    }

    ShowClipboard() {
        if (Main.sessionMode.isLocked || Main.sessionMode.isGreeter)
            return false;
        const indicator = Main.panel.statusArea.clipboardIndicator;
        if (!indicator?.menu)
            return false;
        indicator.menu.open();
        return true;
    }

    GetFocusedApps() {
        if (Main.sessionMode.isLocked || Main.sessionMode.isGreeter)
            return '[]';
        const window = global.display.focus_window;
        if (!window)
            return '[]';
        const app = Shell.WindowTracker.get_default().get_window_app(window);
        return JSON.stringify([app?.get_id(), window.get_wm_class()].filter(Boolean));
    }

    disable() {
        for (const id of this._attentionSignals)
            global.display.disconnect(id);
        this._attentionSignals = [];
        this._clipboard?.unexport();
        this._clipboard = null;
        for (const name of Object.keys(apps))
            Main.wm.removeKeybinding(name);
    }
}
