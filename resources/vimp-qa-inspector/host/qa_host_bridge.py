#!/usr/bin/env python3
"""Explicit, operator-started resource-local VI:MP Inspector host bridge.
No network listener. Only fixed manifest cases can reach the existing runner.
The resource sees bounded summary JSON; raw evidence stays outside its folder.
"""
from __future__ import annotations
import argparse
import json
import itertools
import os
from pathlib import Path
import re
import secrets
import stat
import time
import qa_host_runner as runner

HEX = re.compile(r"^[0-9a-f]{32}$")
STATUS = {"PASS", "FAIL", "BLOCKED", "INCONCLUSIVE", "ABORTED"}
LEASE_S = 12
START_WINDOW_S = 20
MAX_JOBS = 4096
MAX_CONTROL = 512


def unsafe(st):
    return stat.S_ISLNK(st.st_mode) or bool(getattr(st, "st_file_attributes", 0) & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400))


def private_dir(path):
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    st = path.lstat()
    if unsafe(st) or not stat.S_ISDIR(st.st_mode):
        raise runner.Blocked("bridge directory is not an ordinary directory")
    if os.name != "nt" and (st.st_uid != os.getuid() or st.st_mode & 0o022):
        raise runner.Blocked("bridge directory must be exclusively writable by operator")
    return path


def safe_read(path, limit=MAX_CONTROL):
    st = path.lstat()
    if unsafe(st) or not stat.S_ISREG(st.st_mode) or st.st_size > limit:
        raise runner.Blocked("invalid bridge control file")
    if os.name != "nt" and (st.st_uid != os.getuid() or st.st_mode & 0o022):
        raise runner.Blocked("bridge control file is not operator-owned")
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os,"O_NONBLOCK",0))
    try:
        got = os.fstat(fd)
        if not stat.S_ISREG(got.st_mode) or not os.path.samestat(st, got) or got.st_size > limit:
            raise runner.Blocked("control file changed during open")
        if os.name != "nt" and (got.st_uid != os.getuid() or got.st_mode & 0o022):
            raise runner.Blocked("bridge control file ownership changed")
        raw = os.read(fd, limit + 1)
        if len(raw) > limit:
            raise runner.Blocked("bridge control file too large")
        return raw, got.st_mtime
    finally:
        os.close(fd)


def strict_json(data):
    def unique(pairs):
        obj = {}
        for k, v in pairs:
            if k in obj:
                raise runner.Blocked("duplicate JSON key")
            obj[k] = v
        return obj
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique)


def atomic(path, data):
    # Exclusive random temp and replacement in same validated directory. Nothing from a request names this path.
    temp = path.parent / (".tmp-" + secrets.token_hex(16))
    with temp.open("xb") as f:
        f.write((json.dumps(data, ensure_ascii=True, separators=(",", ":")) + "\n").encode("ascii"))
    os.replace(temp, path)


class Bridge:
    def __init__(self, resource, results, args, dispatcher=runner.dispatch, clock=time.time):
        self.root = Path(resource).resolve(strict=True)
        self.resource = private_dir(self.root / "host_bridge_runtime")
        self.sessions = private_dir(self.resource / "sessions")
        self.session = secrets.token_hex(16)
        self.base = private_dir(self.sessions / self.session)
        self.requests = private_dir(self.base / "requests")
        self.reports = private_dir(self.base / "reports")
        self.claims = private_dir(self.base / "claims")
        self.results = Path(results).resolve()
        if self.results == self.root or self.root in self.results.parents:
            raise runner.Blocked("raw evidence must be outside the resource folder")
        private_dir(self.results)
        self.evidence = private_dir(self.results / self.session)
        self.args = args
        self.dispatcher = dispatcher
        self.clock = clock
        self.stopping = False
        self.last_lease = {}
        atomic(self.resource / "session.json", {"schema": 1, "session": self.session, "active": True})

    def current_session(self):
        try:
            raw, _ = safe_read(self.resource / "session.json")
            return strict_json(raw) == {"schema": 1, "session": self.session, "active": True}
        except (OSError, ValueError, runner.Blocked):
            return False

    def marker(self, nonce, suffix, max_age=None):
        try:
            body, stamp = safe_read(self.requests / (nonce + suffix))
            return body == nonce.encode("ascii") and (max_age is None or 0 <= self.clock() - stamp <= max_age)
        except (OSError, runner.Blocked):
            return False

    def lease_live(self, nonce):
        # SaveResourceFile overwrites a file in place. A reader can observe the
        # brief truncation window; a previously verified lease is valid only
        # until its original timestamp expires (never refreshed by bad data).
        try:
            raw, stamp = safe_read(self.requests / (nonce + ".lease"))
            if raw == nonce.encode("ascii"):
                if not 0 <= self.clock() - stamp <= LEASE_S:
                    return False
                self.last_lease[nonce] = stamp
                return True
        except (OSError,runner.Blocked):
            pass
        last=self.last_lease.get(nonce)
        return last is not None and 0 <= self.clock()-last <= LEASE_S

    def cancelled(self, nonce):
        return (self.stopping or not self.current_session() or self.marker(nonce,".cancel")
                or not self.lease_live(nonce))

    def report(self, nonce, case, status, complete_server=False):
        assert HEX.fullmatch(nonce) and case in runner.CASES and status in STATUS | {"RUNNING"}
        summary={"schema": 1, "session": self.session, "nonce": nonce,
                 "caseId": case, "headless_status": status, "visual_status": "NOT_RUN"}
        if complete_server:
            assert status=="PASS" and runner.CASES[case].get("complete_server") is True
            summary["complete_server"]=True
        atomic(self.reports / (nonce + ".json"), summary)

    def claim_one(self):
        if not self.current_session():
            self.stopping = True
            return False
        for directory in (self.resource, self.sessions, self.base, self.requests, self.reports, self.claims, self.evidence):
            private_dir(directory)
        entries = list(itertools.islice(self.requests.glob("*.ready"),MAX_JOBS+1))
        if len(entries) > MAX_JOBS:
            raise runner.Blocked("bridge session reached job quota; restart operator bridge")
        for ready in sorted(entries):
            nonce = ready.stem
            if not HEX.fullmatch(nonce) or not self.marker(nonce,".ready"):
                continue  # Wait for the ready marker itself to finish writing.
            claim = self.claims / nonce
            try:
                claim.mkdir(mode=0o700)  # Irrevocable unique claim; old session requests cannot replay.
            except FileExistsError:
                continue
            try:
                raw, _ = safe_read(self.requests / (nonce + ".json"))
                obj = strict_json(raw)
                if type(obj) is not dict or set(obj) != {"caseId", "nonce", "session"} or obj["nonce"] != nonce or obj["session"] != self.session:
                    raise runner.Blocked("request does not match exact schema/session")
                case = obj["caseId"]
                if not isinstance(case, str) or case not in runner.CASES:
                    raise runner.Blocked("case is not in trusted manifest")
                if not self.marker(nonce,".ready",START_WINDOW_S):
                    self.report(nonce,case,"BLOCKED"); return True
                if self.cancelled(nonce):
                    self.report(nonce,case,"ABORTED"); return True
                result = self.evidence / nonce
                if result.exists() or result.is_symlink():
                    self.report(nonce,case,"BLOCKED"); return True
                self.report(nonce,case,"RUNNING")
                run=argparse.Namespace(cmd="run",case=case,mode="auto",out=str(result),repo=self.args.repo,candidate_root=getattr(self.args,"candidate_root",None),
                                       server_bin=self.args.server_bin,bot_bin=self.args.bot_bin,scope_repo=getattr(self.args,"scope_repo",None),scope_server_sha256=getattr(self.args,"scope_server_sha256",None))
                previous=runner.CANCEL_CHECK
                runner.CANCEL_CHECK=lambda: self.cancelled(nonce)
                try:
                    rc=self.dispatcher(run)
                except KeyboardInterrupt:
                    # Explicit Ctrl+C, shutdown or lease cancellation; never publish PASS.
                    self.stopping = not self.cancelled(nonce)
                    rc=130
                except (OSError, runner.Blocked):
                    rc=2
                finally:
                    runner.CANCEL_CHECK=previous
                status = "BLOCKED";complete_server=False
                if self.cancelled(nonce) or rc==130:
                    status="ABORTED"
                else:
                    try:
                        raw_result,_=safe_read(result/"result.json",1024*1024)
                        r=strict_json(raw_result); outcome=r["headless_status"]
                        correct_rc={"PASS":0,"FAIL":1,"BLOCKED":2,"INCONCLUSIVE":2,"ABORTED":130}
                        complete=runner.verified_complete_server(case,r)
                        if (r["schema"]==runner.SCHEMA and r["case"]==case and r["run_id"]==nonce
                            and r["visual_status"]=="NOT_RUN" and outcome in STATUS and rc==correct_rc[outcome]
                            and r["status"]==("FAIL" if outcome=="FAIL" else "PASS" if complete else "INCONCLUSIVE")
                            and (r.get("complete_server") is True)==complete
                            and (not complete or r.get("visual_applicable") is False)):
                            status=outcome;complete_server=complete
                    except (OSError, KeyError, TypeError, ValueError, runner.Blocked):
                        pass
                self.report(nonce,case,status,complete_server)
                # dispatch consumes KeyboardInterrupt itself; a real Ctrl+C with live lease ends the operator bridge.
                if rc==130 and not self.cancelled(nonce):
                    self.stopping=True
                return True
            except (OSError, ValueError, TypeError, runner.Blocked):
                # No trusted case binding => do not emit a possibly forged result or start a process.
                return True
        return False

    def close(self):
        self.stopping = True
        if self.current_session():
            atomic(self.resource / "session.json", {"schema":1,"session":self.session,"active":False})


def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--results",required=True,help="private raw evidence directory outside inspector resource")
    p.add_argument("--repo");p.add_argument("--server-bin");p.add_argument("--bot-bin");p.add_argument("--candidate-root");p.add_argument("--scope-repo");p.add_argument("--scope-server-sha256")
    a=p.parse_args(argv);bridge=None
    try:
        bridge=Bridge(Path(__file__).resolve().parents[1],a.results,a)
        print("Inspector bridge active; Ctrl+C stops owned jobs. No network listener.",flush=True)
        while not bridge.stopping:
            bridge.claim_one()
            time.sleep(.25)
        return 0
    except KeyboardInterrupt:return 130
    except (OSError,runner.Blocked) as e:
        print(f"BLOCKED: {e}");return 2
    finally:
        if bridge:bridge.close()

if __name__=="__main__":raise SystemExit(main())
