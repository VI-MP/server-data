#!/usr/bin/env python3
"""Checks server data before it is published: server.cfg is there, and every resource it starts exists.

Usage: python3 tools/check.py <dir with server.cfg and resources/>. Python 3 standard library only.
"""
import pathlib
import re
import sys

MIN_RESOURCES = 4


def fail(msg: str) -> None:
    raise SystemExit(f"check: {msg}")


def main() -> None:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    cfg = root / "server.cfg"
    if not cfg.is_file():
        fail("server.cfg is missing")
    res = root / "resources"
    found = sorted(d.name for d in res.iterdir() if (d / "fxmanifest.lua").is_file()) if res.is_dir() else []
    if len(found) < MIN_RESOURCES:
        fail(f"resources/ has {len(found)} resources with an fxmanifest.lua (at least {MIN_RESOURCES})")
    started = re.findall(r"^\s*ensure\s+(\S+)", cfg.read_text(encoding="utf-8"), re.M)
    if not started:
        fail("server.cfg starts no resource")
    missing = [r for r in started if r not in found]
    if missing:
        fail(f"server.cfg starts resources that are not in resources/: {', '.join(missing)}")
    print(f"check: ok: server.cfg starts {len(started)} of {len(found)} resources ({', '.join(found)})")


if __name__ == "__main__":
    main()
