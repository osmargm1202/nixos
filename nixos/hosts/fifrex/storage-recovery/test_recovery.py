import importlib.machinery
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

BASE = Path(__file__).resolve().parent
loader = importlib.machinery.SourceFileLoader('recovery', str(BASE / os.environ.get('HELPER', 'recover-storage')))
spec = importlib.util.spec_from_loader(loader.name, loader)
r = importlib.util.module_from_spec(spec)
loader.exec_module(r)

class RecoveryTests(unittest.TestCase):
    def test_cold_boot_failed_consumers_are_remembered(self):
        with tempfile.TemporaryDirectory() as d:
            def command(*args, **kw):
                if args[:2] == ('docker', 'inspect'):
                    # Failed during boot, before the watchdog could stop it.
                    return subprocess.CompletedProcess(args, 0, '{"Running":false,"ExitCode":128,"Error":"mount failed","Status":"exited"}\n')
                return subprocess.CompletedProcess(args, 0, '')
            with patch.object(r, 'STATE', Path(d)/'state.json'), patch.object(r, 'run', side_effect=command):
                self.assertEqual(r.save_consumers()['containers'], ['jellyfin', 'qbittorrent'])

    def test_absent_at_boot_records_consumers(self):
        with tempfile.TemporaryDirectory() as d, patch.object(r, 'current', return_value=('unmounted', None)), patch.object(r, 'DEVICE', Path('/nonexistent-storage-test')), patch.object(r, 'save_consumers') as save, patch.object(r, 'run'):
            r.main()
            save.assert_called_once()

    def test_healthy_mount_recovers_failed_consumers_once(self):
        with tempfile.TemporaryDirectory() as d:
            states = {'jellyfin': {'Running': False, 'ExitCode':128, 'Error':'mount failed'}, 'qbittorrent': {'Running':False, 'ExitCode':0, 'Error':''}}
            calls=[]
            def command(*args, **kw):
                calls.append(args)
                if args[:2] == ('docker','inspect'):
                    import json
                    return subprocess.CompletedProcess(args,0,json.dumps(states[args[-1]]))
                if args[:2] == ('docker','restart'):
                    for name in args[2:]: states[name]={'Running':True,'ExitCode':0,'Error':''}
                return subprocess.CompletedProcess(args,0,'')
            with patch.object(r,'STATE',Path(d)/'state.json'), patch.object(r,'GENERATION',Path(d)/'generation'), patch.object(r,'mount_identity',return_value='mount-1'), patch.object(r,'current',return_value=('healthy','8:17')), patch.object(r,'run',side_effect=command):
                r.main(); r.main()
                self.assertEqual([c for c in calls if c[:2]==('docker','restart')],[('docker','restart','jellyfin')])

    def test_changed_mount_restarts_running_consumers(self):
        with tempfile.TemporaryDirectory() as d:
            generation=Path(d)/'generation'; generation.write_text('old')
            def command(*args, **kw):
                if args[:2]==('docker','inspect'):
                    return subprocess.CompletedProcess(args,0,'{"Running":true,"ExitCode":0,"Error":""}')
                return subprocess.CompletedProcess(args,0,'')
            with patch.object(r,'STATE',Path(d)/'state.json'), patch.object(r,'GENERATION',generation), patch.object(r,'mount_identity',return_value='new'), patch.object(r,'current',return_value=('healthy','8:17')), patch.object(r,'run',side_effect=command) as run:
                r.main()
                self.assertIn(unittest.mock.call('docker','restart','jellyfin','qbittorrent',timeout=65),run.call_args_list)
                self.assertEqual(generation.read_text(),'new')

    def test_failed_restart_preserves_pending_recovery(self):
        with tempfile.TemporaryDirectory() as d:
            state=Path(d)/'state.json'; state.write_text('{"containers":["jellyfin"],"units":[]}')
            with patch.object(r,'STATE',state), patch.object(r,'run',side_effect=subprocess.CalledProcessError(1,['docker','restart'])):
                with self.assertRaises(subprocess.CalledProcessError): r.restore_consumers()
                self.assertTrue(state.exists())

    def test_foreign_or_readonly_never_changes_services(self):
        for status in ('foreign','readonly'):
            with patch.object(r,'current',return_value=(status,'8:17')), patch.object(r,'run') as run:
                with self.assertRaises(RuntimeError): r.main()
                run.assert_not_called()

    def test_mount_identity_uses_actual_ntfs_mount(self):
        text='10 1 0:3 / /mnt/storage rw - autofs systemd-1 rw\n20 1 8:17 / /mnt/storage rw - ntfs3 /dev/sdb1 rw\n'
        with patch.object(Path,'read_text',return_value=text):
            self.assertEqual(r.mount_identity(),'20:8:17:/')

    def test_safety_classification(self):
        exists=lambda dev: dev=='8:17'
        self.assertEqual(r.classify([{'device':'8:17','fstype':'ext4','options':'rw'}],'8:17',exists),'foreign')
        self.assertEqual(r.classify([{'device':'8:17','fstype':'ntfs3','options':'ro'}],'8:17',exists),'readonly')
        self.assertEqual(r.classify([{'device':'8:18','fstype':'ntfs3','options':'rw'}],'8:17',exists),'stale')

    def test_units_active_or_failed_are_remembered_and_restarted(self):
        with tempfile.TemporaryDirectory() as d:
            states = {'smb.service': 'active', 'jellyfin.service': 'failed', 'qbittorrent.service': 'inactive'}
            calls = []
            def command(*args, **kw):
                calls.append(args)
                if args[:2] == ('systemctl', 'is-active'):
                    return subprocess.CompletedProcess(args, 0, states[args[2]] + '\n')
                return subprocess.CompletedProcess(args, 0, '')
            units = ('smb.service', 'jellyfin.service', 'qbittorrent.service')
            with patch.object(r, 'UNITS', units), patch.object(r, 'CONSUMERS', ()), patch.object(r, 'STATE', Path(d)/'state.json'), patch.object(r, 'run', side_effect=command):
                self.assertEqual(r.save_consumers()['units'], ['smb.service', 'jellyfin.service'])
                r.restore_consumers()
            self.assertIn(('systemctl', 'restart', 'smb.service', 'jellyfin.service'), calls)

    def test_units_stopped_by_systemd_when_disk_vanishes_are_remembered(self):
        with tempfile.TemporaryDirectory() as d:
            states = {'samba-smbd.service': 'active', 'jellyfin.service': 'inactive', 'qbittorrent.service': 'inactive'}
            def command(*args, **kw):
                if args[:2] == ('systemctl', 'is-active'):
                    return subprocess.CompletedProcess(args, 0, states[args[2]] + '\n')
                return subprocess.CompletedProcess(args, 0, '')
            units = tuple(states)
            with patch.object(r, 'UNITS', units), patch.object(r, 'CONSUMERS', ()), patch.object(r, 'STATE', Path(d)/'state.json'), patch.object(r, 'run', side_effect=command):
                self.assertEqual(r.save_consumers(include_inactive=True)['units'], list(units))
            with patch.object(r, 'UNITS', units), patch.object(r, 'CONSUMERS', ()), patch.object(r, 'STATE', Path(d)/'other.json'), patch.object(r, 'run', side_effect=command):
                # A healthy disk must never resurrect a unit the admin stopped on purpose.
                self.assertEqual(r.save_consumers()['units'], ['samba-smbd.service'])

if __name__ == '__main__':
    unittest.main()
