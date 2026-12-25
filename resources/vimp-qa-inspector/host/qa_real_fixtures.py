"""Real, bounded VI:MP server resource fixtures; only an explicit trusted binary.
No public server, no arbitrary resource upload, no user database or network address.
All outputs are in a new owned directory created by qa_host_runner.
"""
from contextlib import contextmanager, closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import re
import secrets
import sqlite3
import threading
import time

CASE_IDS = ("EXT.SRV.D04", "EXT.SRV.D06", "EXT.SRV.D07", "EXT.SRV.H03", "EXT.SRV.R09")
RESOURCE = "qa_fixture"
DB = "qa-fixture.sqlite"
MAX_WAIT = 35.0
COMPLETE_SERVER_CASES = frozenset(('EXT.SRV.D04', 'EXT.SRV.D06'))

class FixtureBlocked(RuntimeError): pass
class FixtureMismatch(RuntimeError): pass

# These scripts exercise the documented server natives, not mocked game calls.
PRELUDE = r'''
local resource = GetCurrentResourceName()
local nonce = %TOKEN%
local function mark(phase, result)
    assert(SaveResourceFile(resource, phase..'.txt', nonce..'|'..result, -1), 'fixture marker unavailable')
end
local function check(ok, key)
    if not ok then mark('failed',key); error('fixture_assertion:'..key) end
end
local function sql(q,p) return VimpDbQuery(q,p) end
local function eq(q, expected, key)
    local rows=sql(q)
    check(#rows==#expected,key..'_count')
    for i,r in ipairs(rows) do check(r.v==expected[i],key..'_value') end
end
local function api(db,tx,kvp,http)
    if type(SaveResourceFile)~='function' or type(LoadResourceFile)~='function' or
      (db and type(VimpDbQuery)~='function') or
      (tx and type(VimpDbTransaction)~='function') or
      (kvp and (type(GetResourceKvpString)~='function' or type(SetResourceKvp)~='function')) or
      (http and type(PerformHttpRequestAwait)~='function') then
        if type(SaveResourceFile)=='function' then mark('blocked','api_unavailable') end
        return false
    end
    return true
end
local function gate(phase) -- host writes the corresponding own file
    for _=1,400 do
        if LoadResourceFile(resource,phase..'.txt')==nonce then return true end
        Wait(50)
    end
    mark('blocked','host_gate_timeout')
    return false
end
'''
D04_A = r'''
if not api(true,true,false,false) then return end
sql('CREATE TABLE qa_data (id INTEGER PRIMARY KEY,v INTEGER NOT NULL)')
check(VimpDbTransaction({'INSERT INTO qa_data VALUES (1,10)','INSERT INTO qa_data VALUES (2,20)'})==true,'seed')
eq('SELECT v FROM qa_data ORDER BY id',{10,20},'seed_rows')
sql('BEGIN IMMEDIATE')
sql('UPDATE qa_data SET v=11 WHERE id=1')
sql('UPDATE qa_data SET v=21 WHERE id=2')
eq('SELECT v FROM qa_data ORDER BY id',{11,21},'txn_visible_to_writer')
mark('pending','uncommitted')
-- Do not commit. The supervisor force-kills this exact owned process now.
while true do Wait(100) end
'''
D04_B = r'''
if not api(true,true,false,false) then return end
eq('SELECT v FROM qa_data ORDER BY id',{10,20},'recovered_rows')
check(VimpDbTransaction({'UPDATE qa_data SET v=12 WHERE id=1','UPDATE qa_data SET v=22 WHERE id=2'})==true,'post_restart_transaction')
eq('SELECT v FROM qa_data ORDER BY id',{12,22},'post_restart_rows')
mark('done','recovered_and_committed')
'''
D04_C = r'''
if not api(true,true,false,false) then return end
eq('SELECT v FROM qa_data ORDER BY id',{12,22},'restored_rows')
mark('restore_done','restored_database_opened')
'''
D06 = r'''
if not api(true,true,false,false) then return end
sql('CREATE TABLE qa_account(id INTEGER PRIMARY KEY,v INTEGER NOT NULL)')
sql('INSERT INTO qa_account VALUES (1,10),(2,20)')
sql('CREATE TABLE qa_schema(v INTEGER NOT NULL)')
sql('INSERT INTO qa_schema VALUES (1)')
sql('CREATE TABLE qa_witness(v INTEGER NOT NULL)')
sql('INSERT INTO qa_witness VALUES (77)')
sql('CREATE TABLE qa_audit(v INTEGER PRIMARY KEY)')
local ok, reason=VimpDbTransaction({
    'ALTER TABLE qa_account ADD COLUMN state TEXT DEFAULT "active"',
    'UPDATE qa_schema SET v=2',
    'INSERT INTO qa_missing_table VALUES(1)',
})
check(ok==false and type(reason)=='string' and #reason>0,'failed_migration_must_reject')
eq('SELECT v FROM qa_schema',{1},'rollback_version')
eq('SELECT COUNT(*) AS v FROM pragma_table_info("qa_account") WHERE name="state"',{0},'rollback_ddl')
eq('SELECT v FROM qa_account ORDER BY id',{10,20},'rollback_rows')
local function migrate()
    local v=sql('SELECT v FROM qa_schema')[1].v
    if v==2 then return false end
    check(v==1,'valid_source_version')
    check(VimpDbTransaction({
        'ALTER TABLE qa_account ADD COLUMN state TEXT DEFAULT "active"',
        'UPDATE qa_schema SET v=2',
        'INSERT INTO qa_audit VALUES (2)',
    })==true,'valid_migration')
    return true
end
check(migrate()==true,'first_applied')
check(migrate()==false,'second_noop')
eq('SELECT v FROM qa_schema',{2},'version_2')
eq('SELECT COUNT(*) AS v FROM qa_account WHERE state="active"',{2},'backfill')
eq('SELECT v FROM qa_account ORDER BY id',{10,20},'preserved_rows')
eq('SELECT v FROM qa_witness',{77},'witness')
eq('SELECT COUNT(*) AS v FROM qa_audit',{1},'one_audit')
mark('done','rollback_then_one_migration')
'''
D07 = r'''
if not api(true,true,false,false) then return end
sql('CREATE TABLE qa_data(id INTEGER PRIMARY KEY,v INTEGER NOT NULL)')
sql('INSERT INTO qa_data VALUES (1,10),(2,20)')
local seq=0
CreateThread(function()
    while true do
        seq=seq+1
        mark('heartbeat', tostring(seq)..','..tostring(GetGameTimer()))
        Wait(100)
    end
end)
mark('seeded','ready')
if not gate('start_locked') then return end
local ok,reason=VimpDbTransaction({'UPDATE qa_data SET v=11 WHERE id=1','UPDATE qa_data SET v=21 WHERE id=2'})
check(ok==false and type(reason)=='string','locked_write_must_reject')
check(reason:lower():find('locked',1,true)~=nil or reason:lower():find('busy',1,true)~=nil,'specific_lock_error')
mark('conflict','locked')
if not gate('start_retry') then return end
eq('SELECT v FROM qa_data ORDER BY id',{10,20},'failed_write_rolled_back')
check(VimpDbTransaction({'UPDATE qa_data SET v=12 WHERE id=1','UPDATE qa_data SET v=22 WHERE id=2'})==true,'retry_after_release')
eq('SELECT v FROM qa_data ORDER BY id',{12,22},'retry_rows')
mark('done','lock_recovered')
'''
R09_A = r'''
if not api(true,true,true,false) then return end
check(GetResourceKvpString('qa_run')==nil,'fresh_lab')
SetResourceKvp('qa_run','first_process')
check(GetResourceKvpString('qa_run')=='first_process','kvp_committed')
sql('CREATE TABLE qa_state(id INTEGER PRIMARY KEY,v INTEGER NOT NULL)')
sql('INSERT INTO qa_state VALUES (1,1)')
local transient='old_process_handle'
RegisterCommand('qa_first',function(source,args) if source==0 and transient=='old_process_handle' then mark('old_command','first_process') end end,false)
mark('ready','first_process')
while true do Wait(100) end
'''
R09_B = r'''
if not api(true,true,true,false) then return end
check(GetResourceKvpString('qa_run')=='first_process','restore_committed_kvp')
eq('SELECT v FROM qa_state',{1},'restart_db')
-- A new process registers only its new command, not the old runtime handler.
RegisterCommand('qa_second',function(source,args)
    if source==0 then
        sql('UPDATE qa_state SET v=2 WHERE id=1')
        SetResourceKvp('qa_run','second_process')
        check(GetResourceKvpString('qa_run')=='second_process','new_generation_kvp')
        mark('new_command','second_process')
    end
end,false)
mark('ready2','second_process')
while true do Wait(100) end
'''
H03 = r'''
if not api(false,false,false,true) then return end
local base=%BASE%
local direct,body=PerformHttpRequestAwait(base..'/direct','GET','',{}, {followLocation=false})
if direct~=200 or body~='owned-http-fixture' then mark('blocked','loopback_http_unavailable'); return end
local nofollow=PerformHttpRequestAwait(base..'/redirect','GET','',{}, {followLocation=false})
check(nofollow==302,'disabled_redirect_status')
local follow,landed=PerformHttpRequestAwait(base..'/redirect','GET','',{}, {followLocation=true})
check(follow==200 and landed=='owned-http-fixture','explicit_follow')
local bad,forbidden=PerformHttpRequestAwait(base..'/file','GET','',{}, {followLocation=true})
check(bad==0 and forbidden~='owned-file-fixture','file_scheme_rejected')
local looped=PerformHttpRequestAwait(base..'/loop','GET','',{}, {followLocation=true})
check(looped==0,'redirect_loop_bounded')
mark('done','http_redirect_and_budget')
'''

def write_new(path: Path, text: str):
    with path.open("x", encoding="utf-8", newline="\n") as f:
        f.write(text)

class Lab:
    def __init__(self, out, server_bin, host):
        self.host = host
        self.binary = host.executable(server_bin)
        self.lab = out / "real-loopback-lab"
        self.lab.mkdir()
        self.resource = self.lab / "resources" / RESOURCE
        self.resource.mkdir(parents=True)
        self.out=out
        self.db=self.lab / DB
        self.nonce=secrets.token_hex(16)
        self.report={"evidence":"real-loopback-resource","server_sha256":host.sha(self.binary),"phases":[],"logs":[]}
        self.proc=None
        self.ports=set()
        write_new(self.resource/"fxmanifest.lua","fx_version 'cerulean'\nserver_script 'fixture.lua'\n")
    @contextmanager
    def start(self, script, label, extra=None):
        if self.proc is not None:
            raise FixtureBlocked("previous owned process is still active")
        # Rewrite only the just-created fixture script between processes, not an existing resource.
        source=PRELUDE.replace("%TOKEN%",json.dumps(self.nonce))
        for key,value in (extra or {}).items():
            script=script.replace(key,json.dumps(value))
        if self.db.parent != self.lab or self.db.name not in (DB,"qa-restored.sqlite"):
            raise FixtureBlocked("fixture database must stay inside its disposable lab")
        path=self.resource/"fixture.lua"
        content=source+"\nCreateThread(function()\n"+script+"\nend)\n"
        path.write_text(content,encoding="utf-8")
        for _ in range(8):
            port=self.host.ephemeral_port()
            if port not in self.ports: break
        else: raise FixtureBlocked("could not allocate distinct fixture loopback port")
        self.ports.add(port)
        target=f"127.0.0.1:{port}"
        cfg=self.lab/"server.cfg"
        cfg.write_text(
            f'endpoint_add_udp "{target}"\nset sv_master 0\nset sv_hostname "VI-MP disposable QA"\n'
            f'set sv_maxclients 2\nset vimp_db {self.db.name}\nset vimp_db_strict 1\n'
            'set vimp_autoreload 0\nset vimp_resources ./resources\nensure qa_fixture\n',
            encoding="utf-8")
        log=self.out/f"fixture-{label}.log"
        self.report["logs"].append(log.name)
        with log.open("xb",buffering=0) as f:
            p=None
            try:
                self.host.check_cancel()
                p=self.host.launch([self.binary,"--cfg",cfg,"--bind",target,"--resources",self.lab/"resources"],self.lab,f,keep_stdin=True)
                self.proc=p; self.log=log; self.port=port
                until=time.monotonic()+12
                while p.poll() is None and not self.host.owns_listener(p.pid,port) and time.monotonic()<until:
                    self.host.check_cancel()
                    if log.stat().st_size>self.host.MAX_LOG: raise FixtureBlocked("fixture log exceeded cap")
                    time.sleep(.1)
                self.live()
                self.report["phases"].append({"process":label,"pid":p.pid,"loopback_owned":True})
                yield
            finally:
                self.host.stop_owned(p)
                if p is not None and p.stdin is not None: p.stdin.close()
                self.proc=None
    def live(self):
        self.host.check_cancel()
        if self.proc is None or self.proc.poll() is not None:
            raise FixtureBlocked("owned fixture process ended before witness")
        if self.log.stat().st_size>self.host.MAX_LOG:
            raise FixtureBlocked("fixture log exceeded cap")
        if not self.host.owns_listener(self.proc.pid,self.port):
            raise FixtureBlocked("owned fixture loopback listener missing")
    def marker(self, name, expected=None, timeout=MAX_WAIT, sample=None):
        until=time.monotonic()+timeout
        start=time.monotonic()
        while time.monotonic()<until:
            self.live_fast()
            if sample: sample()
            for phase in ("blocked","failed",name):
                p=self.resource/f"{phase}.txt"
                if not p.is_file(): continue
                if p.stat().st_size>256: raise FixtureBlocked("unexpected fixture marker size")
                value=p.read_text(encoding="utf-8")
                prefix=self.nonce+"|"
                if not value.startswith(prefix): continue # incomplete or specifically stale
                result=value[len(prefix):]
                if phase=="blocked": raise FixtureBlocked(result)
                if phase=="failed": raise FixtureMismatch(result)
                if result!=expected: continue
                self.live()
                self.report["phases"].append({"marker":name,"observed":result,"elapsed_ms":round((time.monotonic()-start)*1000)})
                return result
            time.sleep(.05)
        raise FixtureBlocked("fixture witness timed out: "+name)
    def live_fast(self):
        self.host.check_cancel()
        if self.proc is None or self.proc.poll() is not None:
            raise FixtureBlocked("owned fixture process ended before witness")
        if self.log.stat().st_size>self.host.MAX_LOG:
            raise FixtureBlocked("fixture log exceeded cap")
    def force_crash(self):
        self.live()
        p=self.proc
        start=time.monotonic()
        p.kill() # only the exact private server Popen; explicit abrupt termination (not graceful quit).
        rc=p.wait(timeout=5)
        self.report["phases"].append({"forced_process_exit":True,"pid":p.pid,"exit_code":rc,"elapsed_ms":round((time.monotonic()-start)*1000)})
    def gate(self,name):
        self.live()
        write_new(self.resource/f"{name}.txt",self.nonce)
    def command(self,script_command):
        # Commands are fixed in this module, never received from the user or network.
        if script_command not in ("qa_first","qa_second"): raise FixtureBlocked("invalid fixture console command")
        self.live()
        self.proc.stdin.write((script_command+"\n").encode("ascii"))
        self.proc.stdin.flush()
    def read_db(self,query):
        if not self.db.is_file(): raise FixtureBlocked("owned fixture database missing")
        # SQLite uses this known file only. Read-only independent connection; no production DB.
        with closing(sqlite3.connect(self.db.resolve().as_uri()+"?mode=ro",uri=True,timeout=1)) as conn:
            return conn.execute(query).fetchall()
    def expect_db(self,query,expected,key):
        observed=self.read_db(query)
        self.report["phases"].append({"readback":key,"observed":observed})
        if observed!=expected: raise FixtureMismatch("database readback differs: "+key)

def backup_owned_db(source, target, host, *, replace_existing=False):
    """SQLite online backup/restore in the already created, single-use lab directory."""
    if source.parent != target.parent or source == target or source.is_symlink() or target.is_symlink():
        raise FixtureBlocked("backup/restore must use distinct owned lab databases")
    if not source.is_file() or (target.exists() and not replace_existing):
        raise FixtureBlocked("disposable backup/restore path precondition failed")
    start=time.monotonic()
    def progress(status,remaining,total):
        host.check_cancel()
        if time.monotonic()-start>10: raise FixtureBlocked("SQLite backup deadline exceeded")
    with closing(sqlite3.connect(source.resolve().as_uri()+"?mode=ro",uri=True,timeout=1)) as src:
        with closing(sqlite3.connect(target,timeout=1)) as dst:
            src.backup(dst,pages=16,progress=progress,sleep=.025)
            if dst.execute("PRAGMA integrity_check").fetchall()!=[("ok",)]:
                raise FixtureMismatch("backup/restore integrity check failed")

def run_d04(lab):
    with lab.start(D04_A,"a"):
        lab.marker("pending","uncommitted")
        lab.expect_db("SELECT v FROM qa_data ORDER BY id",[(10,),(20,)],"committed_snapshot")
        lab.force_crash()
    # Do not touch/recreate the database or open it before relaunch.
    with lab.start(D04_B,"b"):
        lab.marker("done","recovered_and_committed")
        lab.expect_db("SELECT v FROM qa_data ORDER BY id",[(12,),(22,)],"after_reopen")
        lab.expect_db("PRAGMA integrity_check",[("ok",)],"integrity")
        backup=lab.lab/"qa-backup.sqlite"
        original=lab.db
        backup_owned_db(original,backup,lab.host)
        lab.report["phases"].append({"backup_created":True,"source_running":True})
    # A distinct disposable restore target starts with deliberately different data.
    restored=lab.lab/"qa-restored.sqlite"
    with closing(sqlite3.connect(restored,timeout=1)) as c:
        c.execute("CREATE TABLE qa_data(id INTEGER PRIMARY KEY,v INTEGER NOT NULL)")
        c.executemany("INSERT INTO qa_data VALUES (?,?)",[(1,-1),(2,-2)])
        c.execute("CREATE TABLE restore_only_sentinel(v INTEGER)")
        c.commit()
    backup_owned_db(backup,restored,lab.host,replace_existing=True)
    lab.db=restored
    with lab.start(D04_C,"restore"):
        lab.marker("restore_done","restored_database_opened")
        lab.expect_db("SELECT id,v FROM qa_data ORDER BY id",[(1,12),(2,22)],"restored_snapshot")
        lab.expect_db("SELECT COUNT(*) FROM sqlite_master WHERE name='restore_only_sentinel'",[(0,)],"old_restore_target_replaced")
        lab.expect_db("PRAGMA integrity_check",[("ok",)],"restored_integrity")
    lab.db=original
    lab.expect_db("SELECT id,v FROM qa_data ORDER BY id",[(1,12),(2,22)],"original_untouched_by_restore")
def run_d06(lab):
    with lab.start(D06,"migration"):
        lab.marker("done","rollback_then_one_migration")
        lab.expect_db("SELECT id,v,state FROM qa_account ORDER BY id",[(1,10,"active"),(2,20,"active")],"account_rows")
        lab.expect_db("SELECT COUNT(*) FROM qa_account",[(2,)],"account_count")
        lab.expect_db("SELECT v FROM qa_schema",[(2,)],"schema_version")
        lab.expect_db("SELECT v FROM qa_witness",[(77,)],"unrelated_table")
        lab.expect_db("PRAGMA table_info(qa_witness)",[(0,"v","INTEGER",1,None,0)],"unrelated_schema")
        lab.expect_db("SELECT v FROM qa_audit",[(2,)],"one_apply")
        lab.expect_db("PRAGMA integrity_check",[("ok",)],"integrity")
class Heartbeat:
    """Only count consecutive resource-generated ticks, not missing host samples."""
    def __init__(self, nonce):
        self.nonce=nonce
        self.last=None
        self.gaps=[]
        self.ambiguous_long_gaps=[]
    def consume(self,text):
        m=re.fullmatch(re.escape(self.nonce)+r"\|(\d{1,8}),(-?\d{1,11})",text)
        if not m:return
        seq,tick=map(int,m.groups())
        if self.last:
            old,at=self.last
            if seq<=old:return
            delta=(tick-at)&0xffffffff
            if seq==old+1 and delta<60000:
                self.gaps.append(delta)
            elif delta>2000:
                self.ambiguous_long_gaps.append(delta)
        self.last=(seq,tick)
    def sample(self,lab):
        p=lab.resource/"heartbeat.txt"
        if p.is_file() and p.stat().st_size<=256:
            self.consume(p.read_text(encoding="utf-8"))
    def baseline(self,lab):
        until=time.monotonic()+3
        while time.monotonic()<until:
            self.sample(lab)
            if len(self.gaps)>=2 and max(self.gaps[-2:])<=500:return
            lab.live_fast();time.sleep(.025)
        raise FixtureBlocked("healthy resource heartbeat baseline unavailable")
    def measure_after(self,lab,start):
        until=time.monotonic()+1
        while time.monotonic()<until:
            self.sample(lab)
            if len(self.gaps)>start:return
            lab.live_fast();time.sleep(.025)
        raise FixtureBlocked("consecutive resource heartbeat witness unavailable")
def run_d07(lab):
    with lab.start(D07,"contention"):
        lab.marker("seeded","ready")
        lab.expect_db("SELECT v FROM qa_data ORDER BY id",[(10,),(20,)],"baseline")
        heartbeat=Heartbeat(lab.nonce)
        heartbeat.baseline(lab)
        lab.report["phases"].append({"healthy_heartbeat_gaps_ms":heartbeat.gaps[-2:]})
        hb_start=len(heartbeat.gaps)
        ambiguous_start=len(heartbeat.ambiguous_long_gaps)
        with closing(sqlite3.connect(lab.db.resolve().as_uri()+"?mode=rw",uri=True,timeout=1)) as lock:
            lock.execute("BEGIN IMMEDIATE") # hold an actual write lock in the private fixture database
            try:
                lab.gate("start_locked")
                lab.marker("conflict","locked",timeout=12,sample=lambda:heartbeat.sample(lab))
                lab.expect_db("SELECT v FROM qa_data ORDER BY id",[(10,),(20,)],"while_locked")
            finally:
                lock.rollback()
        # A positive lock recovery is insufficient; verify scheduler heartbeat across the contention.
        heartbeat.measure_after(lab,hb_start)
        # Sample once more until the next resource tick to avoid using only the pre-lock interval.
        until=time.monotonic()+.4
        while time.monotonic()<until:
            heartbeat.sample(lab); lab.live_fast(); time.sleep(.025)
        gap=max(heartbeat.gaps[hb_start:])
        ambiguous=heartbeat.ambiguous_long_gaps[ambiguous_start:]
        lab.report["phases"].append({"resource_heartbeat_max_gap_ms":gap,"unverified_long_sample_gaps_ms":ambiguous,"fixture_threshold_ms":2000,"sample_interval_ms":100,
                                       "consecutive_gap_count":len(heartbeat.gaps)-hb_start})
        lab.gate("start_retry")
        lab.marker("done","lock_recovered")
        lab.expect_db("SELECT v FROM qa_data ORDER BY id",[(12,),(22,)],"retry_committed")
        lab.expect_db("PRAGMA integrity_check",[("ok",)],"integrity")
        if gap>2000:
            raise FixtureMismatch("resource heartbeat stalled >2s under SQLite lock despite successful rollback/retry")
        if ambiguous:
            raise FixtureBlocked("missed heartbeat samples could hide a stall; retry required")
def run_r09(lab):
    # Confirm that the first generation's console handler actually ran before crash.
    with lab.start(R09_A,"first"):
        lab.marker("ready","first_process")
        lab.command("qa_first")
        lab.marker("old_command","first_process")
        lab.force_crash()
    # Preserve its witness, and require no new marker after the stale command attempt.
    old=lab.resource/"old_command.txt"
    old.rename(lab.resource/"old_command_first.txt")
    with lab.start(R09_B,"second"):
        lab.marker("ready2","second_process")
        lab.command("qa_first")
        lab.command("qa_second")
        lab.marker("new_command","second_process")
        lab.expect_db("SELECT v FROM qa_state",[(2,)],"new_generation")
        if old.exists(): raise FixtureMismatch("previous generation command remained registered")
        if not re.search(r"^.*unknown command: qa_first\s*$",lab.host.logtext(lab.log),re.M):
            raise FixtureBlocked("old console command rejection log witness unavailable")
        lab.report["phases"].append({"old_console_command_registered":False,"rejection_logged":True})
def run_h03(lab):
    sentinel=lab.lab/"owned-http-sentinel.txt"
    write_new(sentinel,"owned-file-fixture")
    counts={}
    guard=threading.Lock()
    class Handler(BaseHTTPRequestHandler):
        def log_message(self,*args): pass
        def do_GET(self):
            with guard:
                counts[self.path]=counts.get(self.path,0)+1
                n=counts[self.path]
            routes={"/redirect":"/landed","/loop":"/loop","/file":sentinel.resolve().as_uri()}
            status=200
            body=b"owned-http-fixture"
            if self.path in routes and n<=15:
                status=302; body=b""
            elif self.path not in ("/direct","/landed"):
                status=429; body=b""
            self.send_response(status)
            if status==302:self.send_header("Location",routes[self.path])
            self.send_header("Content-Length",str(len(body)))
            self.end_headers()
            if body:self.wfile.write(body)
    with ThreadingHTTPServer(("127.0.0.1",0),Handler) as httpd:
        httpd.daemon_threads=True
        thread=threading.Thread(target=httpd.serve_forever,daemon=True)
        thread.start()
        try:
            with lab.start(H03,"redirect",{"%BASE%":f"http://127.0.0.1:{httpd.server_port}"}):
                lab.marker("done","http_redirect_and_budget",timeout=35)
                with guard: observed=dict(counts)
                lab.report["phases"].append({"loopback_request_counts":observed})
                if observed!={"/direct":1,"/redirect":2,"/landed":1,"/file":1,"/loop":11}:
                    raise FixtureMismatch("independent loopback redirect witness differs")
        finally:
            httpd.shutdown()
            thread.join(timeout=3)

FIXTURES=dict(zip(CASE_IDS,(run_d04,run_d06,run_d07,run_h03,run_r09)))
def fixture_case(case_id, out, server_bin, host):
    if case_id not in FIXTURES:
        raise host.Blocked("no real fixture recipe for this case")
    lab=Lab(out,server_bin,host)
    try:
        FIXTURES[case_id](lab)
    except FixtureMismatch as e:
        lab.report.update(status="FAIL",reason=str(e))
    except (FixtureBlocked,sqlite3.Error,OSError) as e:
        lab.report.update(status="BLOCKED",reason=str(e))
    else:
        lab.report.update(status="PASS",reason="bounded real server fixture and independent readback; scope is not whole-case or visual certification")
        if case_id in COMPLETE_SERVER_CASES:
            lab.report.update(complete_server=True,reason="all narrow server-only catalog criteria observed in the disposable fixture; visual certification not applicable")
    return lab.report
