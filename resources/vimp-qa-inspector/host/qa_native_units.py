"""Exact own-source CPU-only tests. No private source or executable retained.

This runner compiles the existing HUD unit and a small ownership harness with
the exact pure Rust FocusState definition extracted from a reviewed Git blob.
No engine/native input or pixel claim is made.
"""
import hashlib
from pathlib import Path
import shutil
import subprocess
import tempfile

HUD="QA.EXT.TRAINER.HUD.RESTORE"
FOCUS="QA.EXT.NUI.STACK.OWNERSHIP"
BLOBS={
 "client/gamehud.h":("06d9a7894719b37400a380c96de6ca05cd61c27e",4395,"daa03229ea738e210ff8ee74289039d6d17795f91f9b8f0f1d92f7720f6b5f7e"),
 "client/gamehud_test.cpp":("b048cd6358793d7079b69fa3a2e3b75cb030d5e7",4215,"5d8019050cc431f770533181fbcc3ca77da7d1a351bd0fb1eed94d1ddd092fe6"),
 "cli/src/nui.rs":("0268b7f23ed0837e811377ac016713196c05ffba",153809,"0d608496d94c73085552b197f0e52704fae16b623a48694533245754e374d2d5"),
}
# Both v0.3.9 and pinned reference 8ad6933 contain the same reviewed blobs.
# This test harness is authored for QA. Source is read from owner's checkout.
FOCUS_HARNESS=r"""
fn main() {
    let mut s=FocusState::default();
    assert_eq!(s,FocusState::default());
    let a=s.apply("qa-a",true,true,false);
    assert!(a.changed && a.focusable && s.res=="qa-a" && s.kb);
    let b=s.apply("qa-b",false,true,true);
    assert!(b.changed && b.give_back_game && b.no_activate && s.res=="qa-b" && s.keep_input);
    assert!(s.drop_resource("qa-a").is_none() && s.res=="qa-b" && s.cursor);
    let dropb=s.drop_resource("qa-b").unwrap();
    assert!(dropb.changed && dropb.click_through && s==FocusState::default());
    assert!(s.drop_resource("qa-a").is_none());
    s.apply("qa-a",true,true,false);
    s.apply("qa-b",true,true,false);
    assert!(s.res=="qa-b" && s.kb);
    assert!(s.drop_resource("QA-B").is_some() && s==FocusState::default());
    assert!(s.drop_resource("qa-b").is_none());
    let reacquire=s.apply("qa-a",true,true,false);
    assert!(reacquire.changed && reacquire.activate_nui && s.res=="qa-a");
    assert!(s.drop_resource("qa-b").is_none() && s.res=="qa-a");
    assert!(s.drop_resource("qa-a").is_some() && s==FocusState::default());
    println!("focus_owners: 12 assertions ok");
}
"""

def read_sources(repo,paths,R):
    out={}
    for name in paths:
        R.check_cancel()
        oid,size,digest=BLOBS[name]
        head=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"rev-parse","HEAD:"+name],timeout=5,stderr=subprocess.DEVNULL).decode("ascii").strip()
        if head!=oid:raise R.Blocked("unit source revision not reviewed")
        b=subprocess.check_output(["git","--no-replace-objects","-C",str(repo),"cat-file","blob",oid],timeout=5,stderr=subprocess.DEVNULL)
        if len(b)!=size or hashlib.sha256(b).hexdigest()!=digest:raise R.Blocked("unit source digest mismatch")
        out[name]=b
    R.check_cancel()
    return out

def focus_source(blob):
    # Markers each occur exactly once in the reviewed blob. The fragment is
    # pure structs/methods ending before the Windows/webview event machinery.
    begin=b"/// Tracks which resource holds NUI focus"
    end=b"\nenum Ev {"
    if blob.count(begin)!=1 or blob.count(end)!=1:
        raise ValueError("focus extraction markers changed")
    a=blob.index(begin);b=blob.index(end)
    if not 0<b-a<4096:raise ValueError("focus extraction extent changed")
    return blob[a:b]+FOCUS_HARNESS.encode("utf-8")

def verdict(case,log,rc):
    lines=log.strip().splitlines()
    if case==HUD:
        if rc==0 and len(lines)==19 and all(x.startswith("ok   ") for x in lines[:-1]) and lines[-1]=="gamehud_test: all passed":
            return "PASS"
        if rc==1 and len(lines)==19 and lines[-1]==f"gamehud_test: {sum(x.startswith('FAIL ') for x in lines[:-1])} failed" and any(x.startswith("FAIL ") for x in lines[:-1]) and all(x.startswith(("ok   ","FAIL ")) for x in lines[:-1]):
            return "FAIL"
    elif case==FOCUS and rc==0 and lines==["focus_owners: 12 assertions ok"]:
        return "PASS"
    return "INCONCLUSIVE"

def run(case,out,repo,R):
    if case not in (HUD,FOCUS):raise R.Blocked("no fixed source unit case")
    p,meta=R.repo_meta(repo)
    compiler=(shutil.which("g++") or shutil.which("clang++")) if case==HUD else shutil.which("rustc")
    if not compiler:raise R.Blocked("installed offline C++17 or rustc toolchain unavailable")
    src=read_sources(p,("client/gamehud.h","client/gamehud_test.cpp") if case==HUD else ("cli/src/nui.rs",),R)
    report={"evidence":"exact-own-source-unit","source":meta,"blobs":{n:hashlib.sha256(b).hexdigest() for n,b in src.items()},
            "scope":"CPU-only settings snapshot restore" if case==HUD else "CPU-only two-resource focus state ownership, not actual input routing",
            "status":"INCONCLUSIVE"}
    with tempfile.TemporaryDirectory(prefix="qa-unit-",dir=out) as tmp:
        w=Path(tmp);program=w/"unit.exe"
        if case==HUD:
            for n,b in src.items():(w/Path(n).name).write_bytes(b)
            args=[compiler,"-std=c++17","-O2","-Wall","-Wextra","gamehud_test.cpp","-o",program.name]
        else:
            try:generated=focus_source(src["cli/src/nui.rs"])
            except ValueError as e:raise R.Blocked(str(e)) from e
            (w/"focus_test.rs").write_bytes(generated)
            args=[compiler,"--edition=2021","focus_test.rs","-o",program.name]
        rc,_,elapsed=R.controlled_run(args,w,out/"unit-build.log",90)
        report.update(build_exit=rc,build_seconds=round(elapsed,3))
        if rc!=0 or not program.is_file():return report
        rc,log,elapsed=R.controlled_run([str(program)],w,out/"unit-test.log",30)
        report.update(status=verdict(case,log,rc),exit_code=rc,elapsed_s=round(elapsed,3))
    return report
