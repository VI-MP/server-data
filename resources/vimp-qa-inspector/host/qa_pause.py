"""Run exact native-free first-party pause clock test, never a game or desktop."""
import hashlib
from pathlib import Path
import re,shutil,subprocess,tempfile

BLOBS = {
    "pausecalc.h":("f4351d6a2ed7579c10ff0b6c31014ec1fc6615f9",2613,"4c846860640a13a096fc53a835f86a8c122b685e605bcfdd9f2ae05ad46ed449"),
    "pausecalc_test.cpp":("d87a8182717e1415de26fc9db1e5a8d91bb17bb7",3223,"ee4140e33952f84bf222b927ba11548155bbaf47850b50272a41b8f09d880be6"),
}
def parse_pause(log,rc):
    lines=log.strip().splitlines()
    if rc==0 and lines==["pausecalc_test: 16 of 16 checks passed"]:return "PASS"
    if rc==1 and len(lines)>1 and all(x.startswith("FAILED: ") for x in lines[:-1]) and lines[-1]==f"pausecalc_test: {17-len(lines)} of 16 checks passed":return "FAIL"
    return "INCONCLUSIVE"

def pinned_sources(repo,R):
    result={}
    for name,(oid,size,digest) in BLOBS.items():
        R.check_cancel()
        current=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"rev-parse","HEAD:client/"+name],timeout=5,stderr=subprocess.DEVNULL).decode("ascii").strip()
        if current!=oid:raise R.Blocked("pause clock revision not reviewed")
        raw=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"cat-file","blob",oid],timeout=5,stderr=subprocess.DEVNULL)
        if len(raw)!=size or hashlib.sha256(raw).hexdigest()!=digest:raise R.Blocked("pause source digest mismatch")
        result[name]=raw
    return result

def pause_case(out,repo,R):
    src,meta=R.repo_meta(repo)
    cxx=shutil.which("g++") or shutil.which("clang++")
    if cxx is None:raise R.Blocked("installed C++17 toolchain required")
    files=pinned_sources(src,R)
    report={"evidence":"pause-clock-cpp-exact","source":meta,"blobs":{n:hashlib.sha256(v).hexdigest() for n,v in files.items()},"status":"INCONCLUSIVE","reason":"exact first-party clock fixture; no real Alt+Tab or game session"}
    with tempfile.TemporaryDirectory(prefix="pause-owned-",dir=out) as work:
        p=Path(work)
        for n,v in files.items():(p/n).write_bytes(v)
        executable=p/"pause-test.exe"
        rc,_,elapsed=R.controlled_run([cxx,"-std=c++17","-O2","-Wall","-Wextra","pausecalc_test.cpp","-o",executable.name],p,out/"pause-build.log",90)
        report.update(build_exit=rc,build_seconds=round(elapsed,3))
        if rc!=0 or not executable.is_file():return report
        rc,log,elapsed=R.controlled_run([str(executable)],p,out/"pause-test.log",30)
        report.update(status=parse_pause(log,rc),exit_code=rc,elapsed_s=round(elapsed,3))
    return report
