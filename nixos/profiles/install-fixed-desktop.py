"""Install generation-owned desktop files alongside local desktop settings."""

import hashlib
import json
from pathlib import Path
import shutil
import stat
import sys
import tempfile


def install(source, target, mode):
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as output:
        temporary = Path(output.name)
    try:
        shutil.copyfile(source, temporary)
        temporary.chmod(mode)
        temporary.replace(target)
    finally:
        temporary.unlink(missing_ok=True)


def digest(path):
    if path.is_symlink() or not path.is_file():
        return None
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def main(source, home, config, state):
    state = state / "orgm-desktop/fixed"
    state.mkdir(parents=True, exist_ok=True, mode=0o700)
    manifest = state / "files.json"
    previous = json.loads(manifest.read_text()) if manifest.is_file() else {}
    current = {}

    def destination(relative):
        path = Path(relative)
        root, tail = (config, path.parts[1:]) if path.parts[0] == ".config" else (home, path.parts)
        target = root.joinpath(*tail)
        if not target.parent.resolve().is_relative_to(root.resolve()):
            raise ValueError(f"El directorio de {target} apunta fuera del perfil")
        return target

    for item in sorted(source.rglob("*")):
        relative = item.relative_to(source)
        if not item.is_file() or "__pycache__" in relative.parts:
            continue
        key = relative.as_posix()
        target = destination(key)
        content = digest(item.resolve())
        current[key] = content
        mode = 0o755 if item.stat().st_mode & stat.S_IXUSR else 0o644
        old_content = digest(target)
        if old_content == content and stat.S_IMODE(target.stat().st_mode) == mode:
            continue
        if target.is_file() and old_content != content and (target.is_symlink() or old_content != previous.get(key)):
            original = digest(target.resolve())
            backup = state / "backups" / original / relative
            if not backup.exists():
                install(target, backup, 0o600)
        install(item, target, mode)

    for key in previous.keys() - current.keys():
        target = destination(key)
        if digest(target) == previous[key]:
            target.unlink()

    with tempfile.NamedTemporaryFile("w", dir=state, delete=False) as output:
        json.dump(current, output, indent=2)
        output.write("\n")
    Path(output.name).replace(manifest)


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
