#!/usr/bin/env python3
"""Exercise profile migration without a real NetworkManager or stored secrets."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]

class Profiles(unittest.TestCase):
    def test_only_wifi_metadata_changes_and_no_network_is_activated(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);log=root/'calls.jsonl'
            fake=root/'nmcli'
            fake.write_text('''#!/usr/bin/env python3
import json,os,sys
from pathlib import Path
args=sys.argv[1:]
with Path(os.environ['NM_FIXTURE_LOG']).open('a') as f:f.write(json.dumps(args)+'\\n')
if args==['-g','UUID','connection','show']:print('wifi-home\\nwifi-other\\neth')
elif args[:2]==['-g','connection.type']:print('802-3-ethernet' if args[-1]=='eth' else '802-11-wireless')
elif args[:2]==['-g','connection.id']:print('ARCH' if args[-1]=='wifi-home' else 'Other network')
''');fake.chmod(0o755)
            subprocess.run(['bash',str(ROOT/'nixos/hosts/jarq/wifi-profile-defaults.sh')],check=True,
                           env={**os.environ,'PATH':str(root)+os.pathsep+os.environ['PATH'],'NM_FIXTURE_LOG':str(log)})
            calls=[json.loads(line) for line in log.read_text().splitlines()]
            changes=[row for row in calls if row[:2]==['connection','modify']]
            self.assertTrue(changes)
            self.assertTrue(all(row[3] in {'wifi-home','wifi-other'} for row in changes))
            self.assertTrue(any(row[3]=='wifi-home' and '100' in row for row in changes))
            self.assertFalse(any('connection.autoconnect' in row and row[3]=='wifi-other' for row in changes))
            self.assertFalse(any('up' in row or 'down' in row or 'disconnect' in row or '--show-secrets' in row for row in calls))
            self.assertFalse(any('security.psk' in item for row in calls for item in row))

if __name__=='__main__':unittest.main()
