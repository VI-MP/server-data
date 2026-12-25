#!/usr/bin/env python3
"""Read-only prerequisites inventory. Never start a server, bot or game."""
from __future__ import annotations
import argparse
import os
import ctypes.util
from collections import Counter
import json
import re
import shutil
from pathlib import Path
import qa_host_runner as runner

def check_binary(value):
    try:
        runner.executable(value)
        return True
    except (OSError, runner.Blocked, TypeError):
        return False

def check_directory(value):
    try:
        p=Path(value)
        return p.is_dir() and not p.is_symlink()
    except (OSError,TypeError):
        return False

def inspect(args, which=shutil.which):
    repo = None
    try:
        _, repo=runner.repo_meta(args.repo)
    except (OSError, runner.Blocked, TypeError):
        pass
    checks={
        "server_bin":check_binary(args.server_bin),
        "bot_bin":check_binary(args.bot_bin),
        "repo":repo is not None,
        "repo_has_git_receipt":bool(repo and repo.get("commit") not in (None,"unknown")),
        "repo_dirty":repo.get("dirty") if repo is not None else None,
        "cargo":bool(which("cargo")),
        "rustc":bool(which("rustc")),
        "cxx":bool(which("g++") or which("clang++")),
        "node":bool(which("node")),
        "lua":bool(which("lua5.4") or which("lua")),
        "lua54_library_hint":bool(ctypes.util.find_library("lua5.4")),
        "loadscreen_lua54":bool(which("lua5.4") or ctypes.util.find_library("lua5.4")),
        "operator_node_module_path_supplied":bool(os.environ.get("VIMP_QA_NODE_MODULE_DIR")),
        "operator_chromium_path_supplied":bool(os.environ.get("VIMP_QA_CHROME_BIN")),
        "candidate_root":check_directory(args.candidate_root),
        "scope_repo":check_directory(getattr(args,"scope_repo",None)),
        "scope_server_sha256":bool(re.fullmatch(r"[0-9a-fA-F]{64}",getattr(args,"scope_server_sha256",None) or "")),
    }
    req={
        "bot_socket":("server_bin","bot_bin"),
        "bot_scenario":("server_bin","bot_bin"),
        "real_fixture":("server_bin",),
        "sim_tests":("repo","cargo"),
        "cpp_mapper":("repo","repo_has_git_receipt","cxx"),
        "native_unit":("repo","repo_has_git_receipt"),
        "cpp_pause":("repo","repo_has_git_receipt","cxx"),
        "cpp_outfit":("repo","repo_has_git_receipt","cxx"),
        "candidate_tests":("candidate_root",),
        "resource_loadscreen":("node","loadscreen_lua54"),
        "scope_fixture":("server_bin","scope_repo","scope_server_sha256","cargo"),
    }
    rows=[]
    for cid,recipe in runner.CASES.items():
        mode=recipe["mode"]
        prerequisites=req.get(mode)
        if prerequisites is None:
            state="UNKNOWN_MODE"
            missing=["review exact recipe requirements"]
        else:
            if mode=="native_unit":
                prerequisites=(*prerequisites,"cxx" if cid=="QA.EXT.TRAINER.HUD.RESTORE" else "rustc")
            if mode=="candidate_tests" and cid!="EXT.DIST.L01":
                prerequisites=(*prerequisites,"node")
            if mode=="real_fixture" and cid=="EXT.DIST.M01":
                prerequisites=(*prerequisites,"bot_bin")
            missing=[n for n in prerequisites if not checks[n]]
            state="MISSING_PREREQUISITES" if missing else "PREREQUISITES_PRESENT"
        rows.append({"case":cid,"mode":mode,"state":state,"missing":missing})
    counts=Counter(row["state"] for row in rows)
    return {"schema":1,"scope":"preflight-only","checks":checks,
            "counts":dict(counts),"cases":rows,
            "note":"Presence is not a verified digest, compatibility, browser, native, game, or test verdict. No processes started except read-only Git metadata commands."}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for option in ("repo","server-bin","bot-bin","candidate-root","scope-repo","scope-server-sha256"):
        p.add_argument("--"+option)
    args=p.parse_args()
    out=inspect(args)
    print(json.dumps(out,ensure_ascii=False,indent=2))
    return 2 if any(x["state"]!="PREREQUISITES_PRESENT" for x in out["cases"]) else 0

if __name__=="__main__":
    raise SystemExit(main())
