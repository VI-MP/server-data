"""Run the audited mapper unit test from exact operator-owned Git blobs.

The mapper suite uses a fake game. Parser/placement assertions are meaningful
headless evidence, never proof of actual engine streaming or rendered geometry.
"""
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

# Same Git blobs in VI:MP v0.3.9 (20f8e410) and the manifest reference commit.
# Refuse unknown implementation/test revisions instead of executing them.
BLOBS = {
    "mapper.h": ("56b70c64bab73231f2a5c1ad4e9d87d7dc54b383",23851,"5ac2be4c201751795d81c610f33bde1d32eba9f46ffd769e2bf02f6b88cba449"),
    "mapper_test.cpp": ("6bc4f7889c2b4bdf1d22c170a545838feeb0b798",9372,"a798c63330724aa7aaff6bc94b5d22e72e3faa7c6004df401dba60b6dfd6b095"),
}


def parse_mapper(log,rc):
    lines=log.strip().splitlines()
    if rc==0 and lines==["mapper_test: ok"]:
        return "PASS"
    if rc==1 and len(lines)>1 and all(x.startswith("FAIL: ") for x in lines[:-1]) and lines[-1]==f"{len(lines)-1} failed":
        return "FAIL"
    return "INCONCLUSIVE"


def pinned_sources(repo,R):
    sources={}
    for name,(oid,size,digest) in BLOBS.items():
        R.check_cancel()
        # Git path and blob ID fixed by reviewed source; no caller input.
        current=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"rev-parse","HEAD:client/"+name],timeout=5,stderr=subprocess.DEVNULL).decode("ascii").strip()
        if current!=oid:
            raise R.Blocked("mapper source revision not reviewed")
        actual=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"cat-file","blob",oid],timeout=5,stderr=subprocess.DEVNULL)
        if len(actual)!=size or hashlib.sha256(actual).hexdigest()!=digest:
            raise R.Blocked("mapper source digest mismatch")
        sources[name]=actual
    R.check_cancel()
    return sources


def mapper_case(out,repo,R):
    p,meta=R.repo_meta(repo)
    # Explicit C++ toolchain on operator PATH: no downloading, shell, or
    # flags from the NUI, source directory, or manifest.
    compiler=shutil.which("g++") or shutil.which("clang++")
    if compiler is None:
        raise R.Blocked("g++ or clang++ installed toolchain required")
    sources=pinned_sources(p,R)
    report={"evidence":"mapper-cpp-exact","source":meta,"blobs":{n:hashlib.sha256(b).hexdigest() for n,b in sources.items()},"status":"INCONCLUSIVE",
            "reason":"real C++ mapper unit assertions with a fake game; not native or visual evidence"}
    with tempfile.TemporaryDirectory(prefix="mapper-owned-",dir=out) as work:
        owned=Path(work)
        for name,b in sources.items():
            (owned/name).write_bytes(b)
        program=owned/"mapper-test.exe"
        rc,_,duration=R.controlled_run([compiler,"-std=c++17","-O2","-Wall","-Wextra","mapper_test.cpp","-o",program.name],owned,out/"mapper-build.log",90)
        report.update(build_exit=rc,build_seconds=round(duration,3))
        if rc!=0 or not program.is_file():
            report["reason"]="compiler did not produce a test binary"
            return report
        rc,log,duration=R.controlled_run([str(program)],owned,out/"mapper-test.log",30)
        report.update(status=parse_mapper(log,rc),exit_code=rc,elapsed_s=round(duration,3))
    return report
