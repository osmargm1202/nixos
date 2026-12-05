// Exercise the shipped extension, not a second model of its behavior.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../nixos/hosts/x13/focus-shortcuts/extension.js'), 'utf8');
const bindings = new Map();
const signals = new Map();
const focused = [];
let focusGames = false;
let launches = 0;
let windows = [];
let state = 0;
const app = {get_windows: () => windows, get_state: () => state, activate: () => launches++};
const ids = [];
let exported = false;
let opened = 0;
const context = {
    Gio: {DBus: {session: {}}, DBusExportedObject: {wrapJSObject: () => ({export() {exported = true;}, unexport() {exported = false;}})}},
    Extension: class {getSettings() {return {get_boolean: () => focusGames}; }},
    global: {display: {
        connect: (signal, callback) => (signals.set(signal, callback), signal),
        disconnect: signal => signals.delete(signal),
    }},
    Shell: {AppState: {STARTING: 1}, AppSystem: {get_default: () => ({lookup_app: id => {ids.push(id); return app;}})}, ActionMode: {NORMAL: 1}},
    Meta: {KeyBindingFlags: {NONE: 0}},
    Main: {sessionMode: {isLocked: false, isGreeter: false}, panel: {statusArea: {}}, activateWindow: w => focused.push(w), wm: {
        addKeybinding: (name, settings, flags, mode, callback) => bindings.set(name, callback),
        removeKeybinding: name => bindings.delete(name),
    }},
};
vm.createContext(context);
vm.runInContext(source.replace(/^import .*;\n/gm, '').replace('export default class', 'globalThis.Shortcuts = class'), context);
const extension = new context.Shortcuts();
extension.enable();
assert.deepEqual([...bindings.keys()].sort(), ['console', 'files', 'firefox']);
for (const [name, id] of [['console', 'org.gnome.Console.desktop'], ['firefox', 'firefox.desktop'], ['files', 'org.gnome.Nautilus.desktop']]) {
    windows = []; state = 0; launches = 0; focused.length = 0;
    bindings.get(name)();
    assert.equal(ids.at(-1), id);
    assert.equal(launches, 1);
    assert.equal(focused.length, 0);
    state = 1;
    bindings.get(name)();
    assert.equal(launches, 1, 'STARTING must not launch a duplicate');
    const old = {get_user_time: () => 10};
    const recent = {get_user_time: () => 20, minimized: true, workspace: 'other'};
    windows = [old, recent];
    bindings.get(name)();
    assert.equal(focused.at(-1), recent, 'focus most recent, even minimized/on another workspace');
    assert.equal(launches, 1, 'existing window must not create a tab/window');
    state = 0; windows = [old];
    bindings.get(name)();
    assert.equal(focused.at(-1), old, 'ordinary existing window remains focusable');
    assert.equal(launches, 1);
}
assert.equal(exported, true);
assert.equal(extension.ShowClipboard(), false, 'absent clipboard extension fails safely');
context.Main.panel.statusArea.clipboardIndicator = {menu: {open() {opened++;}}};
assert.equal(extension.ShowClipboard(), true);
assert.equal(opened, 1);
const game = (wmClass, hasFocus = false, skipTaskbar = false) => ({
    get_wm_class: () => wmClass,
    has_focus: () => hasFocus,
    is_skip_taskbar: () => skipTaskbar,
});
const demand = window => signals.get('window-demands-attention')(null, window);
const urgent = window => signals.get('window-marked-urgent')(null, window);
focused.length = 0;
demand(game('dota2'));
assert.deepEqual(focused, [], 'hosts without game focus keep GNOME defaults');
focusGames = true;
demand(game('dota2'));
const dota = focused[0];
assert.equal(dota.get_wm_class(), 'dota2');
const proton = game('Steam_App_570');
urgent(proton);
assert.equal(focused[1], proton);
for (const ignored of [null, game(null), game('steam'), game('steam_app_570_helper'),
    game('dota2', true), game('dota2', false, true)])
    demand(ignored);
assert.deepEqual(focused, [dota, proton], 'ignore Steam, other windows and windows already focused');
context.Main.sessionMode.isGreeter = true;
urgent(game('gamescope'));
context.Main.sessionMode.isGreeter = false;
context.Main.sessionMode.isLocked = true;
demand(game('EtG.x86_64'));
assert.equal(focused.length, 2, 'never activate a window on the lock screen or greeter');
assert.equal(extension.ShowClipboard(), false, 'never show clipboard on lock screen');
assert.equal(opened, 1);
extension.disable();
assert.equal(exported, false, 'disable unexports the clipboard interface');
assert.equal(bindings.size, 0, 'disable unregisters every binding');
assert.equal(signals.size, 0, 'disable disconnects game attention signals');
console.log('PASS: shipped X13 extension focus/open, STARTING guard and disable lifecycle');
