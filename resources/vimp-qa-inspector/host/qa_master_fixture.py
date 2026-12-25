"""M01: real Stable sender, loopback-only independent masterlist recipient fixture."""
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json, secrets, threading, time
from urllib.request import ProxyHandler, build_opener

STABLE_SHA = "356d6a639c071fa8381d2cf28297e85488378c21b9b4a8d4fdaa1bf81f7af092"
BOT_SHA = "bccdab6bd551890570f19ac97c2c1ed14f9a58420c1b27e492a9bdaff07ed621"
CASE_ID = "EXT.DIST.M01"
FIELDS = {"name","port","players","max_players","version","locked"}

@contextmanager
def receiver():
    key=secrets.token_hex(16)
    entries=[]; lock=threading.Lock(); ttl=4
    class Handler(BaseHTTPRequestHandler):
        def log_message(self,*args): pass
        def reply(self,status,obj):
            b=json.dumps(obj,separators=(",",":")).encode()
            self.send_response(status);self.send_header("Content-Length",str(len(b)));self.end_headers()
            self.wfile.write(b)
        def do_POST(self):
            if self.path != "/heartbeat/"+key: self.reply(403,{"ok":False});return
            try:
                length=int(self.headers.get("Content-Length","0"))
                if not 0 < length <= 1024: raise ValueError()
                obj=json.loads(self.rfile.read(length))
                if set(obj)!=FIELDS: raise ValueError()
            except (ValueError,TypeError):
                self.reply(400,{"ok":False});return
            with lock:
                entries.append((time.monotonic(),obj))
            self.reply(200,{"ok":True,"verified":True,"ttl":ttl})
        def do_GET(self):
            if self.path != "/servers": self.reply(404,{});return
            with lock:
                current=entries[-1] if entries else None
                listed=[current[1]] if current and time.monotonic()-current[0]<ttl else []
            self.reply(200,{"servers":listed})
    with ThreadingHTTPServer(("127.0.0.1",0),Handler) as srv:
        srv.daemon_threads=True
        thread=threading.Thread(target=srv.serve_forever,daemon=True);thread.start()
        base=f"http://127.0.0.1:{srv.server_port}"
        opener=build_opener(ProxyHandler({}))
        def query():
            with opener.open(base+"/servers",timeout=2) as r:
                return json.loads(r.read(2048))["servers"]
        def snapshot():
            with lock:return list(entries)
        try:yield base+"/heartbeat/"+key,query,snapshot
        finally:srv.shutdown();thread.join(timeout=3)

def fixture_case(out,server_bin,bot_bin,host):
    server=host.executable(server_bin);bot=host.executable(bot_bin)
    # Unsafe to send sv_master=1 on another binary: a build that ignores the
    # verified sv_masterUrl override might call the public default. Fail closed.
    if host.sha(server)!=STABLE_SHA or host.sha(bot)!=BOT_SHA:
        raise host.Blocked("M01 requires exact audited Stable 0.3.9 sender and bot binary digests")
    lab=out/"master-lab";lab.mkdir();(lab/"resources").mkdir()
    port=host.ephemeral_port();target=f"127.0.0.1:{port}"
    phases=[]; proc=None; actors=None
    report={"evidence":"real-loopback-masterlist","server_sha256":STABLE_SHA,"bot_sha256":BOT_SHA,"phases":phases}
    def need(ok,why):
        if not ok: raise AssertionError(why)
    def wait_until(fn,seconds):
        deadline=time.monotonic()+seconds
        while time.monotonic()<deadline:
            host.check_cancel()
            if proc is not None and proc.poll() is not None: raise host.Blocked("owned sender exited")
            if fn(): return True
            time.sleep(.075)
        return False
    def config(url,enabled):
        need(url.startswith("http://127.0.0.1:") and target.startswith("127.0.0.1:"),"loopback required")
        cfg=lab/"server.cfg"
        cfg.write_text(f'endpoint_add_udp "{target}"\nset sv_hostname "QA private roster"\nset sv_maxclients 4\nset sv_master {int(enabled)}\nset sv_masterUrl "{url}"\nset vimp_db off\nset vimp_autoreload 0\nset vimp_resources ./resources\n',encoding="utf-8")
        return cfg
    with receiver() as (url,query,snapshot):
        try:
            with (out/"sender-disabled.log").open("xb",buffering=0) as f:
                proc=host.launch([server,"--cfg",config(url,False),"--bind",target,"--resources",lab/"resources"],lab,f,keep_stdin=True)
                need(wait_until(lambda:host.owns_listener(proc.pid,port),12),"disabled sender loopback listener absent")
                need(wait_until(lambda:"masterlist: off" in host.logtext(out/"sender-disabled.log"),3),"off startup log absent")
                end=time.monotonic()+1
                while time.monotonic()<end:
                    host.check_cancel();need(not snapshot(),"disabled sender posted heartbeat");time.sleep(.075)
                need(query()==[],"disabled sender listed")
                phases.append({"disabled_no_heartbeat":True,"loopback_listener":True})
                host.stop_owned(proc);proc=None
            with (out/"sender-private.log").open("xb",buffering=0) as f, (out/"bots.log").open("xb",buffering=0) as bf:
                proc=host.launch([server,"--cfg",config(url,True),"--bind",target,"--resources",lab/"resources"],lab,f,keep_stdin=True)
                need(wait_until(lambda:host.owns_listener(proc.pid,port),12),"private sender listener absent")
                need(wait_until(lambda:len(snapshot())>=1,12),"private heartbeat missing")
                expected={"name":"QA private roster","port":port,"players":0,"max_players":4,"version":"0.3.9","locked":False}
                need(snapshot()[0][1]==expected,"initial heartbeat metadata mismatch")
                need(query()==[expected],"initial private query mismatch")
                phases.append({"heartbeat":expected,"query_matches":True})
                # Synthetic roster generated by the audited real bot executable.
                actors=host.launch([bot,"--server",target,"--count","2","--names","qa-roster-a,qa-roster-b","--seconds","25"],lab,bf)
                need(wait_until(lambda:len(snapshot())>=2,21),"updated private heartbeat missing")
                expected={**expected,"players":2}
                need(snapshot()[-1][1]==expected,"updated synthetic roster mismatch")
                need(query()==[expected],"updated private query mismatch")
                need(actors.poll() is None,"synthetic roster exited before witness")
                phases.append({"heartbeat":expected,"query_matches":True,"synthetic_roster_count":2})
                need("masterlist: publishing to "+url in host.logtext(out/"sender-private.log"),"private URL not confirmed in startup log")
                need("upnp:" not in host.logtext(out/"sender-private.log").lower(),"UPnP unexpectedly active")
                host.stop_owned(actors);actors=None
                host.stop_owned(proc);proc=None
                count=len(snapshot())
                need(wait_until(lambda:query()==[],7),"fixture entry did not expire after shutdown")
                need(len(snapshot())==count,"unexpected post-shutdown heartbeat")
                phases.append({"shutdown_expired":True,"private_recipient_ttl_s":4,"public_endpoint_not_used":True})
        except AssertionError as e:
            return dict(report,status="FAIL",reason=str(e))
        finally:
            host.stop_owned(actors);host.stop_owned(proc)
    return dict(report,status="PASS",reason="real sender metadata and lifecycle observed on key-bearing private recipient fixture; actual production recipient/launcher query remains untested")
