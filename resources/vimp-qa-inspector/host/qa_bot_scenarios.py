"""Fixed upstream VI:MP bot scenarios against owned disposable local servers.
These are protocol actors and independent bot observers, never real-game rendering.
Only the exact bundled scenario names and output grammars below are accepted.
Reviewed source: 8ad6933f62c604020bf4eb75e937ad7e924cb946 bot/src/*test.rs.
"""
import re
import time

PINGS=(0,40,100,200)
# Success line grammars from the upstream scenario judges. Round failure rows
# have either "FAILED: reason" or the metric line followed by ": FAILED".
NUM=r"\d+"
FLOAT=r"\d+(?:\.\d+)?"
PATTERNS={
    "emote":rf"heard ({NUM}) ms after it began, when it began told to ({NUM}) ms; one who joined during another was told ({NUM}) ms after; its end reached both in ({NUM}) ms",
    "props":rf"3 props seen after ({NUM}) ms; one sliding at 5 m/s was ({FLOAT}) m behind at most and stopped in place; who came later had them ({NUM}) ms after the server's answer; one taken in the hand seen there after ({NUM}) ms, put down after ({NUM}) ms; a deleted one gone in ({NUM}) ms; the rest ({NUM}) ms after their player left",
    "objects":rf"a cone knocked away at 5 m/s was ({FLOAT}) m behind at most in the other game and at rest in its place after ({NUM}) ms; who came later had it ({NUM}) ms after the server's answer; another game's word meanwhile changed nothing",
    "tow":rf"the trailer was at most ({FLOAT}) m off its place behind the truck; one who touched it did not get it; the next driver had truck and trailer ({NUM}) ms after asking for the wheel",
    "ride":rf"from its poses the rider was up to ({FLOAT}) m off their place on the car; held on it, ({FLOAT}) m \(only while walking on it\); off it after ({NUM}) ms",
    "indoors":rf"seen in the room after ({NUM}) ms, by who came later too, and out after ({NUM}) ms",
    "fire":rf"seen burning after ({NUM}) ms, by who came later too, and out after ({NUM}) ms",
    "stun":rf"a third player saw them go down ({NUM}) ms after the shot, once for three shots, and lie for ({NUM}) ms",
    "blast":rf"a third player saw the car thrown ({NUM}) ms after the blast and its player ({NUM}) ms after it; both rest ({FLOAT}) m from where they are",
}
FIELDS={
    "emote":("heard_ms","clock_delta_ms","late_join_ms","ended_ms"),
    "props":("seen_ms","slide_error_m","late_join_ms","held_ms","put_down_ms","deleted_ms","owner_left_ms"),
    "objects":("max_error_m","rest_ms","late_join_ms"),
    "tow":("max_offset_m","handover_ms"),
    "ride":("pose_error_m","relative_error_m","off_ms"),
    "indoors":("in_ms","out_ms"),
    "fire":("burning_ms","out_ms"),
    "stun":("reaction_ms","down_ms"),
    "blast":("car_ms","player_ms","settle_error_m"),
}
# Each known successful judge runs a real multi-step sequence. Fast failure
# with complete four-round evidence is allowed; success cannot be instantaneous.
MIN_SECONDS={"emote":4,"props":2,"objects":2,"tow":4,"ride":2,"indoors":2,"fire":2,"stun":3,"blast":1.5}
SCENARIOS=frozenset(PATTERNS)

def plausible_success(scenario,p,m):
    # Compare integer checks exactly and allow half a displayed decimal unit
    # for Rust's rounded floating-point metrics. The upstream judge stays authoritative.
    if scenario=="emote":return m["heard_ms"]<300+2*p and m["clock_delta_ms"]<60 and m["ended_ms"]<300+2*p
    if scenario=="objects":return m["max_error_m"]<=1.0+0.0075*p+.05 and m["rest_ms"]<150+2*p
    if scenario=="tow":return m["max_offset_m"]<=1.005 and m["handover_ms"]<1500+3*p
    if scenario=="ride":return m["relative_error_m"]<=.305+p/1000.0
    if scenario=="indoors":return max(m["in_ms"],m["out_ms"])<500+2*p
    if scenario=="fire":return max(m["burning_ms"],m["out_ms"])<200+2*p
    if scenario=="stun":return m["reaction_ms"]<600+2*p and abs(m["down_ms"]-4000)<250
    if scenario=="blast":return m["car_ms"]<2*p+250 and m["player_ms"]<400+2*p and m["settle_error_m"]<=.105
    return True # props performs additional assertions without a single public scalar threshold.

def parse_scenario(scenario,log,rc,elapsed):
    if scenario not in SCENARIOS:
        return {"status":"INCONCLUSIVE","reason":"unknown fixed scenario"}
    rows={};summary=[];bad=False
    suffix=", at 20 m/s" if scenario in ("tow","ride") else ""
    prefix=re.compile(rf"{scenario}: ping\s+(\d+) ms({re.escape(suffix)}): (.+)")
    for line in log.splitlines():
        if not line.startswith(scenario+":"):continue
        if line==scenario+": ok": summary.append(0);continue
        m=re.fullmatch(rf"{scenario}: (\d+) rounds FAILED",line)
        if m:summary.append(int(m.group(1)));continue
        m=prefix.fullmatch(line)
        if not m:
            # Failed before metric production: tow/ride omit the speed text.
            m=re.fullmatch(rf"{scenario}: ping\s+(\d+) ms: (FAILED: .+)",line)
        if not m:bad=True;continue
        ping=int(m.group(1)); payload=m.group(m.lastindex)
        if ping not in PINGS or ping in rows:bad=True;continue
        if payload.startswith("FAILED: "):
            rows[ping]={"status":"FAIL","reason":payload[8:][:240]};continue
        failed=payload.endswith(": FAILED")
        body=payload[:-8] if failed else payload
        match=re.fullmatch(PATTERNS[scenario],body)
        if not match:bad=True;continue
        try:
            metrics={k:(float(v) if "." in v else int(v)) for k,v in zip(FIELDS[scenario],match.groups())}
            if len(metrics)!=len(FIELDS[scenario]) or any(v>1e7 for v in metrics.values()):bad=True;continue
        except (ValueError,OverflowError):bad=True;continue
        if not failed and not plausible_success(scenario,ping,metrics):
            bad=True
        rows[ping]={"status":"FAIL" if failed else "PASS","metrics":metrics}
    failures=sum(r["status"]=="FAIL" for r in rows.values())
    report={"scenario":scenario,"rounds":[dict(rows[p],ping_ms=p) for p in PINGS if p in rows]}
    if bad or tuple(sorted(rows))!=PINGS or summary!=[failures] or rc!=(1 if failures else 0):
        return dict(report,status="INCONCLUSIVE",reason="missing/duplicate/malformed round record, summary or exit mismatch")
    if not failures and elapsed+.25<MIN_SECONDS[scenario]:
        return dict(report,status="INCONCLUSIVE",reason="successful process ended before its scenario could execute")
    if failures==len(PINGS) and all(any(word in r.get("reason","").lower() for word in ("refused","welcome","connect","join")) for r in rows.values()):
        return dict(report,status="INCONCLUSIVE",reason="admission/initial capability failed for every actor")
    return dict(report,status="FAIL" if failures else "PASS",reason="real upstream scenario judge over owned loopback sockets; no native render certification")

def scenario_case(case,out,server_bin,bot_bin,host,timeout=150):
    checks=case.get("checks")
    if not isinstance(checks,list) or len(checks)!=1 or checks[0] not in SCENARIOS:
        raise host.Blocked("invalid fixed bot scenario")
    scenario=checks[0]
    server=host.executable(server_bin);bot=host.executable(bot_bin)
    result={"evidence":"real-bot-scenario","binaries":{"server_sha256":host.sha(server),"bot_sha256":host.sha(bot)}}
    lab=out/"scenario-lab"
    lab.mkdir();(lab/"resources").mkdir()
    port=host.ephemeral_port();target=f"127.0.0.1:{port}"
    cfg=lab/"server.cfg"
    cfg.write_text(f'endpoint_add_udp "{target}"\nset sv_master 0\nset sv_hostname "VI-MP disposable QA scenario"\nset sv_maxclients 24\nset vimp_db off\nset vimp_autoreload 0\nset vimp_resources ./resources\n',encoding="utf-8")
    server_log=out/"server.log";proc=None
    try:
        with server_log.open("xb",buffering=0) as f:
            host.check_cancel()
            proc=host.launch([server,"--cfg",cfg,"--bind",target,"--resources",lab/"resources"],lab,f,keep_stdin=True)
            until=time.monotonic()+12
            while proc.poll() is None and not host.owns_listener(proc.pid,port) and time.monotonic()<until:
                host.check_cancel()
                if server_log.stat().st_size>host.MAX_LOG:raise host.Blocked("owned server log exceeded limit")
                time.sleep(.1)
            if proc.poll() is not None or not host.owns_listener(proc.pid,port):raise host.Blocked("owned scenario server loopback listener not verified")
            result["server_pid"]=proc.pid
            host.check_cancel()
            rc,log,duration=host.controlled_run([bot,"--server",target,"--scenario",scenario],lab,out/"bot.log",timeout,proc,server_log)
            if proc.poll() is not None or not host.owns_listener(proc.pid,port):raise host.Blocked("scenario server ownership lost")
            host.check_cancel()
            result.update(parse_scenario(scenario,log,rc,duration))
            result.update(elapsed_s=round(duration,3),exit_code=rc,bot_log="bot.log",server_log="server.log")
            return result
    finally:
        host.stop_owned(proc)
        if proc is not None and proc.stdin is not None:proc.stdin.close()
