"""Fixed, private real-server player-scope probe. No arbitrary NUI arguments."""
from __future__ import annotations
import json, os, re, shutil, subprocess, time
from pathlib import Path

CASE_ID = "QA.EXT.SPECTATE.SCOPE"
STABLE = "20f8e410826e1e9a85990f3d9f6d190247a7b68b"
HERE = Path(__file__).resolve().parent
PHASES = {
    "baseline": "[true, false, false]",
    "watch": "[true, true, true]",
    "bucket": "[true, false, false]",
    "restorebucket": "[true, true, true]",
    "retarget": "[true, false, false]",
    "watchagain": "[true, true, true]",
    "stop": "[true, false, false]",
    "watchleave": "[true, true, true]",
    "targetleft": "[true, false, false]",
}

def stable_proto(repo, R):
    if not repo: raise R.Blocked("explicit scope-specific Stable source checkout required")
    p=Path(repo).resolve(strict=True)
    if not (p/"proto"/"Cargo.toml").is_file() or (p/"proto").is_symlink():
        raise R.Blocked("expected own Stable vimp-proto checkout")
    def git(*args):
        R.check_cancel()
        try:
            return subprocess.check_output(["git","-C",str(p),*args],text=True,timeout=5,stderr=subprocess.DEVNULL).strip()
        except (OSError,subprocess.SubprocessError):
            raise R.Blocked("Stable source verification failed")
    if git("rev-parse","HEAD")!=STABLE or Path(git("rev-parse","--show-toplevel")).resolve()!=p:
        raise R.Blocked("scope-specific checkout must be exact Stable v0.3.9 tag")
    if git("status","--porcelain","--untracked-files=all","--","proto"):
        raise R.Blocked("scope-specific proto source has local changes")
    return p/"proto"

def assess(log,rc):
    expected=[f"WITNESS {name} {membership} reverse=false samples=5" for name,membership in PHASES.items()]
    rows=[line for line in log.splitlines() if line.startswith("WITNESS ")]
    welcome=[line for line in log.splitlines() if line.startswith("WELCOME ")]
    ids=welcome[0].split()[1:] if len(welcome)==1 else []
    if (rc==0 and rows==expected and len(ids)==4 and len(set(ids))==4
        and all(re.fullmatch(r"[1-9][0-9]*",i) for i in ids)
        and log.splitlines().count("ALL_GRANTED")==1
        and log.splitlines().count("TERMINAL SCOPE PASS VISUAL_NOT_RUN VOICE_NOT_RUN")==1):
        return {"status":"PASS","phase_count":9,"membership_samples":45,"ordinary_grants":4}
    mismatch=re.search(r"^BLOCKED: (\w+) wanted \[(?:true|false)(?:, (?:true|false)){2}\], got \[(?:true|false)(?:, (?:true|false)){2}\], reverse=(?:true|false)$",log,re.M)
    if rc==2 and mismatch and mismatch[1] in PHASES:
        return {"status":"FAIL","phase":mismatch[1],"reason":"receiver membership mismatch"}
    return {"status":"BLOCKED","reason":"incomplete or invalid exact receiver witness"}

def fixture_case(out,server_bin,scope_repo,server_digest,R):
    R.check_cancel()
    if not isinstance(server_digest,str) or not re.fullmatch(r"[a-fA-F0-9]{64}",server_digest):
        raise R.Blocked("explicit Stable scope server SHA-256 required")
    server=R.executable(server_bin)
    actual=R.sha(server)
    if actual!=server_digest.lower():raise R.Blocked("scope server binary hash mismatch")
    proto=stable_proto(scope_repo,R)
    cargo=shutil.which("cargo")
    if not cargo:raise R.Blocked("Cargo unavailable for offline scope probe build")
    if Path(out).resolve().is_relative_to(HERE.parent):raise R.Blocked("scope evidence must be outside Inspector resource")
    root=Path(out)/"scope-lab"
    root.mkdir(exist_ok=False)
    lab=root/"lab";resources=lab/"resources";fixture=resources/"qa-scope-probe"
    fixture.mkdir(parents=True)
    for file in ("fxmanifest.lua","server.lua"):
        shutil.copy2(HERE/"scope_lab"/file,fixture/file)
    shutil.copytree(HERE.parent, resources/"vimp-qa-inspector",
                    ignore=shutil.ignore_patterns("host_bridge_runtime","__pycache__","*.pyc"))
    probe_dir=root/"probe";(probe_dir/"src").mkdir(parents=True)
    shutil.copy2(HERE/"scope_lab"/"main.rs",probe_dir/"src"/"main.rs")
    manifest='[package]\nname = "qa-scope-loopback-probe"\nversion = "0.1.0"\nedition = "2021"\n[workspace]\n[dependencies]\nvimp-proto = { path = '+json.dumps(proto.as_posix())+' }\n'
    (probe_dir/"Cargo.toml").write_text(manifest,encoding="utf-8")
    rc,_,_=R.controlled_run([cargo,"build","--offline","--release","--target-dir",probe_dir/"target"],probe_dir,root/"build.log",120)
    if rc!=0:raise R.Blocked("offline probe build failed; see scope-lab/build.log")
    probe=R.executable(probe_dir/"target"/"release"/("qa-scope-loopback-probe.exe" if os.name=="nt" else "qa-scope-loopback-probe"))
    result={"evidence":"real-loopback-scope","status":"BLOCKED","server_sha256":actual,
            "probe_sha256":R.sha(probe),"source_commit":STABLE,"visual_status":"NOT_RUN","voice_status":"NOT_RUN"}
    ps=pc=None;fs=[]
    deadline=time.monotonic()+180
    def launch(args,name,stdin=False):
        f=(root/(name+".log")).open("xb",buffering=0);fs.append(f)
        return R.launch(args,lab,f,keep_stdin=stdin)
    def log(name):
        return R.logtext(root/(name+".log"))
    def wait(check,timeout,why,allow_exit=False):
        end=min(time.monotonic()+timeout,deadline)
        while time.monotonic()<end:
            R.check_cancel()
            if ps and ps.poll() is not None:raise R.Blocked("scope server exited: "+why)
            if pc and pc.poll() is not None and not allow_exit:raise R.Blocked("scope probe exited: "+why)
            for name in ("server","probe"):
                path=root/(name+".log")
                if path.exists() and path.stat().st_size>R.MAX_LOG:raise R.Blocked("scope log cap exceeded")
            v=check()
            if v:return v
            time.sleep(.1)
        raise R.Blocked("scope timeout: "+why)
    def command(s):
        R.check_cancel()
        if not R.owns_listener(ps.pid,port):raise R.Blocked("scope server listener ownership lost")
        ps.stdin.write((s+"\n").encode("ascii"));ps.stdin.flush()
    try:
        port=R.ephemeral_port();target=f"127.0.0.1:{port}"
        cfg=lab/"server.cfg"
        cfg.write_text(f'endpoint_add_udp "{target}"\nset sv_master 0\nset sv_hostname "Private scope QA"\nset sv_maxclients 4\nset vimp_db off\nset vimp_autoreload 0\nset vimp_resources ./resources\nset vimp_qa_inspector 1\nset vimp_qa_profile local-visual\nset vimp_qa_scope_fixture 1\nensure vimp-qa-inspector\nensure qa-scope-probe\n',encoding="utf-8")
        ps=launch([server,"--cfg",cfg,"--bind",target,"--resources",resources],"server",True)
        wait(lambda:R.owns_listener(ps.pid,port),18,"owned listener")
        pc=launch([probe,str(port)],"probe")
        m=wait(lambda:re.search(r"^WELCOME (\d+) (\d+) (\d+) (\d+)$",log("probe"),re.M),20,"welcome")
        ids=m.groups()
        if len(set(ids))!=4 or any(not 0<int(i)<=65535 for i in ids):raise R.Blocked("invalid peer IDs")
        for q in ids:
            command("qa_inspector grant "+q)
            wait(lambda:f"player {q} granted access for 15 minutes" in log("server"),8,"ordinary grant")
        (lab/"grant-ready.txt").write_text(" ".join(ids),encoding="ascii")
        wait(lambda:"ALL_GRANTED" in log("probe"),20,"script permissions")
        for phase,membership in PHASES.items():
            wait(lambda:f"STAGE {phase}\n" in log("probe"),15,"stage "+phase)
            command("qa_scope_phase "+phase)
            wait(lambda:re.search(r"^.*QA_SCOPE "+phase+r"\s*$",log("server"),re.M),8,"server phase "+phase)
            (lab/"stage-ready.txt").write_text(phase,encoding="ascii")
            wait(lambda:f"WITNESS {phase} {membership} reverse=false samples=5\n" in log("probe"),12,"scope "+phase,phase=="targetleft")
        wait(lambda:pc.poll() is not None,10,"terminal",True)
        if not R.owns_listener(ps.pid,port):raise R.Blocked("scope server listener disappeared")
        result.update(assess(log("probe"),pc.returncode))
    except R.Blocked as e:
        if pc and pc.poll() is not None:
            observed=assess(log("probe"),pc.returncode)
            if observed["status"]=="FAIL":result.update(observed)
            else:result["reason"]=str(e)
        else:result["reason"]=str(e)
    finally:
        R.stop_owned(pc);R.stop_owned(ps)
        if ps and ps.stdin:ps.stdin.close()
        for f in fs:f.close()
        result["owned_process_exit"]={"probe":pc.poll() if pc else None,"server":ps.poll() if ps else None}
        (root/"summary.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    R.check_cancel()
    return result
