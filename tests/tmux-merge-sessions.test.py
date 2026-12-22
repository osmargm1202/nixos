#!/usr/bin/env python3
"""Every tmux session folds into one group called `main`.

Usage: python3 tests/tmux-merge-sessions.test.py /path/to/orgm-tmux-session
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

PACKAGE = Path(sys.argv[1]).resolve()
TMUX = shutil.which('tmux')

with tempfile.TemporaryDirectory(prefix='tmux-merge-') as directory:
    env = dict(os.environ, TMUX_TMPDIR=directory, HOME=directory)
    env.pop('TMUX', None)

    def run(*args):
        result = subprocess.run(args, env=env, text=True, capture_output=True, timeout=30)
        assert result.returncode == 0, (args, result.stdout, result.stderr)
        return result.stdout.strip()

    def tmux(*args):
        return run(TMUX, *args)

    def merge():
        return run(str(PACKAGE / 'bin/tmux-session'), 'merge')

    try:
        # What a restore left on lenovo: a stray numbered session and the old outer group.
        tmux('new-session', '-d', '-s', '4', '-n', 'stray')
        tmux('new-session', '-d', '-s', 'codeman', '-n', 'general')
        tmux('new-window', '-d', '-t', 'codeman:', '-n', 'dipre-san')
        tmux('new-window', '-d', '-t', 'codeman:', '-n', 'whatsapp')
        merge()
        assert tmux('list-sessions', '-F', '#S') == 'main', 'the session with the most windows becomes main'
        names = tmux('list-windows', '-t', '=main', '-F', '#W').split('\n')
        assert sorted(names) == ['dipre-san', 'general', 'stray', 'whatsapp'], names

        # Idempotent, and a later stray folds into the existing main.
        merge()
        tmux('new-session', '-d', '-s', 'extra', '-n', 'late')
        merge()
        assert tmux('list-sessions', '-F', '#S') == 'main'
        assert 'late' in tmux('list-windows', '-t', '=main', '-F', '#W').split('\n')

        # No server at all is not an error.
        tmux('kill-server')
        merge()
        print('PASS: stray and outer sessions fold into one main group, idempotently')
    finally:
        subprocess.run([TMUX, 'kill-server'], env=env, capture_output=True)
