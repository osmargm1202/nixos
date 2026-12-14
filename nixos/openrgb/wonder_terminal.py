"""Identify a foreground terminal program for the keyboard RGB service."""

from pathlib import Path
import re
import subprocess


PROGRAMS = {"btop": "btop", "codex": "codex", "claude": "claude-code", "claude-code": "claude-code"}
TITLE_PROGRAM = re.compile(r"^(btop|codex|claude(?:[- ]code)?)(?:$|[\s:])", re.IGNORECASE)


def process(pid):
    try:
        stat = Path(f"/proc/{pid}/stat").read_text()
        _, _, rest = stat.partition(" (")
        name, _, fields = rest.rpartition(") ")
        values = fields.split()
        return name, int(values[2]), int(values[4]), int(values[5])
    except (OSError, ValueError, IndexError):
        return "", 0, 0, 0


def children(pid):
    try:
        return [int(child) for child in Path(f"/proc/{pid}/task/{pid}/children").read_text().split()]
    except (OSError, ValueError):
        return []


def tmux_pane(client):
    try:
        output = subprocess.check_output(["tmux", "list-clients", "-F", "#{client_pid} #{pane_pid}"],
                                         text=True, timeout=0.15, stderr=subprocess.DEVNULL)
        for line in output.splitlines():
            caller, _, pane = line.partition(" ")
            if caller == str(client) and pane.isdecimal():
                return int(pane)
    except (OSError, subprocess.SubprocessError):
        pass
    return None


def foreground_program(root, foreground, *, follow_tmux=True):
    pending = [root]
    while pending:
        pid = pending.pop()
        name, group, _, _ = process(pid)
        if group == foreground:
            if name in PROGRAMS:
                return PROGRAMS[name]
            if follow_tmux and name in {"tmux", "tmux: client"}:
                pane = tmux_pane(pid)
                if pane is not None:
                    return foreground_program(pane, process(pane)[3], follow_tmux=False)
        pending.extend(children(pid))
    return None


def terminal_program(pid, title):
    if not isinstance(pid, int) or pid <= 0:
        return None
    sessions = []
    # Ignore helpers that inherited Kitty's own TTY. Each terminal session
    # spawned by Kitty has its own PTY.
    ttys = {process(pid)[2]}
    for child in children(pid):
        _, _, tty, foreground = process(child)
        if tty and foreground > 0 and tty not in ttys:
            sessions.append((child, foreground))
            ttys.add(tty)
    if len(sessions) == 1:
        return foreground_program(*sessions[0])
    # Multiple Kitty tabs may share the same compositor PID. Only use a
    # title hint if one of that process's terminal sessions corroborates it.
    hint = TITLE_PROGRAM.match(title or "")
    if hint:
        name = hint[1].lower().replace(" ", "-")
        expected = PROGRAMS[name]
        if any(foreground_program(*session) == expected for session in sessions):
            return expected
    return None
