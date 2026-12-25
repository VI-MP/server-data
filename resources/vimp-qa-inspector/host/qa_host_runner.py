#!/usr/bin/env python3
"""VI:MP QA host runner; local owned server or offline exact Rust tests, never public."""
from __future__ import annotations
import argparse
import hashlib
import itertools
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socket
import stat
import subprocess
import sys
import qa_real_fixtures
import qa_master_fixture
import qa_launch_candidate
import qa_bot_scenarios
import qa_mapper
import qa_native_units
import qa_loadscreen
import qa_pause
import qa_outfit
import qa_scope_fixture
import time
from datetime import datetime, timezone

SCHEMA = 1
MANIFEST = json.loads(Path(__file__).with_name("headless_cases.json").read_text(encoding="utf-8"))
CASES = MANIFEST["cases"]
PARTNERS = {"melee":"shoot", "duel":"victim", "victim":"duel", "brawl":"rival",
            "rival":"brawl", "grab":"held", "held":"grab", "gunner":"driveby"}
TARGETS = {"server-sim": ["-p","vimp-server","--test","sim"],
           "bot-lanes": ["-p","vimp-bot","--test","lanes_observed"],
           "bot-lib": ["-p","vimp-bot","--lib"],
           "proto-lib": ["-p","vimp-proto","--lib"],
           "server-lib": ["-p","vimp-server","--lib"],
           "server-preflight": ["-p","vimp-server","--test","preflight"],
           "server-health": ["-p","vimp-server","--test","health_loopback"],
           "cli-bin": ["-p","vimp","--bin","vimp"]}
MAX_LOG = 8 * 1024 * 1024
BOT_MIN_WATCH_S = 30 # Reject instant fabricated/mismatched success in real execution.
class Blocked(Exception): pass

# Optional operator-owned bridge cancellation hook. Normal CLI execution is unchanged.
CANCEL_CHECK = None
def check_cancel():
    if CANCEL_CHECK is not None and CANCEL_CHECK():
        raise KeyboardInterrupt

def timestamp(): return datetime.now(timezone.utc).isoformat()
def sha(path):
    h=hashlib.sha256()
    with open(path,"rb") as f:
        for block in iter(lambda:f.read(1024*1024),b""):
            check_cancel();h.update(block)
    return h.hexdigest()

def executable(path):
    if not path: raise Blocked("missing explicit executable path")
    p=Path(path).resolve(strict=True)
    if not p.is_file() or (os.name!="nt" and not os.access(p,os.X_OK)):
        raise Blocked("not an executable file")
    return p

def close_partners(lanes):
    out=list(dict.fromkeys(lanes))
    while any(x in PARTNERS and PARTNERS[x] not in out for x in out):
        out += [PARTNERS[x] for x in out if x in PARTNERS and PARTNERS[x] not in out]
    return out

def parse_lanes(log, rc):
    lines=log.splitlines()
    if rc!=0 or not lines or len(lines)>200 or any(not re.fullmatch(r"[a-z][a-z0-9_]{0,31}",x) for x in lines) or len(lines)!=len(set(lines)):
        raise Blocked("invalid --list-lanes output for this build")
    return lines

def parse_judge(log, rc, expected, elapsed=None):
    expected=set(expected); verdict={}; summaries=[]; watchers=[]; bad=False
    for line in log.splitlines():
        m=re.fullmatch(r"check: (PASS|FAIL) ([a-z][a-z0-9_]{0,31})(?:: (.+))?",line)
        if m:
            result,lane,why=m.groups()
            if lane in verdict or lane not in expected or (result=="PASS" and why) or (result=="FAIL" and not why):bad=True
            verdict[lane]={"status":result,"detail":(why or "")[:200]}
        elif (m:=re.fullmatch(r"check: (\d+) of (\d+) lanes pass",line)): summaries.append(tuple(map(int,m.groups())))
        elif (m:=re.fullmatch(r"check: watching (\d+) lanes for (\d+) s",line)): watchers.append(tuple(map(int,m.groups())))
        elif line.startswith("check:"):bad=True
    count=len([x for x in verdict.values() if x["status"]=="PASS"])
    if bad or set(verdict)!=expected or summaries!=[(count,len(expected))] or len(watchers)!=1 or watchers[0][0]!=len(expected) or not BOT_MIN_WATCH_S<=watchers[0][1]<=180:
        return {"status":"INCONCLUSIVE","reason":"judge evidence incomplete, contradictory or mismatched; inspect raw log","lanes":verdict}
    if elapsed is not None and elapsed+2 < watchers[0][1]:
        return {"status":"INCONCLUSIVE","reason":"process ended before its declared observation interval","lanes":verdict}
    good=count==len(expected)
    if rc!=(0 if good else 1):
        return {"status":"INCONCLUSIVE","reason":"judge exit does not match complete witness","lanes":verdict}
    return {"status":"PASS" if good else "FAIL","reason":"real socket judge verdict; no game-native or visual proof","lanes":verdict}

def parse_rust(log,rc,name):
    hits=re.findall(r"^test "+re.escape(name)+r" \.\.\. (ok|FAILED|ignored)\s*$",log,re.M)
    totals=re.findall(r"^test result: (ok|FAILED)\. (\d+) passed; (\d+) failed; (\d+) ignored;",log,re.M)
    if len(hits)==1 and re.search(r"^running 1 test\s*$",log,re.M) and len(totals)==1:
        if hits[0]=="ok" and totals[0]==("ok","1","0","0") and rc==0:
            return {"status":"PASS","reason":"one exact offline Rust test executed"}
        if hits[0]=="FAILED" and totals[0]==("FAILED","0","1","0") and rc!=0:
            return {"status":"FAIL","reason":"one exact offline Rust assertion failed"}
    return {"status":"INCONCLUSIVE","reason":"no unique exact executed test with consistent summary (build error, removed or ignored test, timeout, or wrong target)"}

def child_env():
    # Preserve process runtime/build lookup only. No tokens, credentials, proxy,
    # user-selected VIMP_* diagnostics, arbitrary compiler flags, or custom Rust args.
    allowed={"PATH","HOME","USERPROFILE","HOMEDRIVE","HOMEPATH","SYSTEMROOT","WINDIR","COMSPEC","PATHEXT",
             "TMP","TEMP","TMPDIR","APPDATA","LOCALAPPDATA","CARGO_HOME","RUSTUP_HOME","RUSTUP_TOOLCHAIN",
             "LANG","LC_ALL","LC_CTYPE","TERM","NUMBER_OF_PROCESSORS"}
    env={k:v for k,v in os.environ.items() if k.upper() in allowed}
    env["CARGO_NET_OFFLINE"]="true"
    return env

def launch(argv,cwd,log,keep_stdin=False):
    check_cancel()
    kwargs={"cwd":str(cwd),"stdin":subprocess.PIPE if keep_stdin else subprocess.DEVNULL,"stdout":log,"stderr":subprocess.STDOUT,
            "env":child_env()}
    kwargs.update({"creationflags":subprocess.CREATE_NEW_PROCESS_GROUP} if os.name=="nt" else {"start_new_session":True})
    return subprocess.Popen([str(x) for x in argv],**kwargs)

def stop_owned(p):
    if p is None or p.poll() is not None:return
    try:
        if os.name=="nt":
            # Own PID only; terminate its owned test children as well.
            taskkill=Path(os.environ.get("SystemRoot","C:/Windows"))/"System32/taskkill.exe"
            subprocess.run([str(taskkill),"/PID",str(p.pid),"/T","/F"],timeout=10,stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        else:
            os.killpg(p.pid,signal.SIGTERM)
        p.wait(timeout=3)
    except (OSError,subprocess.TimeoutExpired):
        if p.poll() is None:
            if os.name=="nt": p.kill()
            else:
                try: os.killpg(p.pid,signal.SIGKILL)
                except ProcessLookupError: pass
            p.wait(timeout=5)

def logtext(path):
    if path.stat().st_size>MAX_LOG: raise Blocked("log size cap exceeded; preserve partial evidence")
    return path.read_text(encoding="utf-8",errors="replace")

def controlled_run(argv,cwd,path,timeout,server=None,server_path=None):
    t0=time.monotonic();p=None
    check_cancel()
    try:
        with path.open("xb",buffering=0) as f:
            p=launch(argv,cwd,f)
            while p.poll() is None:
                check_cancel()
                if time.monotonic()-t0>timeout:raise Blocked("process timed out")
                if path.stat().st_size>MAX_LOG:raise Blocked("child log exceeded limit")
                if server is not None and (server.poll() is not None or server_path.stat().st_size>MAX_LOG):
                    raise Blocked("owned server stopped or its log exceeded limit")
                time.sleep(0.05)
            check_cancel()
            return p.returncode,logtext(path),time.monotonic()-t0
    finally:
        stop_owned(p)

def ephemeral_port():
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1",0))
        return s.getsockname()[1]

def owns_listener(pid,port):
    check_cancel()
    # Only report whether this exact PID owns this exact IPv4-loopback UDP endpoint.
    if os.name=="nt":
        netstat=Path(os.environ.get("SystemRoot","C:/Windows"))/"System32/netstat.exe"
        try:
            r=subprocess.run([str(netstat),"-ano","-p","UDP"],capture_output=True,text=True,timeout=3,check=True)
        except (OSError,subprocess.SubprocessError):return False
        rows=[l.split() for l in r.stdout.splitlines() if l.strip().startswith("UDP")]
        owns=any(len(l)>=4 and l[1]==f"127.0.0.1:{port}" and l[-1]==str(pid) for l in rows)
        wide=any(len(l)>=4 and l[1] in (f"0.0.0.0:{port}",f"[::]:{port}") and l[-1]==str(pid) for l in rows)
        return owns and not wide
    if not sys.platform.startswith("linux"):return False
    try:
        inode=set()
        for fd in Path(f"/proc/{pid}/fd").iterdir():
            try:m=re.fullmatch(r"socket:\[(\d+)\]",os.readlink(fd))
            except FileNotFoundError:continue # our fd enumeration itself may have closed an entry
            if m:inode.add(m.group(1))
        owned=[]
        for line in Path("/proc/net/udp").read_text().splitlines()[1:]:
            row=line.split()
            if len(row)>9 and row[9] in inode:owned.append(row[1])
        return f"0100007F:{port:04X}" in owned and f"00000000:{port:04X}" not in owned
    except (OSError,IndexError):return False

def socket_case(case, out, server_bin, bot_bin, run_id, timeout=150):
    check_cancel()
    server=executable(server_bin);bot=executable(bot_bin)
    result={"evidence":"socket-judge","binaries":{"server_sha256":sha(server),"bot_sha256":sha(bot)}}
    rc,lane_text,_=controlled_run([bot,"--list-lanes"],out,out/"list-lanes.log",10)
    available=parse_lanes(lane_text,rc); lanes=close_partners(case["checks"])
    missing=set(lanes)-set(available)
    if missing: raise Blocked("requested lanes are unavailable in this bot build: "+",".join(sorted(missing)))
    lanes=[l for l in available if l in lanes]; result["requested_lanes"]=lanes
    if len(lanes)>20:raise Blocked("case exceeds per-run bot quota")
    result["requested_lanes"]=lanes
    # New directory only, own DB in memory, no user resources, never announced.
    lab=out/"loopback-lab";lab.mkdir();(lab/"resources").mkdir()
    port=ephemeral_port();target=f"127.0.0.1:{port}"
    cfg=lab/"server.cfg"
    cfg.write_text(f'endpoint_add_udp "{target}"\nset sv_master 0\nset sv_hostname "VI-MP disposable QA"\nset sv_maxclients 24\nset vimp_db off\nset vimp_autoreload 0\nset vimp_resources ./resources\n',encoding="utf-8")
    server_log=out/"server.log";proc=None
    try:
        with server_log.open("xb",buffering=0) as f:
            proc=launch([server,"--cfg",cfg,"--bind",target,"--resources",lab/"resources"],lab,f,keep_stdin=True)
            until=time.monotonic()+12
            while proc.poll() is None and not owns_listener(proc.pid,port) and time.monotonic()<until:
                check_cancel()
                if server_log.stat().st_size>MAX_LOG:raise Blocked("owned server log exceeded limit")
                time.sleep(.1)
            if proc.poll() is not None or not owns_listener(proc.pid,port):
                raise Blocked("unable to verify this newly launched server owns its IPv4 loopback UDP endpoint")
            args=[bot,"--server",target,"--synctest","--lanes",",".join(lanes),"--check"]
            rc,log,duration=controlled_run(args,lab,out/"bot.log",timeout,proc,server_log)
            if proc.poll() is not None or not owns_listener(proc.pid,port):
                raise Blocked("server endpoint ownership lost")
            result.update(parse_judge(log,rc,lanes,duration))
            result.update({"elapsed_s":round(duration,3),"exit_code":rc,"bot_log":"bot.log","server_log":"server.log"})
            return result
    finally:
        stop_owned(proc)
        if proc is not None and proc.stdin is not None:proc.stdin.close()

def repo_meta(repo):
    if not repo:raise Blocked("explicit local VI:MP source checkout required")
    p=Path(repo).resolve(strict=True)
    if not (p/"Cargo.toml").is_file() or not (p/"server").is_dir() or not (p/"bot").is_dir() or not (p/"proto").is_dir():
        raise Blocked("not an expected VI:MP Cargo workspace")
    # Local git metadata only; deliberately do not retain the path or filenames.
    try:
        commit=subprocess.check_output(["git","-C",str(p),"rev-parse","HEAD"],text=True,timeout=4,stderr=subprocess.DEVNULL).strip()
        dirty=bool(subprocess.check_output(["git","-C",str(p),"status","--porcelain"],text=True,timeout=5,stderr=subprocess.DEVNULL).strip())
    except (OSError,subprocess.SubprocessError):commit="unknown";dirty=None
    return p,{"commit":commit,"dirty":dirty}

def simulator_case(checks,out,repo,timeout=900):
    p,meta=repo_meta(repo)
    cargo=shutil.which("cargo")
    if cargo is None:raise Blocked("cargo unavailable; install toolchain yourself or use existing trusted build environment")
    reports=[];deadline=time.monotonic()+timeout
    for i,t in enumerate(checks):
        check_cancel()
        name=t["name"];target=t["target"];remaining=deadline-time.monotonic()
        if remaining<=0:
            reports.append({"target":target,"name":name,"status":"INCONCLUSIVE","reason":"run budget exhausted"})
            continue
        if target not in TARGETS or not re.fullmatch(r"[a-z][a-z0-9_]*(?:::[a-z][a-z0-9_]*)*",name):
            raise Blocked("manifest invalid")
        path=out/f"rust-{i:03d}.log"
        try:
            argv=[cargo,"test","--locked","--offline",*TARGETS[target],name,"--","--exact"]
            rc,log,duration=controlled_run(argv,p,path,min(300,remaining))
            res=parse_rust(log,rc,name);res.update({"elapsed_s":round(duration,3),"exit_code":rc})
        except (Blocked,OSError) as e:
            res={"status":"INCONCLUSIVE","reason":str(e)}
        reports.append(dict(res,target=target,name=name,log=path.name))
    statuses={r["status"] for r in reports}
    return {"evidence":"simulator-rust-exact","status":"FAIL" if "FAIL" in statuses else "PASS" if statuses=={"PASS"} else "INCONCLUSIVE",
            "source":meta,"tests":reports,"reason":"source-level exact test assertions; not visual coverage"}

def verified_complete_server(case_id, result):
    """A whole-case PASS is possible only for the audited, purely server-side fixtures.

    A manifest declaration alone or a bot/simulator PASS is insufficient. The
    real fixture itself must have recorded every required criterion.
    """
    meta=CASES.get(case_id,{})
    checks=result.get("subchecks")
    return (meta.get("mode")=="real_fixture" and meta.get("complete_server") is True
            and case_id in qa_real_fixtures.COMPLETE_SERVER_CASES
            and isinstance(checks,list) and len(checks)==1 and isinstance(checks[0],dict)
            and checks[0].get("evidence")=="real-loopback-resource"
            and checks[0].get("status")=="PASS" and checks[0].get("complete_server") is True
            and isinstance(checks[0].get("server_sha256"),str)
            and len(checks[0]["server_sha256"])==64
            and all(c in "0123456789abcdef" for c in checks[0]["server_sha256"].lower())
            and result.get("headless_status")=="PASS")

def dispatch(args):
    case=CASES[args.case]
    if args.cmd=="plan":
        a=dict(case)
        a["command_example"]=f"python qa_host_runner.py run {args.case} --out evidence/{args.case}-NEW"+(" --bot-bin /path/to/vimp-bot --server-bin /path/to/vimp-server" if case["mode"] in ("bot_socket","bot_scenario") or case["id"]==qa_master_fixture.CASE_ID else " --server-bin /path/to/vimp-server" if case["mode"]=="real_fixture" else " --candidate-root /path/to/private/launch-v2-qa-candidates" if case["mode"]=="candidate_tests" else " --server-bin /path/to/stable-server --scope-repo /path/to/stable-VI-MP --scope-server-sha256 SHA256" if case["mode"]=="scope_fixture" else "" if case["mode"]=="resource_loadscreen" else " --repo /path/to/local/VI-MP")
        print(json.dumps(a,ensure_ascii=False,indent=2));return 0
    out=Path(args.out).resolve()
    out.mkdir(parents=True,exist_ok=False)
    run_id=out.resolve().name
    result={"schema":SCHEMA,"case":args.case,"run_id":run_id,"started_at":timestamp(),"status":"INCONCLUSIVE",
            "visual_status":"NOT_RUN","scope":case["scope"],"subchecks":[]}
    mode=case["mode"] if args.mode=="auto" else args.mode
    try:
        check_cancel()
        if mode=="bot_socket":
            if case["mode"]!="bot_socket":raise Blocked("this case has no socket-judge adapter; plan identifies its simulator recipe")
            result["subchecks"].append(socket_case(case,out,args.server_bin,args.bot_bin,run_id))
        elif mode=="sim_tests":
            checks=case["checks"] if case["mode"]=="sim_tests" else case.get("sim_checks")
            if not checks:raise Blocked("no matching exact Rust checks established")
            result["subchecks"].append(simulator_case(checks,out,args.repo))
        elif mode=="real_fixture":
            if case["mode"]!="real_fixture":raise Blocked("this case has no real server fixture")
            result["subchecks"].append(qa_master_fixture.fixture_case(out,args.server_bin,args.bot_bin,sys.modules[__name__]) if case["id"]==qa_master_fixture.CASE_ID else qa_real_fixtures.fixture_case(case["id"],out,args.server_bin,sys.modules[__name__]))
        elif mode=="resource_loadscreen":
            if case["mode"]!="resource_loadscreen":raise Blocked("this case has no fixed resource loadscreen probe")
            result["subchecks"].append(qa_loadscreen.loadscreen_case(out,sys.modules[__name__]))
        elif mode=="cpp_outfit":
            if case["mode"]!="cpp_outfit":raise Blocked("this case has no fixed wardrobe suite")
            result["subchecks"].append(qa_outfit.outfit_case(out,args.repo,sys.modules[__name__]))
        elif mode=="cpp_pause":
            if case["mode"]!="cpp_pause":raise Blocked("this case has no fixed pause-clock suite")
            result["subchecks"].append(qa_pause.pause_case(out,args.repo,sys.modules[__name__]))
        elif mode=="native_unit":
            if case["mode"]!="native_unit":raise Blocked("this case has no fixed own-source unit")
            result["subchecks"].append(qa_native_units.run(case["id"],out,args.repo,sys.modules[__name__]))
        elif mode=="cpp_mapper":
            if case["mode"]!="cpp_mapper":raise Blocked("this case has no fixed mapper suite")
            result["subchecks"].append(qa_mapper.mapper_case(out,args.repo,sys.modules[__name__]))
        elif mode=="bot_scenario":
            if case["mode"]!="bot_scenario":raise Blocked("this case has no fixed bot scenario")
            result["subchecks"].append(qa_bot_scenarios.scenario_case(case,out,args.server_bin,args.bot_bin,sys.modules[__name__]))
        elif mode=="scope_fixture":
            if case["mode"]!="scope_fixture" or case["id"]!=qa_scope_fixture.CASE_ID:raise Blocked("no fixed scope fixture")
            result["subchecks"].append(qa_scope_fixture.fixture_case(out,args.server_bin,getattr(args,"scope_repo",None),getattr(args,"scope_server_sha256",None),sys.modules[__name__]))
        elif mode=="candidate_tests":
            if case["mode"]!="candidate_tests":raise Blocked("no pinned launch candidate test")
            result["subchecks"].append(qa_launch_candidate.case_run(case["id"],out,getattr(args,"candidate_root",None),sys.modules[__name__]))
        else:raise Blocked("invalid mode")
    except (Blocked,OSError,subprocess.SubprocessError) as e:
        result["subchecks"].append({"status":"BLOCKED","reason":str(e)})
    except KeyboardInterrupt:
        result["subchecks"].append({"status":"ABORTED","reason":"cancelled; owned children terminated"})
    result["ended_at"]=timestamp()
    statuses={r["status"] for r in result["subchecks"]}
    result["headless_status"]="FAIL" if "FAIL" in statuses else "PASS" if statuses=={"PASS"} else "ABORTED" if statuses=={"ABORTED"} else "BLOCKED" if statuses=={"BLOCKED"} else "INCONCLUSIVE"
    # A PASS headless is not whole-case/visual success except for an explicit,
    # validated complete server-only fixture whose catalog requires no game image.
    complete=mode=="real_fixture" and verified_complete_server(args.case,result)
    if complete:
        result["complete_server"]=True;result["visual_applicable"]=False
    result["status"]="FAIL" if result["headless_status"]=="FAIL" else "PASS" if complete else "INCONCLUSIVE"
    (out/"result.json").write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(result,ensure_ascii=False,indent=2))
    return {"PASS":0,"FAIL":1,"BLOCKED":2,"INCONCLUSIVE":2,"ABORTED":130}[result["headless_status"]]

def run_all(args):
    """Execute every declared headless recipe, serially, with durable per-case evidence."""
    out=Path(args.out).resolve()
    out.mkdir(parents=True,exist_ok=False)
    ids=list(CASES)
    if args.kind!="all":
        ids=[case for case in ids if CASES[case]["mode"]==args.kind]
    if args.start_at:
        if args.start_at not in ids:raise Blocked("start case is not in selected suite")
        ids=ids[ids.index(args.start_at):]
    rows=[]
    def checkpoint():
        counts={k:sum(r["headless_status"]==k for r in rows) for k in ("PASS","FAIL","BLOCKED","INCONCLUSIVE","ABORTED")}
        data={"schema":SCHEMA,"scope":"headless-only","case_count":len(ids),"completed":len(rows),
              "counts":counts,"next_case":ids[len(rows)] if len(rows)<len(ids) else None,
              "visual_status":"NOT_RUN","results":rows}
        temp=out/"summary.tmp";temp.write_text(json.dumps(data,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
        temp.replace(out/"summary.json")
    checkpoint()
    for i,case in enumerate(ids):
        target=out/f"{i+1:03d}-{case}"
        # Never pass caller-configured arbitrary executable arguments or server address.
        run=argparse.Namespace(cmd="run",case=case,mode="auto",out=str(target),
                               repo=args.repo,server_bin=args.server_bin,bot_bin=args.bot_bin,candidate_root=getattr(args,"candidate_root",None),scope_repo=getattr(args,"scope_repo",None),scope_server_sha256=getattr(args,"scope_server_sha256",None))
        try:
            rc=dispatch(run)
            result=json.loads((target/"result.json").read_text(encoding="utf8"))
            row={"case":case,"headless_status":result["headless_status"],"status":result["status"],
                 "visual_status":"NOT_RUN","evidence":str(Path(target.name)/"result.json")}
            if result.get("complete_server") is True:
                row.update(complete_server=True,visual_applicable=False)
        except (OSError,Blocked,ValueError,KeyError,subprocess.SubprocessError) as e:
            rc=2
            row={"case":case,"headless_status":"BLOCKED","status":"INCONCLUSIVE",
                 "visual_status":"NOT_RUN","reason":str(e)[:200]}
        rows.append(row);checkpoint()
        if rc==130:return 130
    return 1 if any(r["headless_status"]=="FAIL" for r in rows) else 2 if any(r["headless_status"]!="PASS" for r in rows) else 0

NONCE=re.compile(r"^[a-zA-Z0-9_-]{16,64}$")
def private_dir(path):
    p=Path(path)
    if p.is_symlink():raise Blocked("queue/result directory must not be a symlink")
    p.mkdir(parents=True,exist_ok=True,mode=0o700)
    if not p.is_dir():raise Blocked("expected private directory")
    if os.name!="nt":
        mode=p.stat()
        if mode.st_uid!=os.getuid() or mode.st_mode & 0o022:
            raise Blocked("queue/result directory not exclusively writable by operator")
    return p.resolve()

def read_request(file,nonce):
    if file.is_symlink() or not file.is_file() or file.stat().st_size>256:
        raise Blocked("request must be a regular, non-symlink, <=256-byte file")
    flags=os.O_RDONLY|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_NONBLOCK",0)
    fd=os.open(file,flags)
    try:
        st=os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_size>256:
            raise Blocked("invalid request file")
        if os.name!="nt" and (st.st_uid!=os.getuid() or st.st_mode&0o022):raise Blocked("request not operator-owned")
        raw=os.read(fd,257)
        if len(raw)>256:raise Blocked("request too large")
    finally:os.close(fd)
    def no_duplicates(pairs):
        d={}
        for k,v in pairs:
            if k in d:raise Blocked("duplicate request field")
            d[k]=v
        return d
    try:d=json.loads(raw.decode("utf-8"),object_pairs_hook=no_duplicates)
    except (UnicodeError,ValueError) as e:raise Blocked("request is not strict UTF-8 JSON") from e
    if type(d)!=dict or set(d)!={"caseId","nonce"} or type(d["caseId"])!=str or d["caseId"] not in CASES or d["nonce"]!=nonce:
        raise Blocked("invalid request schema, nonce, or unknown caseId")
    return d

def claim_one(queue,claims,results,args):
    # Bounded enumeration; oversized queue is not processed arbitrarily.
    items=list(itertools.islice(queue.iterdir(),257))
    if len(items)>256:raise Blocked("queue has too many files; operator cleanup required")
    for entry in sorted(items,key=lambda x:x.name):
        if entry.suffix!=".json" or not NONCE.fullmatch(entry.stem):continue
        nonce=entry.stem;claim=claims/nonce
        try:
            mode=entry.lstat().st_mode
            if not stat.S_ISREG(mode) and not stat.S_ISLNK(mode):continue
        except FileNotFoundError:continue
        if claim.exists() or claim.is_symlink():
            continue # Never re-run nonce, even after failed/aborted claim.
        if (results/nonce).exists() or (results/nonce).is_symlink():continue
        try:claim.mkdir(mode=0o700)
        except FileExistsError:continue
        try:
            # Rename only inside the explicit operator-owned queue; nonce directories are new.
            claimed=claim/"request.json";entry.rename(claimed)
            request=read_request(claimed,nonce)
        except (OSError,Blocked) as e:
            (claim/"rejected.json").write_text(json.dumps({"nonce":nonce,"status":"REJECTED","reason":str(e)})+"\n",encoding="utf8")
            print(f"queue: rejected nonce {nonce}",flush=True)
            return True
        run=argparse.Namespace(cmd="run",case=request["caseId"],mode="auto",out=str(results/nonce),
                               repo=args.repo,server_bin=args.server_bin,bot_bin=args.bot_bin,candidate_root=getattr(args,"candidate_root",None),scope_repo=getattr(args,"scope_repo",None),scope_server_sha256=getattr(args,"scope_server_sha256",None))
        # Request cannot set mode, server address, executable, timeout, args, output path, or source directory.
        try:rc=dispatch(run)
        except (OSError,Blocked) as e:
            (claim/"rejected.json").write_text(json.dumps({"nonce":nonce,"status":"BLOCKED","reason":str(e)})+"\n",encoding="utf8")
            rc=2
        (claim/"completed.json").write_text(json.dumps({"nonce":nonce,"exit_code":rc})+"\n",encoding="utf8")
        if rc==130:raise KeyboardInterrupt
        return True
    return False

def watch(args):
    queue=private_dir(args.queue)
    claims=private_dir(queue/"claims")
    results=private_dir(args.results)
    if results==queue or results==claims:raise Blocked("queue/results must be separate directories")
    try:
        while True:
            processed=claim_one(queue,claims,results,args)
            if args.once:return 0
            # At most one owned test run at a time; explicit console Ctrl+C cancels.
            time.sleep(1)
    except KeyboardInterrupt:return 130

def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__); sub=p.add_subparsers(dest="cmd",required=True)
    q=sub.add_parser("list");q.add_argument("--json",action="store_true")
    q=sub.add_parser("plan");q.add_argument("case",choices=CASES)
    q=sub.add_parser("run");q.add_argument("case",choices=CASES);q.add_argument("--mode",choices=["auto","bot_socket","sim_tests","real_fixture","bot_scenario","cpp_mapper","cpp_pause","cpp_outfit","candidate_tests","scope_fixture","resource_loadscreen","native_unit"],default="auto");q.add_argument("--out",required=True);q.add_argument("--repo");q.add_argument("--server-bin");q.add_argument("--bot-bin");q.add_argument("--candidate-root");q.add_argument("--scope-repo");q.add_argument("--scope-server-sha256")
    q=sub.add_parser("run-all");q.add_argument("--out",required=True);q.add_argument("--kind",choices=["all","bot_socket","sim_tests","real_fixture","bot_scenario","cpp_mapper","cpp_pause","cpp_outfit","candidate_tests","scope_fixture","resource_loadscreen","native_unit"],default="all");q.add_argument("--start-at",choices=CASES);q.add_argument("--repo");q.add_argument("--server-bin");q.add_argument("--bot-bin");q.add_argument("--candidate-root");q.add_argument("--scope-repo");q.add_argument("--scope-server-sha256")
    q=sub.add_parser("watch");q.add_argument("--queue",required=True);q.add_argument("--results",required=True);q.add_argument("--repo");q.add_argument("--server-bin");q.add_argument("--bot-bin");q.add_argument("--candidate-root");q.add_argument("--scope-repo");q.add_argument("--scope-server-sha256");q.add_argument("--once",action="store_true")
    args=p.parse_args(argv)
    if args.cmd=="list":
        if args.json: print(json.dumps(MANIFEST,ensure_ascii=False,indent=2))
        else:
            for id,c in sorted(CASES.items()):print(f'{id:20s} {c["mode"]:12s} {c["title"]}')
        return 0
    try:return watch(args) if args.cmd=="watch" else run_all(args) if args.cmd=="run-all" else dispatch(args)
    except (OSError,Blocked) as e:
        print(f"BLOCKED: {e}",file=sys.stderr);return 2
if __name__=="__main__": raise SystemExit(main())
