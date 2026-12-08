#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "$ROOT/dotfiles/config/programs/development/.local/bin/nix-keep" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

helper = sys.argv[1]

def command(*args, env=None, check=True):
    return subprocess.run(args, env=env, check=check, text=True, capture_output=True)

with tempfile.TemporaryDirectory(prefix='nix-keep-') as directory:
    root = Path(directory)
    bases, children = [], []
    for number in range(1, 5):
        child = root / f'child-{number}'
        child.mkdir()
        (child / 'identity').write_text(f'windows-vfio-{number}\n')
        child_path = command('nix-store', '--add', str(child)).stdout.strip()
        children.append(child_path)
        base = root / f'base-{number}'
        base.mkdir()
        (base / 'identity').write_text(f'base-{number}\n')
        (base / 'boot.json').write_text(json.dumps({
            'org.nixos.specialisation.v1': {
                'windows-vfio': {'org.nixos.bootspec.v1': {'toplevel': child_path}}
            }
        }))
        bases.append(command('nix-store', '--add', str(base)).stdout.strip())

    def scenario(name, args, expected, *, live=None, booted=None, selected=4, fails=False, dry=False, gap=False):
        case = root / name
        case.mkdir()
        profile = case / 'system'
        run = case / 'run'
        run.mkdir()
        for base in bases:
            command('nix-env', '--profile', str(profile), '--set', base)
        if selected != 4:
            command('nix-env', '--profile', str(profile), '--switch-generation', str(selected))
        if gap:
            command('nix-env', '--profile', str(profile), '--delete-generations', '2')
        if live is not None:
            (run / 'current-system').symlink_to(live)
        if booted is not None:
            (run / 'booted-system').symlink_to(booted)
        before = profile.resolve()
        environment = dict(os.environ, NIX_KEEP_PROFILE=str(profile), NIX_KEEP_RUN_DIR=str(run))
        result = command('bash', helper, *args, env=environment, check=False)
        assert (result.returncode != 0) == fails, (name, result.stdout, result.stderr)
        remaining = sorted(int(path.name.split('-')[-2]) for path in case.glob('system-*-link'))
        assert remaining == expected, (name, remaining, result.stdout, result.stderr)
        assert profile.resolve() == before, (name, 'selected profile changed')
        if dry:
            assert 'Simulación' in result.stdout, (name, result.stdout)
        print(f'PASS {name}: generations {remaining}')

    scenario('default-two', [], [3, 4])
    scenario('explicit-three', ['3'], [2, 3, 4])
    scenario('latest-one', ['1'], [4])
    scenario('large-count', ['99999999999999999999999999999999'], [1, 2, 3, 4])
    scenario('rollback-selection', ['1'], [2, 4], selected=2)
    scenario('running-specialisation', ['1'], [1, 2, 4], live=children[1], booted=children[0])
    scenario('running-base', ['1'], [2, 4], live=bases[1])
    scenario('dry-run', ['1', '--dry-run'], [1, 2, 3, 4], dry=True)
    scenario('generation-gap', [], [3, 4], gap=True)
    scenario('unmapped-live-state', ['1'], [1, 2, 3, 4], live=directory, fails=True)
    scenario('unmapped-boot-state', ['1'], [1, 2, 3, 4], booted=directory, fails=True)
    for index, args in enumerate([['0'], ['-1'], ['abc'], ['1', '2'], ['--unknown']]):
        scenario(f'invalid-{index}', args, [1, 2, 3, 4], fails=True)
PY
