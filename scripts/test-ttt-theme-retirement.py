#!/usr/bin/env python3
"""Apply the one-time ttt theme migration in disposable homes."""
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
hook = "run_once_before_91-retire-ttt-theme.sh.tmpl"
with tempfile.TemporaryDirectory(prefix="ttt-theme-") as tmp:
    root = Path(tmp)
    source = root / "source"
    source.mkdir()
    for name in (".chezmoiignore", hook):
        shutil.copyfile(repo / name, source / name)

    def command(home, *args):
        return ["chezmoi", "--config", str(root / "chezmoi.toml"), "--source", str(source),
                "--destination", str(home), "--persistent-state", str(home.with_suffix(".db")), *args]

    def run(home, *args, error=None):
        result = subprocess.run(command(home, *args), capture_output=True, text=True)
        if error is None:
            assert result.returncode == 0, (args, result.stdout, result.stderr)
        else:
            assert result.returncode != 0 and error in result.stderr, (args, result.stderr)

    fresh = root / "fresh"
    fresh.mkdir()
    run(fresh, "apply")
    assert not (fresh / ".config/ttt").exists()

    extra = b'"editor":{"theme":"dotfiles","tabSize":2},"extra":[9007199254740993,1.234567890123456789]'
    old = b'"theme":"dotfiles"'
    custom = b'{ "theme" : "personal", ' + extra + b' }\r\n'
    cases = [
        (b'{' + old + b',' + extra + b'}\r\n', b'{' + extra + b'}\r\n'),
        (b'{"a":1,' + old + b',' + extra + b'}', b'{"a":1,' + extra + b'}'),
        (b'{' + extra + b',' + old + b'}', b'{' + extra + b'}'),
        (b'{' + old + b'}', b'{}'),
        (custom, custom),
    ]
    for i, (before, after) in enumerate(cases):
        home = root / f"upgrade-{i}"
        ttt = home / ".config/ttt"
        themes = ttt / "themes"
        themes.mkdir(parents=True)
        settings, retired = ttt / "settings.json", themes / "dotfiles.json"
        settings.write_bytes(before)
        settings.chmod(0o640)
        retired.write_text("old theme\n")
        (themes / "personal.json").write_text("personal theme\n")
        run(home, "apply", "--dry-run")
        assert settings.read_bytes() == before and retired.exists()
        run(home, "apply")
        assert settings.read_bytes() == after and not retired.exists()
        assert stat.S_IMODE(settings.stat().st_mode) == 0o640
        assert (themes / "personal.json").read_text() == "personal theme\n"
        retired.write_text("user reused the name\n")
        run(home, "apply")
        assert retired.read_text() == "user reused the name\n", "migration should run only once"

    home = root / "unsafe"
    ttt = home / ".config/ttt"
    themes = ttt / "themes"
    themes.mkdir(parents=True)
    settings, retired = ttt / "settings.json", themes / "dotfiles.json"
    settings.write_bytes(b"{malformed")
    retired.write_text("old theme\n")
    run(home, "apply", error="ttt:")
    assert settings.read_bytes() == b"{malformed" and retired.exists()
    settings.write_bytes(b"{" + old + b"}")
    for path in (home / ".config", ttt, themes, settings, retired):
        moved = root / "linked"
        path.rename(moved)
        path.symlink_to(moved)
        run(home, "apply", error=f"{path} is a symlink")
        assert path.readlink() == moved
        path.unlink()
        moved.rename(path)
        assert settings.read_bytes() == b"{" + old + b"}" and retired.read_text() == "old theme\n"
    run(home, "add", str(ttt))
    for path in (settings, retired):
        result = subprocess.run(command(home, "add", str(path)), capture_output=True, text=True)
        assert result.returncode == 0 or "ignoring" in result.stderr, result.stderr
    assert not (source / "private_dot_config").exists(), "ttt preferences were imported"

print("PASS: ttt retirement, byte preservation, one-time behavior, symlinks, and import boundary")
