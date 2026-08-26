#!/usr/bin/env python3
"""Security checks for votd-io.py: owner-only dirs, no-follow atomic I/O."""

from __future__ import annotations

import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "votd-io.py"


def run(home: Path, args: list[str], payload: str | None = None) -> subprocess.CompletedProcess:
    cmd = [sys.executable, str(HELPER), *args]
    if payload is not None:
        cmd.append(payload)
    return subprocess.run(
        cmd,
        env={**os.environ, "HOME": str(home)},
        capture_output=True,
        text=True,
        check=False,
    )


def cache_dir(home: Path) -> Path:
    return home / ".cache" / "omarchy-votd"


def prefs_dir(home: Path) -> Path:
    return home / ".local" / "state" / "omarchy-votd"


def assert_true(cond: bool, msg: str) -> None:
    if not cond:
        raise AssertionError(msg)


def test_write_read_roundtrip(home: Path) -> None:
    payload = '{"version":"ESV"}'
    wr = run(home, ["write", "prefs"], payload)
    assert_true(wr.returncode == 0, f"write prefs failed: {wr.stderr}")
    d = prefs_dir(home)
    f = d / "prefs.json"
    st_d = d.stat()
    st_f = f.stat()
    assert_true(stat.S_ISDIR(st_d.st_mode) and not d.is_symlink(), "prefs dir must be real")
    assert_true(st_d.st_uid == os.getuid(), "prefs dir owner")
    assert_true(stat.S_IMODE(st_d.st_mode) == 0o700, f"prefs dir mode {oct(st_d.st_mode)}")
    assert_true(stat.S_ISREG(st_f.st_mode) and not f.is_symlink(), "prefs must be regular")
    assert_true(stat.S_IMODE(st_f.st_mode) == 0o600, f"prefs file mode {oct(st_f.st_mode)}")
    rd = run(home, ["read", "prefs"])
    assert_true(rd.returncode == 0, f"read prefs failed: {rd.stderr}")
    assert_true(rd.stdout == payload + "\n", f"roundtrip mismatch: {rd.stdout!r}")


def test_payload_not_shell_evaluated(home: Path) -> None:
    payload = """{"text":"'; rm -rf /; echo pwned","reference":"John 3:16","version":"NIV"}"""
    wr = run(home, ["write", "cache"], payload)
    assert_true(wr.returncode == 0, f"write cache failed: {wr.stderr}")
    rd = run(home, ["read", "cache"])
    assert_true(rd.returncode == 0 and rd.stdout == payload + "\n", f"payload mangled: {rd.stdout!r}")


def test_refuse_dir_symlink(home: Path) -> None:
    elsewhere = home / "elsewhere"
    elsewhere.mkdir()
    planted = elsewhere / "today.json"
    planted.write_text("KEEP\n")
    cache_dir(home).parent.mkdir(parents=True)
    cache_dir(home).symlink_to(elsewhere)
    wr = run(home, ["write", "cache"], '{"text":"overwrite"}')
    assert_true(wr.returncode != 0, "write must refuse symlink dir")
    assert_true(planted.read_text() == "KEEP\n", "must not write through dir symlink")
    rd = run(home, ["read", "cache"])
    assert_true(rd.returncode != 0, "read must refuse symlink dir")
    assert_true("KEEP" not in rd.stdout, "read must not follow dir symlink")


def test_refuse_file_symlink_write(home: Path) -> None:
    target = home / "secret.txt"
    target.write_text("SECRET\n")
    d = cache_dir(home)
    d.mkdir(parents=True)
    dest = d / "today.json"
    dest.symlink_to(target)
    wr = run(home, ["write", "cache"], '{"text":"pwn"}')
    assert_true(wr.returncode != 0, "write must refuse dest symlink")
    assert_true(target.read_text() == "SECRET\n", "must not overwrite symlink target")
    assert_true(dest.is_symlink(), "must leave dest symlink in place")


def test_refuse_file_symlink_read(home: Path) -> None:
    target = home / "secret.txt"
    target.write_text('{"text":"SECRET","reference":"x","version":"ESV","date":"2026-01-01"}\n')
    d = cache_dir(home)
    d.mkdir(parents=True)
    os.chmod(d, 0o700)
    (d / "today.json").symlink_to(target)
    rd = run(home, ["read", "cache"])
    assert_true(rd.returncode != 0, "read must refuse file symlink")
    assert_true("SECRET" not in rd.stdout, "read must not follow file symlink")


def test_refuse_non_regular_dest(home: Path) -> None:
    d = prefs_dir(home)
    d.mkdir(parents=True)
    os.chmod(d, 0o700)
    (d / "prefs.json").mkdir()
    wr = run(home, ["write", "prefs"], '{"version":"KJV"}')
    assert_true(wr.returncode != 0, "write must refuse directory dest")
    assert_true((d / "prefs.json").is_dir(), "must not replace directory dest")


def test_too_large_read(home: Path) -> None:
    d = prefs_dir(home)
    d.mkdir(parents=True)
    os.chmod(d, 0o700)
    (d / "prefs.json").write_text("x" * 600)
    os.chmod(d / "prefs.json", 0o600)
    rd = run(home, ["read", "prefs"])
    assert_true(rd.returncode == 2, f"too-large should exit 2, got {rd.returncode}")
    assert_true(rd.stdout == "", "too-large must not emit body")


def test_missing_is_empty(home: Path) -> None:
    rd = run(home, ["read", "cache"])
    assert_true(rd.returncode == 0 and rd.stdout == "", f"missing cache: {rd.returncode} {rd.stdout!r}")


def main() -> None:
    tests = [
        test_write_read_roundtrip,
        test_payload_not_shell_evaluated,
        test_refuse_dir_symlink,
        test_refuse_file_symlink_write,
        test_refuse_file_symlink_read,
        test_refuse_non_regular_dest,
        test_too_large_read,
        test_missing_is_empty,
    ]
    failed = 0
    for fn in tests:
        with tempfile.TemporaryDirectory(prefix="votd-io-") as tmp:
            try:
                fn(Path(tmp))
                print(f"ok  {fn.__name__}")
            except Exception as exc:
                failed += 1
                print(f"FAIL {fn.__name__}: {exc}")
    if failed:
        raise SystemExit(f"{failed} test(s) failed")
    print("all passed")


if __name__ == "__main__":
    main()
