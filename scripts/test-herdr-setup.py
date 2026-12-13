#!/usr/bin/env python3
"""Check Herdr desktop settings, legacy retirement, and import boundaries."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[1]
brewfile = (repo / "Brewfile").read_text()
assert re.search(r'^cask "herdr-app"$', brewfile, re.M), "desktop app cask missing"
assert not re.search(r'^brew "herdr(?:-core)?"', brewfile, re.M), "legacy/nonexistent formula"
assert not (repo / "private_dot_config/herdr").exists(), "legacy config still managed"
app_source = repo / "private_dot_config/herdr-app"
retired_themes = [f".config/herdr-app/themes/dotfiles-{side}.json" for side in ("light", "dark")]
word_keys = {
    "alt-left": "send:\x1bb",
    "alt-right": "send:\x1bf",
    "alt-backspace": "send:\x17",
    "alt-shift-backspace": "send:\x1bd",
}


def check_settings(home):
    actual = json.loads((home / ".config/herdr-app/settings.json").read_text())
    assert actual == {"telemetry": False, "theme": {"light": "paper", "dark": "ink"}}, actual
    assert all(not (home / path).exists() for path in retired_themes)


# When called by smoke-test, check the actual full-repo apply as well as fixtures.
if len(sys.argv) > 1:
    check_settings(Path(sys.argv[1]))

with tempfile.TemporaryDirectory(prefix="herdr-setup-") as tmp:
    root = Path(tmp)
    source, home = root / "source", root / "home"
    source.mkdir()
    home.mkdir()
    config, state = root / "config/chezmoi.toml", root / "state/chezmoi.db"
    config.parent.mkdir()
    state.parent.mkdir()
    config.write_text("")
    for name in (".chezmoiignore", ".chezmoiremove"):
        shutil.copyfile(repo / name, source / name)
    shutil.copytree(app_source, source / "private_dot_config/herdr-app")
    (source / "scripts").mkdir()
    shutil.copy2(repo / "scripts/herdr-word-keys.py", source / "scripts")
    shutil.copy2(repo / "run_after_95-herdr-word-keys.sh.tmpl", source)
    pi_source = source / "dot_pi/agent"
    pi_source.mkdir(parents=True)
    shutil.copy2(repo / "dot_pi/agent/keybindings.json", pi_source)
    command = [
        "chezmoi", "--config", str(config), "--source", str(source),
        "--destination", str(home), "--persistent-state", str(state), "--no-tty", "--force",
    ]

    def run(*args, ignored_parent=False):
        result = subprocess.run(command + list(args), capture_output=True, text=True)
        # Explicit imports below an ignored directory can be refused rather
        # than silently skipped. Both outcomes must leave the source untouched.
        refused = (
            ignored_parent
            and "ignoring" in result.stderr
            and "parent directory not in source state" in result.stderr
        )
        assert result.returncode == 0 or refused, (args, result.stdout, result.stderr)
        return result.stdout

    # Fresh installs select built-in themes, without forcing light or dark.
    run("apply")
    check_settings(home)
    assert not (home / ".config/herdr").exists()
    assert not (home / ".config/herdr-core").exists()
    assert not (home / ".config/herdr-app/keys.json").exists(), "must let Herdr seed its defaults"
    pi_keys = home / ".pi/agent/keybindings.json"
    assert json.loads(pi_keys.read_text())["tui.editor.deleteWordBackward"] == ["ctrl+w", "alt+backspace"]
    assert not (home / ".pi/agent/extensions/herdr-agent-state.ts").exists()

    # Upgrade removes only obsolete config/integration, not sessions or user files.
    retired = [".config/herdr/config.toml", ".pi/agent/extensions/herdr-agent-state.ts", *retired_themes]
    preserved = {
        ".config/herdr/session.json": "legacy live session\n",
        ".config/herdr/herdr.log": "legacy log\n",
        ".pi/agent/extensions/user-extension.ts": "user extension\n",
        ".config/herdr-app/shared.json": '{"layout":"personal"}\n',
        ".config/herdr-app/view.json": '{"focused":"local-pane"}\n',
        ".config/herdr-app/window.json": '{"width":1234}\n',
        ".config/herdr-app/installed.json": '{"installed":"app-owned"}\n',
        ".config/herdr-app/layouts/.state/main.json": '{"width":345}\n',
        ".config/herdr-app/mods/personal/main.js": "// personal mod\n",
        ".config/herdr-app/themes/personal.json": '{"custom":"user theme"}\n',
        ".config/herdr-core/config.toml": "notes = false\n",
        ".config/herdr-core/machines.json": '{"private":"machine identity"}\n',
        ".local/state/herdr-core/default/session.json": "live core session\n",
        ".local/share/herdr-core/releases/core": "installed core bundle\n",
        ".local/bin/hc": "core CLI\n",
        ".local/bin/herdr-core": "core executable\n",
        ".local/bin/herdr-app": "desktop CLI\n",
    }
    for name, content in {**preserved, **dict.fromkeys(retired, "obsolete\n")}.items():
        path = home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
    keys_path = home / ".config/herdr-app/keys.json"
    original_keys = {
        "global": {"cmd-x": "app.quit"},
        "terminal": {"cmd-c": "terminal.copy", "alt-left": "send:wrong", "f8": "terminal"},
        "mod:personal": {"ctrl-s": "personal.save"},
    }
    keys_path.write_text(json.dumps(original_keys) + "\n")
    keys_path.chmod(0o640)
    before = keys_path.read_bytes()
    run("apply", "--dry-run")
    assert keys_path.read_bytes() == before, "dry-run changed Herdr keys"
    (home / ".config/herdr-app/settings.json").write_text(
        '{"telemetry":true,"appearance":"dark","theme":{"dark":"dotfiles-dark"}}\n'
    )
    run("apply")
    for name in retired:
        assert not (home / name).exists(), f"legacy file survived: {name}"
    for name, content in preserved.items():
        assert (home / name).read_text() == content, f"unrelated state changed: {name}"
    check_settings(home)
    expected_keys = {**original_keys, "terminal": {**original_keys["terminal"], **word_keys}}
    assert json.loads(keys_path.read_text()) == expected_keys, "word keys clobbered unrelated bindings"
    assert keys_path.stat().st_mode & 0o777 == 0o640, "key file permissions changed"
    patched = keys_path.read_bytes()
    run("apply")
    assert keys_path.read_bytes() == patched, "second apply rewrote unchanged keys"
    assert run("diff", "--exclude=scripts") == "", "upgrade: second apply is not clean"
    subprocess.run(["node", str(repo / "scripts/test-word-keys.mjs"), str(home)], check=True)

    # Invalid app config fails loudly without overwriting it.
    for invalid in ("{broken", "null", '{"terminal":[]}'):
        keys_path.write_text(invalid)
        result = subprocess.run(command + ["apply"], capture_output=True, text=True)
        assert result.returncode != 0 and "herdr-word-keys:" in result.stderr, result
        assert keys_path.read_text() == invalid, "invalid config was overwritten"
    keys_path.write_bytes(patched)

    # Recursive and explicit imports allow settings, not keys or themes.
    imports = root / "imports"
    imports.mkdir()
    shutil.copyfile(repo / ".chezmoiignore", imports / ".chezmoiignore")
    command[command.index(str(source))] = str(imports)
    for name in retired_themes:
        (home / name).write_text("obsolete\n")
    for name in (
        ".config/herdr-app", ".config/herdr-core", ".config/herdr",
        ".local/state/herdr-core", ".local/share/herdr-core",
    ):
        run("add", str(home / name))
    for name in [*preserved, *retired_themes]:
        if "herdr" in name or name == ".local/bin/hc":
            run("add", str(home / name), ignored_parent=True)
    run("add", str(keys_path), ignored_parent=True)
    imported = [path for path in imports.rglob("*") if path.is_file()]
    assert sorted(path.name for path in imported) == [".chezmoiignore", "settings.json"], imported
    imported_settings = next(path for path in imported if path.name == "settings.json")
    assert json.loads(imported_settings.read_text())["telemetry"] is False

print("PASS: Herdr telemetry, word keys, preservation, dry-run, idempotence, cleanup, import boundaries")
