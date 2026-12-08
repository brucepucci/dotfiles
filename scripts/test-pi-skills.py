#!/usr/bin/env python3
"""Exercise the one-time migration through real chezmoi apply, offline."""
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="pi-skills-") as work:
    root = Path(work)
    home, source = root / "home", root / "source"
    source.mkdir()
    for name in (".chezmoiignore", "run_once_before_90-migrate-skill-links.sh.tmpl"):
        shutil.copyfile(repo / name, source / name)
    shutil.copytree(repo / "dot_agents", source / "dot_agents")
    skills = home / ".agents/skills"
    skills.mkdir(parents=True)
    # The old installer used the checkout's physical spelling, not its alias.
    checkout = home / "gh/Skills"
    checkout.mkdir(parents=True)
    lowercase_checkout = checkout.with_name("skills")
    if not lowercase_checkout.is_dir():
        checkout = checkout.rename(lowercase_checkout)  # case-sensitive volume
    old_spec = checkout / "to-spec"
    old_spec.mkdir()
    # Even an identical file behind a symlink must be installed in the new dir.
    shutil.copyfile(source / "dot_agents/skills/to-spec/SKILL.md", old_spec / "SKILL.md")
    legacy = {
        "to-spec": old_spec.resolve(),
        "grilling": Path("../../gh/skills/deleted-grilling"),
        "grill-me": checkout.resolve() / "deleted-wrapper",
    }
    foreign = {
        "foreign-link": home / "gh/skills-unrelated/skill",
    }
    for name, target in (legacy | foreign).items():
        (skills / name).symlink_to(target)
    kept = [skills / "user-skill/SKILL.md", skills / "notes.txt", skills.parent / ".skill-lock.json"]
    for file in kept:
        file.parent.mkdir(exist_ok=True)
        file.write_text(file.name)

    def chezmoi(*args, check=True):
        result = subprocess.run([
            "chezmoi", "--config", str(root / "config/chezmoi.toml"),
            "--persistent-state", str(root / "state/chezmoi.db"), "--no-tty",
            "--source", str(source), "--destination", str(home), *args,
        ], text=True, capture_output=True)
        if check:
            assert result.returncode == 0, result.stderr
        return result

    def check_links(links):
        for name, target in links.items():
            assert (skills / name).readlink() == target, name

    chezmoi("--dry-run", "apply")
    check_links(legacy | foreign)

    # A file, real skill or foreign (even dangling) symlink at a managed name
    # must stop the entire migration, including unrelated legacy link removal.
    conflict = skills / "wait-what"
    for kind in ("file", "directory", "symlink"):
        if kind == "file":
            conflict.write_text("unrelated")
        elif kind == "directory":
            conflict.mkdir()
            (conflict / "SKILL.md").write_text("unrelated")
        else:
            conflict.symlink_to(foreign["foreign-link"])
        result = chezmoi("apply", check=False)
        assert result.returncode and f"{conflict}: unrelated entry conflicts" in result.stderr, result.stderr
        check_links(legacy | foreign)
        if kind == "directory":
            assert (conflict / "SKILL.md").read_text() == "unrelated"
            shutil.rmtree(conflict)
        else:
            if kind == "symlink":
                assert conflict.readlink() == foreign["foreign-link"]
            else:
                assert conflict.read_text() == "unrelated"
            conflict.unlink()

    # A symlinked discovery parent must never direct cleanup outside the HOME.
    saved = root / "saved-skills"
    skills.rename(saved)
    skills.symlink_to(saved)
    result = chezmoi("apply", check=False)
    assert result.returncode and f"{skills}: expected a real directory" in result.stderr, result.stderr
    check_links(legacy | foreign)
    skills.unlink()
    saved.rename(skills)

    checked_out = (old_spec / "SKILL.md").read_bytes()
    chezmoi("apply")
    assert not (skills / "grill-me").is_symlink()
    assert not (skills / "grill-me").exists()
    for skill in (source / "dot_agents/skills").iterdir():
        installed = skills / skill.name
        assert installed.is_dir() and not installed.is_symlink(), installed
        for file in skill.rglob("*"):
            if file.is_file():
                assert (installed / file.relative_to(skill)).read_bytes() == file.read_bytes()
    check_links(foreign)
    assert (old_spec / "SKILL.md").read_bytes() == checked_out
    assert set(checkout.rglob("*")) == {old_spec, old_spec / "SKILL.md"}
    for file in kept:
        assert file.read_text() == file.name, file

    # Reuse the destination and state across identical checkouts. If the once
    # hook runs again, it rejects the real directories already installed.
    second_source = root / "second-source"
    shutil.copytree(source, second_source)
    source = second_source
    chezmoi("apply")
    chezmoi("add", str(skills.parent))
    assert {p.relative_to(source / "dot_agents") for p in (source / "dot_agents").rglob("*")} == {
        p.relative_to(repo / "dot_agents") for p in (repo / "dot_agents").rglob("*")
    }, "import captured unrelated skill files or locks"

    home = root / "home-after-checkout-move"
    skills = home / ".agents/skills"
    skills.mkdir(parents=True)
    checkout = home / "GH/Skills"
    (checkout / "grilling").mkdir(parents=True)
    legacy_target = (checkout / "grilling").resolve()
    same_checkout = (home / "gh/skills").is_dir()
    moved = checkout.rename(checkout.with_name("moved-skills"))
    link = skills / "grilling"
    link.symlink_to(legacy_target)
    assert not link.exists() and link.is_symlink(), link
    result = chezmoi("apply", check=False)
    if same_checkout:
        assert result.returncode == 0, result.stderr
        assert link.is_dir() and not link.is_symlink(), link
    else:
        assert result.returncode and f"{link}: unrelated entry conflicts" in result.stderr, result.stderr
        assert link.readlink() == legacy_target
    assert (moved / "grilling").is_dir(), "migration touched the moved checkout"
print("  ok  one-time skill migration, conflict preflight, and import boundary")
