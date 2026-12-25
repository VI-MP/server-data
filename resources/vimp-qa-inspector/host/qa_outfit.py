"""Run exact native-free first-party wardrobe test, never a game or desktop."""
import hashlib
from pathlib import Path
import re,shutil,subprocess,tempfile

BLOBS={
    "outfit.h":("d04aacb7fb7fafc4fc6c4d3932b4c681369479b0",24581,"381f97d8de843203d1905615f295e007922d5df21965183e35561c04798e4959"),
    "outfit_reader.h":("928e6d1828b8c791cf105e908dfaedf406187b75",1194,"1640413faf79b823cf95f9d2e4d1773779c448d83f42d60efb1603bfcf131275"),
    "outfit_test.cpp":("6c3e5e9b2d9d8ed3357a642180f5cb7b1438936c",21804,"80d6a462aaa7d338148017c72d7ff48ab371ef423d714ea7e30d529d6a727128"),
}
def parse_outfit(log,rc):
    lines=log.rstrip().splitlines()
    if len(lines)!=127:return "INCONCLUSIVE"
    if rc==0 and lines[-1]=="outfit_test: all passed" and all(x.startswith("  ok   ") for x in lines[:-1]):return "PASS"
    if rc==1 and lines[-1]=="outfit_test: FAILED" and any(x.startswith("  FAIL ") for x in lines[:-1]) and all(x.startswith(("  FAIL ","  ok   ")) for x in lines[:-1]):return "FAIL"
    return "INCONCLUSIVE"

def pinned_sources(repo,R):
    result={}
    for name,(oid,size,digest) in BLOBS.items():
        R.check_cancel()
        current=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"rev-parse","HEAD:client/"+name],timeout=5,stderr=subprocess.DEVNULL).decode("ascii").strip()
        if current!=oid:raise R.Blocked("wardrobe revision not reviewed")
        raw=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"cat-file","blob",oid],timeout=5,stderr=subprocess.DEVNULL)
        if len(raw)!=size or hashlib.sha256(raw).hexdigest()!=digest:raise R.Blocked("wardrobe source digest mismatch")
        result[name]=raw
    return result

def outfit_case(out,repo,R):
    src,meta=R.repo_meta(repo)
    cxx=shutil.which("g++") or shutil.which("clang++")
    if cxx is None:raise R.Blocked("installed C++17 toolchain required")
    files=pinned_sources(src,R)
    report={"evidence":"outfit-cpp-exact","source":meta,"blobs":{n:hashlib.sha256(v).hexdigest() for n,v in files.items()},"status":"INCONCLUSIVE","reason":"exact first-party outfit fixture; no real outfit apply or server trainer policy"}
    with tempfile.TemporaryDirectory(prefix="outfit-owned-",dir=out) as work:
        p=Path(work)
        for n,v in files.items():(p/n).write_bytes(v)
        executable=p/"outfit-test.exe"
        rc,_,elapsed=R.controlled_run([cxx,"-std=c++17","-O2","-Wall","-Wextra","outfit_test.cpp","-o",executable.name],p,out/"outfit-build.log",90)
        report.update(build_exit=rc,build_seconds=round(elapsed,3))
        if rc!=0 or not executable.is_file():return report
        rc,log,elapsed=R.controlled_run([str(executable)],p,out/"outfit-test.log",30)
        report.update(status=parse_outfit(log,rc),exit_code=rc,elapsed_s=round(elapsed,3))
    return report
