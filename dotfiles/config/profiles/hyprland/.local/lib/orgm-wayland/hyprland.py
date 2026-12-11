"""Native Hyprland JSON/dispatch adapter for the shared Wayland desktop."""
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess


def request(kind):
    result = subprocess.run(['hyprctl', '-j', kind], check=True, capture_output=True, text=True, timeout=3)
    return json.loads(result.stdout)


def watch_dock(pid):
    """Keep NWG's hotspot active and pin the dock open on an empty workspace."""
    socket_path = (Path(os.environ['XDG_RUNTIME_DIR']) / 'hypr'
                   / os.environ['HYPRLAND_INSTANCE_SIGNATURE'] / '.socket2.sock')
    workspace_events = {'openwindow', 'closewindow', 'movewindowv2', 'workspacev2',
                        'focusedmon', 'activespecial', 'moveworkspacev2',
                        'monitoraddedv2', 'monitorremovedv2'}
    empty = None
    ready = False
    with socket.socket(socket.AF_UNIX) as events:
        events.connect(str(socket_path))
        with events.makefile() as lines:
            for line in lines:
                event, _, detail = line.rstrip().partition('>>')
                dock_closed = event == 'closelayer' and detail == 'nwg-dock'
                if event == 'openlayer' and detail == 'hotspot':
                    ready = True
                elif dock_closed:
                    ready = True
                elif not ready or event not in workspace_events:
                    continue
                try:
                    monitor = next((m for m in request('monitors') if m['focused']), None)
                    if monitor is None:
                        continue
                    visible = {monitor['activeWorkspace']['id'], monitor['specialWorkspace']['id']}
                    visible.discard(0)
                    next_empty = not any(w['id'] in visible and w['windows'] > 0
                                         for w in request('workspaces'))
                except (subprocess.SubprocessError, ValueError):
                    continue
                if next_empty and (empty is not True or dock_closed):
                    os.kill(pid, signal.SIGRTMIN + 2)
                elif not next_empty and empty is True:
                    os.kill(pid, signal.SIGRTMIN + 3)
                empty = next_empty


def lua_string(value):
    # Long strings keep workspace names literal, including quotes/backslashes
    # and would-be Lua code. Lua strips the one explicit initial newline.
    level = ''
    while ']' + level + ']' in value:
        level += '='
    return '[' + level + '[\n' + value + ']' + level + ']'


def dispatch(action, value=''):
    literal = lua_string(value)
    commands = {
        'focuswindow': 'hl.dsp.focus({window='+literal+'})',
        'workspace': 'hl.dsp.focus({workspace='+literal+'})',
        'togglespecialworkspace': 'hl.dsp.workspace.toggle_special('+literal+')',
        'exit': 'hl.dsp.exit()',
    }
    if action not in commands:
        raise ValueError('Acción de compositor no válida')
    result = subprocess.run(['hyprctl', 'dispatch', commands[action]], check=True,
                            capture_output=True, text=True, timeout=3)
    # Hyprctl can return exit zero for a rejected Lua expression.
    if result.stdout.strip() != 'ok':
        raise RuntimeError(result.stdout.strip() or result.stderr.strip() or 'Hyprland rechazó la acción')


class Backend:
    def __init__(self, request=request, dispatch=dispatch):
        self.request = request
        self.dispatch = dispatch

    def outputs(self):
        return self.request('monitors')

    def active_output(self):
        return next((o['name'] for o in self.outputs() if o.get('focused')), '')

    def windows(self):
        outputs = self.outputs()
        active = self.request('activewindow').get('address')
        items = []
        for c in self.request('clients'):
            address = c.get('address', '')
            if not c.get('mapped') or not re.fullmatch(r'0x[0-9a-fA-F]+', address):
                continue
            monitor = next((m for m in outputs if m['id'] == c.get('monitor')), {})
            workspace = c.get('workspace', {})
            shown = {monitor.get('activeWorkspace', {}).get('name'), monitor.get('specialWorkspace', {}).get('name')}
            at, size = c.get('at', [0, 0]), c.get('size', [0, 0])
            items.append(dict(id=address, name=' '.join((c.get('title') or c.get('class') or 'Ventana').split()),
                app=c.get('class', ''), workspace=workspace.get('name', ''),
                output=monitor.get('name', ''), focused=address == active,
                visible=not c.get('hidden', False) and workspace.get('name') in shown,
                rect=dict(x=at[0], y=at[1], width=size[0], height=size[1]), preview='',
                focus_order=c.get('focusHistoryID', 999999)))
        return sorted(items, key=lambda i: (not i['focused'], i['focus_order'] if i['focus_order'] >= 0 else 999999))

    def workspace_groups(self, items):
        groups = {}
        for item in items:
            name = item['workspace']
            if name not in groups:
                groups[name] = dict(name=name, number=int(name) if name.isdecimal() else -1, focused=False, items=[])
            groups[name]['items'].append(item)
            groups[name]['focused'] |= item['focused']
        return sorted(groups.values(), key=lambda g: (g['number'] < 0, g['number'], g['name']))

    def focus_window(self, address):
        if address in {item['id'] for item in self.windows()}:
            self.dispatch('focuswindow', 'address:'+address)

    def focus_selection(self, selection):
        if selection.startswith('workspace:'):
            name = selection.removeprefix('workspace:')
            if name in {item['workspace'] for item in self.windows()}:
                if name.startswith('special:'):
                    self.dispatch('togglespecialworkspace', name.removeprefix('special:'))
                else:
                    # Literal selector: names such as previous/e+1 are not navigation.
                    self.dispatch('workspace', 'name:'+name)
        else:
            self.focus_window(selection)

    def logout(self):
        self.dispatch('exit')

    def capture_window(self, address, destination):
        # No window-export client in this profile yet. Never substitute a region
        # of the desktop: it can show unrelated/private windows or lock content.
        return False


def install_shell(namespace, backend=None):
    backend = backend or Backend()
    g = namespace['main'].__globals__
    original_main = g['main']
    run = g['run']

    def menu_context():
        return dict(screen=backend.active_output(), colors=g['menu_colors']())

    def ipc(command):
        if command != 'exit':
            raise ValueError('Comando de compositor no válido')
        backend.logout()

    def choose_window(action='focus'):
        items = backend.windows()
        selected = g['pick']('Ventanas', [i['name'] for i in items], True)
        if selected.isdecimal() and int(selected) < len(items):
            backend.focus_window(items[int(selected)]['id'])

    def set_wallpaper(value):
        path = Path(value).expanduser().resolve(strict=True)
        if not path.is_file() or path.suffix.lower() not in g['MEDIA_SUFFIXES']:
            raise ValueError('Formato de fondo no admitido')
        run('hypr-wallpaper', 'set', str(path))

    def wallpaper(choose=False):
        if not choose:
            run('hypr-wallpaper', 'restore')
            return
        catalog = g['wallpaper_catalog']()
        if not g['graphical_wallpaper_picker'](catalog):
            value = g['pick']('Fondo de pantalla', [item['path'] for item in catalog['items']])
            if value:
                set_wallpaper(value)

    def game_mode_active():
        path = Path(os.environ.get('XDG_STATE_HOME', Path.home()/'.local/state'))/'hypr/game-mode'
        return path.is_file() and path.read_text().strip() == 'activated'

    def main(args):
        action = args[0] if args else 'menu'
        desktop = str(Path(g['ENTRYPOINT']).with_name('orgm-hyprland-desktop'))
        if action == 'dock-smart-hide':
            watch_dock(int(args[1]))
        elif action in ('control', 'audio', 'clipboard', 'windows'):
            run(desktop, *args)
        elif action == 'menu':
            run(desktop, 'control')
        elif action == 'menu-fallback':
            run('hypr-app-launcher')
        elif action == 'help':
            run('hypr-keybindings-help')
        elif action == 'screenshot':
            mode = args[1] if len(args) > 1 else 'region'
            if mode == 'region':
                g['screenshot'](mode)
                return
            if mode not in ('full', 'window'):
                raise ValueError('Modo de captura no válido')
            image = run('hyprshot', '-m', {'full': 'output', 'window': 'window'}[mode],
                        '--raw', capture_output=True).stdout
            g['edit_screenshot'](image)
        elif action in ('appearance', 'wallpaper-restore'):
            wallpaper()
        else:
            original_main(args)

    hooks = dict(COMPOSITOR='hyprland', main=main, ipc=ipc, choose_window=choose_window,
                 menu_context=menu_context, set_wallpaper=set_wallpaper, wallpaper=wallpaper,
                 game_mode_active=game_mode_active, game_mode_helper='hypr-game-mode', compositor='hyprland')
    g.update(hooks)
    namespace.update(hooks)
    return namespace


def install_desktop(namespace, backend=None):
    backend = backend or Backend()
    g = namespace['main'].__globals__
    hooks = dict(window_items=backend.windows, workspace_groups=backend.workspace_groups,
                 focus_selection=backend.focus_selection,
                 capture_previews=lambda *a, **kw: None,
                 capture_allowed=lambda: False)
    g.update(hooks)
    namespace.update(hooks)
    return namespace
