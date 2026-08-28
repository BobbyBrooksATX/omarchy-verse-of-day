#!/usr/bin/env python3
"""Owner-only dirs + no-follow atomic regular-file I/O for verse-of-day cache/prefs.

Used by Panel.qml so persist/read never mkdir -p + redirect (or test -f / wc / head)
through a planted symlink. Payload arrives as argv — never spliced into bash -c.
"""

from __future__ import annotations

import errno
import os
import stat
import sys

CACHE_DIRNAME = "omarchy-votd"
PREFS_DIRNAME = "omarchy-votd"
CACHE_NAME = "today.json"
PREFS_NAME = "prefs.json"
MAX_CACHE = 8192
MAX_PREFS = 512

OPEN_DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC | os.O_NOCTTY | os.O_NOFOLLOW
# O_NONBLOCK: a planted FIFO must not stall open() before fstat / size checks.
OPEN_READ_FLAGS = os.O_RDONLY | os.O_CLOEXEC | os.O_NOCTTY | os.O_NOFOLLOW | os.O_NONBLOCK
OPEN_WRITE_FLAGS = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_CLOEXEC | os.O_NOFOLLOW


def _die(msg: str, code: int = 1) -> None:
    print(msg, file=sys.stderr)
    raise SystemExit(code)


def _home() -> str:
    home = os.environ.get("HOME") or ""
    if not home or home == "/" or "\x00" in home:
        _die("refuse: invalid HOME")
    return home


def _kind_paths(kind: str) -> tuple[str, str, int]:
    home = _home()
    if kind == "cache":
        return os.path.join(home, ".cache", CACHE_DIRNAME), CACHE_NAME, MAX_CACHE
    if kind == "prefs":
        return os.path.join(home, ".local", "state", PREFS_DIRNAME), PREFS_NAME, MAX_PREFS
    _die("refuse: unknown kind")
    raise AssertionError


def _ensure_parents(plugin_dir: str) -> None:
    parent = os.path.dirname(plugin_dir)
    if os.path.isdir(parent):
        return
    os.makedirs(parent, mode=0o755, exist_ok=True)


def _open_verified_dir(path: str) -> int:
    """Return a dir fd for a real, user-owned, mode-0700 directory. Refuse symlinks."""
    try:
        os.mkdir(path, 0o700)
    except FileExistsError:
        pass
    except OSError as exc:
        _die(f"refuse: cannot create {path}: {exc}")

    try:
        dir_fd = os.open(path, OPEN_DIR_FLAGS)
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            _die(f"refuse: {path} is a symlink")
        if exc.errno == errno.ENOTDIR:
            _die(f"refuse: {path} is not a directory")
        _die(f"refuse: cannot open {path}: {exc}")

    try:
        st = os.fstat(dir_fd)
        if not stat.S_ISDIR(st.st_mode):
            os.close(dir_fd)
            _die(f"refuse: {path} is not a directory")
        if st.st_uid != os.getuid():
            os.close(dir_fd)
            _die(f"refuse: {path} wrong owner")
        os.fchmod(dir_fd, 0o700)
    except Exception:
        os.close(dir_fd)
        raise
    return dir_fd


def _lstat_child(dir_fd: int, name: str):
    return os.lstat(name, dir_fd=dir_fd)


def _refuse_if_bad_dest(dir_fd: int, name: str, path_label: str) -> None:
    try:
        st = _lstat_child(dir_fd, name)
    except FileNotFoundError:
        return
    if stat.S_ISLNK(st.st_mode):
        _die(f"refuse: {path_label} is a symlink")
    if not stat.S_ISREG(st.st_mode):
        _die(f"refuse: {path_label} is not a regular file")


def _atomic_write(dir_fd: int, name: str, data: bytes, path_label: str) -> None:
    _refuse_if_bad_dest(dir_fd, name, path_label)

    tmp_name = f".tmp-{os.urandom(8).hex()}"
    fd = None
    try:
        fd = os.open(tmp_name, OPEN_WRITE_FLAGS, 0o600, dir_fd=dir_fd)
        os.fchmod(fd, 0o600)
        written = 0
        view = memoryview(data)
        while written < len(data):
            written += os.write(fd, view[written:])
        os.fsync(fd)
        os.close(fd)
        fd = None
        _refuse_if_bad_dest(dir_fd, name, path_label)
        os.rename(tmp_name, name, src_dir_fd=dir_fd, dst_dir_fd=dir_fd)
        tmp_name = None
    finally:
        if fd is not None:
            os.close(fd)
        if tmp_name is not None:
            try:
                os.unlink(tmp_name, dir_fd=dir_fd)
            except FileNotFoundError:
                pass


def _read_nofollow(dir_fd: int, name: str, max_bytes: int, path_label: str) -> bytes:
    try:
        fd = os.open(name, OPEN_READ_FLAGS, dir_fd=dir_fd)
    except FileNotFoundError:
        return b""
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            _die(f"refuse: {path_label} is a symlink")
        # Writer-less FIFO write-open is ENXIO; a nonblocking read-open of a
        # ready FIFO / device can raise EAGAIN. Either way, fail closed.
        if exc.errno in (errno.ENXIO, errno.EAGAIN, errno.EWOULDBLOCK):
            _die(f"refuse: {path_label} would block")
        _die(f"refuse: cannot read {path_label}: {exc}")

    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            _die(f"refuse: {path_label} is not a regular file")
        if st.st_size > max_bytes:
            _die(f"refuse: {path_label} too large", 2)
        try:
            data = os.read(fd, max_bytes + 1)
        except OSError as exc:
            if exc.errno in (errno.EAGAIN, errno.EWOULDBLOCK):
                _die(f"refuse: {path_label} would block")
            _die(f"refuse: cannot read {path_label}: {exc}")
        if len(data) > max_bytes:
            _die(f"refuse: {path_label} too large", 2)
        return data
    finally:
        os.close(fd)


def cmd_write(kind: str, payload: str) -> None:
    plugin_dir, name, max_bytes = _kind_paths(kind)
    raw = payload.encode("utf-8")
    if len(raw) > max_bytes:
        _die(f"refuse: {kind} payload too large", 2)
    if not raw.endswith(b"\n"):
        raw += b"\n"
        if len(raw) > max_bytes:
            _die(f"refuse: {kind} payload too large", 2)
    _ensure_parents(plugin_dir)
    dir_fd = _open_verified_dir(plugin_dir)
    try:
        _atomic_write(dir_fd, name, raw, os.path.join(plugin_dir, name))
    finally:
        os.close(dir_fd)


def cmd_read(kind: str) -> None:
    plugin_dir, name, max_bytes = _kind_paths(kind)
    try:
        st = os.lstat(plugin_dir)
    except FileNotFoundError:
        return
    if stat.S_ISLNK(st.st_mode):
        _die(f"refuse: {plugin_dir} is a symlink")
    if not stat.S_ISDIR(st.st_mode):
        _die(f"refuse: {plugin_dir} is not a directory")
    if st.st_uid != os.getuid():
        _die(f"refuse: {plugin_dir} wrong owner")

    dir_fd = os.open(plugin_dir, OPEN_DIR_FLAGS)
    try:
        data = _read_nofollow(dir_fd, name, max_bytes, os.path.join(plugin_dir, name))
    finally:
        os.close(dir_fd)
    if data:
        sys.stdout.buffer.write(data)


def main(argv: list[str]) -> None:
    if len(argv) < 3 or argv[1] not in ("read", "write") or argv[2] not in ("cache", "prefs"):
        _die("usage: votd-io.py read|write cache|prefs [payload]")
    op, kind = argv[1], argv[2]
    if op == "write":
        if len(argv) < 4:
            _die("usage: votd-io.py write cache|prefs <payload>")
        cmd_write(kind, argv[3])
        return
    cmd_read(kind)


if __name__ == "__main__":
    main(sys.argv)
