#!/usr/bin/python3
"""Recover only the configured disk; never detach a different live device."""
import json
import os
from pathlib import Path
import stat
import subprocess
import sys

def _list(name, default):
    return tuple(item for item in os.environ.get(name, default).split(',') if item)


# Overridable through the environment so the NixOS module can declare them.
UUID = os.environ.get('STORAGE_RECOVERY_UUID', 'EE4064E04064B0CF')
DEVICE = Path('/dev/disk/by-uuid') / UUID
TARGET = os.environ.get('STORAGE_RECOVERY_TARGET', '/mnt/storage')
MOUNT_UNIT = os.environ.get('STORAGE_RECOVERY_MOUNT_UNIT', 'mnt-storage.mount')
STATE = Path('/run/storage-recovery-consumers.json')
GENERATION = Path('/run/storage-recovery-generation')
# Systemd units and Docker containers that read the disk.
UNITS = _list('STORAGE_RECOVERY_UNITS', 'smb.service')
CONSUMERS = _list('STORAGE_RECOVERY_CONTAINERS', 'jellyfin,qbittorrent')


def storage_mounts(text):
    result = []
    for line in text.splitlines():
        parts = line.split()
        sep = parts.index('-')
        if parts[4] == TARGET and parts[sep + 1] != 'autofs':
            result.append({'device': parts[2], 'fstype': parts[sep + 1], 'options': parts[5]})
    return result


def classify(mounts, live, exists):
    if not mounts:
        return 'unmounted'
    if len(mounts) != 1 or mounts[0]['fstype'] != 'ntfs3':
        return 'foreign'
    mounted = mounts[0]
    if mounted['device'] == live and exists(mounted['device']):
        return 'readonly' if 'ro' in mounted['options'].split(',') else 'healthy'
    return 'foreign' if exists(mounted['device']) else 'stale'


def run(*args, timeout=35, check=True):
    return subprocess.run(args, text=True, capture_output=True, timeout=timeout, check=check)


def current():
    try:
        device = DEVICE.stat()
        live = f'{os.major(device.st_rdev)}:{os.minor(device.st_rdev)}' if stat.S_ISBLK(device.st_mode) else None
    except FileNotFoundError:
        live = None
    mounts = storage_mounts(Path('/proc/self/mountinfo').read_text())
    return classify(mounts, live, lambda dev: Path('/sys/dev/block', dev).exists()), live


def mount_identity():
    for line in Path('/proc/self/mountinfo').read_text().splitlines():
        parts = line.split()
        if parts[4] == TARGET and parts[parts.index('-') + 1] == 'ntfs3':
            return ':'.join((parts[0], parts[2], parts[3]))
    raise RuntimeError('Expected storage mount not found')


def save_consumers(include_running=True, include_inactive=False):
    if STATE.exists():
        return json.loads(STATE.read_text())
    data = {'units': [], 'containers': []}
    for unit in UNITS:
        active = run('systemctl', 'is-active', unit, check=False).stdout.strip()
        # Running units are restarted after a reconnect; units that failed because the
        # disk was missing when they started (dependency failed) are started again too.
        # When the disk is gone, systemd stops units that Require the mount before this
        # watchdog runs, so they show 'inactive' (not 'failed'): remember those too.
        if (active == 'active' and include_running) or active == 'failed' or (include_inactive and active == 'inactive'):
            data['units'].append(unit)
    for name in CONSUMERS:
        result = run('docker', 'inspect', '--format', '{{json .State}}', name, check=False)
        if result.returncode == 0:
            state = json.loads(result.stdout)
            if (state['Running'] and include_running) or (not state['Running'] and (state.get('Error') or state.get('ExitCode', 0) != 0)):
                data['containers'].append(name)
    temporary = STATE.with_suffix('.tmp')
    temporary.write_text(json.dumps(data))
    temporary.chmod(0o600)
    temporary.replace(STATE)
    return data


def restore_consumers():
    if not STATE.exists():
        return
    data = json.loads(STATE.read_text())
    if data['containers']:
        run('docker', 'restart', *data['containers'], timeout=65)
    if data.get('units'):
        run('systemctl', 'restart', *data['units'], timeout=65)
    STATE.unlink()
    if data['containers'] or data.get('units'):
        print('Restored storage consumers', flush=True)


def main():
    status, live = current()
    if '--check' in sys.argv:
        print(json.dumps({'status': status, 'connected_device': str(DEVICE.resolve()), 'major_minor': live}))
        return 0 if status == 'healthy' else 2
    if status in ('foreign', 'readonly'):
        raise RuntimeError(f'Refusing automatic changes: {status}')
    if status == 'healthy':
        identity = mount_identity()
        changed = not GENERATION.exists() or GENERATION.read_text() != identity
        save_consumers(include_running=changed)
        restore_consumers()
        GENERATION.write_text(identity)
        return 0
    if status == 'unmounted':
        save_consumers(include_inactive=True)
    if status == 'stale':
        print('Removing stale mount backed by a device no longer present', flush=True)
        data = save_consumers(include_inactive=True)
        if data['units']:
            run('systemctl', 'stop', *data['units'], timeout=65)
        if data['containers']:
            run('docker', 'stop', '-t', '15', *data['containers'], timeout=65)
        # No shell cwd or file lookup under the dead filesystem.
        run('systemctl', 'stop', MOUNT_UNIT, timeout=40, check=False)
        remaining, _ = current()
        if remaining == 'stale':
            # Lazy detach is permitted ONLY for a vanished backing device.
            run('umount', '--lazy', TARGET)
        elif remaining != 'unmounted':
            raise RuntimeError(f'Mount changed during recovery: {remaining}')
        if storage_mounts(Path('/proc/self/mountinfo').read_text()):
            raise RuntimeError('Old filesystem still mounted')
        run('systemctl', 'daemon-reload')
    if not DEVICE.exists():
        return 0
    run('systemctl', 'reset-failed', MOUNT_UNIT, check=False)
    run('systemctl', 'start', MOUNT_UNIT, timeout=40)
    if current()[0] != 'healthy':
        raise RuntimeError('Expected read-write mount did not appear')
    # Exercise actual directory I/O instead of trusting cached stat metadata.
    with os.scandir(TARGET) as entries:
        next(entries, None)
    restore_consumers()
    GENERATION.write_text(mount_identity())
    print('Storage recovered and directory I/O verified', flush=True)
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f'Storage recovery failed: {exc}', file=sys.stderr, flush=True)
        if isinstance(exc, subprocess.CalledProcessError):
            print(exc.stderr, file=sys.stderr)
        sys.exit(1)
