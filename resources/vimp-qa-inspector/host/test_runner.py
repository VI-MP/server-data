import argparse,contextlib,io,json,os,sys,socket,subprocess,tempfile,unittest
from unittest.mock import patch
from pathlib import Path
import qa_host_runner as R

class Judge(unittest.TestCase):
    base="check: watching 2 lanes for 60 s\ncheck: PASS melee\ncheck: PASS shoot\ncheck: 2 of 2 lanes pass\n"
    def check(self,log=None,rc=0,elapsed=61):
        return R.parse_judge(log or self.base,rc,["melee","shoot"],elapsed)["status"]
    def test_success(self): self.assertEqual(self.check(),"PASS")
    def test_real_failure(self):
        self.assertEqual(self.check(self.base.replace("PASS melee","FAIL melee: missing node").replace("2 of 2","1 of 2"),1),"FAIL")
    def test_missing(self):
        self.assertEqual(self.check(self.base.replace("check: PASS melee\n","")),"INCONCLUSIVE")
    def test_duplicate(self):
        self.assertEqual(self.check(self.base+"check: PASS melee\n"),"INCONCLUSIVE")
    def test_unknown(self):
        self.assertEqual(self.check(self.base+"check: PASS aim\n"),"INCONCLUSIVE")
    def test_absent_watch(self):
        self.assertEqual(self.check(self.base.replace("check: watching 2 lanes for 60 s\n","")),"INCONCLUSIVE")
    def test_wrong_summary(self):
        self.assertEqual(self.check(self.base.replace("2 of 2","1 of 2")),"INCONCLUSIVE")
    def test_wrong_rc(self):self.assertEqual(self.check(rc=1),"INCONCLUSIVE")
    def test_too_short(self):self.assertEqual(self.check(elapsed=1),"INCONCLUSIVE")
    def test_error_even_with_pass(self):
        self.assertEqual(self.check(self.base+"check: the judge was refused: no\n"),"INCONCLUSIVE")
    def test_short_reported_watch(self):
        self.assertEqual(self.check(self.base.replace("60 s","1 s")),"INCONCLUSIVE")
    def test_bad_list_failclosed(self):
        for text,rc in [("walk\nwalk\n",0),("walk\n--host\n",0),("walk\n",1),("",0)]:
            with self.subTest(text=text,rc=rc):
                with self.assertRaises(R.Blocked): R.parse_lanes(text,rc)
    def test_lanes_valid(self):
        self.assertEqual(R.parse_lanes("walk\ncar\n",0),["walk","car"])
    def test_partners(self):
        self.assertEqual(R.close_partners(["melee"]),["melee","shoot"])
        self.assertEqual(R.close_partners(["duel","victim"]),["duel","victim"])
        self.assertEqual(R.close_partners(["gunner"]),["gunner","driveby"])

class Rust(unittest.TestCase):
    good="running 1 test\ntest tests::example ... ok\n\ntest result: ok. 1 passed; 0 failed; 0 ignored; 9 measured; 0 filtered out; finished in 1s\n"
    def test_pass(self):self.assertEqual(R.parse_rust(self.good,0,"tests::example")["status"],"PASS")
    def test_fail(self):self.assertEqual(R.parse_rust(self.good.replace(" ... ok"," ... FAILED").replace("result: ok. 1 passed; 0 failed","result: FAILED. 0 passed; 1 failed"),101,"tests::example")["status"],"FAIL")
    def test_zero(self):self.assertEqual(R.parse_rust("running 0 tests\ntest result: ok. 0 passed; 0 failed; 0 ignored;",0,"tests::example")["status"],"INCONCLUSIVE")
    def test_wrong_name(self):self.assertEqual(R.parse_rust(self.good,0,"tests::other")["status"],"INCONCLUSIVE")
    def test_wrong_rc(self):self.assertEqual(R.parse_rust(self.good,101,"tests::example")["status"],"INCONCLUSIVE")
    def test_duplicate(self):self.assertEqual(R.parse_rust(self.good*2,0,"tests::example")["status"],"INCONCLUSIVE")


class NewExactRecipes(unittest.TestCase):
    # These process doubles verify dispatch and result boundaries, never Rust behavior.
    targets = {
        "server-lib": ["-p","vimp-server","--lib"],
        "server-preflight": ["-p","vimp-server","--test","preflight"],
        "server-health": ["-p","vimp-server","--test","health_loopback"],
        "cli-bin": ["-p","vimp","--bin","vimp"],
    }
    ids = (
        "EXT.SRV.A06","EXT.SRV.A07","EXT.SRV.R02","EXT.SRV.R03","EXT.SRV.R04",
        "EXT.SRV.R05","EXT.SRV.R07","EXT.SRV.R10","EXT.SRV.E04","EXT.SRV.D01",
        "EXT.SRV.D02","EXT.SRV.D03","EXT.SRV.D05","EXT.SRV.H01","EXT.SRV.H02",
        "EXT.SRV.H04","EXT.SRV.O01","EXT.SRV.O04","EXT.DIST.U01","EXT.DIST.U02",
        "EXT.DIST.U03","EXT.DIST.U04","EXT.DIST.U05",
    )
    def test_catalog_mappings_and_partial_flags(self):
        root=Path(R.__file__).resolve().parents[1]
        coverage=json.loads((root/"html/coverage.json").read_text(encoding="utf-8"))
        lua=(root.parent/"vimp-qa/headless_cases.lua").read_text(encoding="utf-8")
        seen=set()
        for id in self.ids:
            c=R.CASES[id]
            self.assertEqual(c["mode"],"sim_tests")
            self.assertIn("no visual certification",c["result_scope"])
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[id])
            self.assertIn(f'["{id}"] = "sim_tests"',lua)
            for t in c["checks"]:
                self.assertIn(t["target"],self.targets)
                self.assertRegex(t["name"],r"^[a-z][a-z0-9_]*(?:::[a-z][a-z0-9_]*)*$")
                seen.add((t["target"],t["name"]))
        self.assertEqual(len(seen),61)
    def test_every_new_recipe_dispatches_exact_target_and_preserves_scope(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            calls=[]
            def run(argv,cwd,path,timeout):
                calls.append(argv)
                name=argv[-3]
                self.assertEqual(cwd,root)
                self.assertEqual(argv[:4],["cargo-double","test","--locked","--offline"])
                self.assertEqual(argv[-2:],["--","--exact"])
                self.assertGreater(timeout,0)
                return 0,f"running 1 test\ntest {name} ... ok\ntest result: ok. 1 passed; 0 failed; 0 ignored;",.1
            with patch.object(R,"repo_meta",return_value=(root,{"commit":"synthetic","dirty":False})),patch.object(R.shutil,"which",return_value="cargo-double"),patch.object(R,"controlled_run",side_effect=run),contextlib.redirect_stdout(io.StringIO()):
                for id in self.ids:
                    before=len(calls)
                    args=argparse.Namespace(cmd="run",case=id,out=str(root/id),repo=str(root),mode="auto",server_bin=None,bot_bin=None)
                    self.assertEqual(R.dispatch(args),0)
                    r=json.loads((root/id/"result.json").read_text())
                    self.assertEqual((r["headless_status"],r["status"],r["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
                    expected=[["cargo-double","test","--locked","--offline",*self.targets[t["target"]],t["name"],"--","--exact"] for t in R.CASES[id]["checks"]]
                    self.assertEqual(calls[before:],expected)
            self.assertEqual(len(calls),75)
    def test_removed_exact_test_is_inconclusive_even_with_exit_zero(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            with patch.object(R,"repo_meta",return_value=(root,{})),patch.object(R.shutil,"which",return_value="cargo-double"),patch.object(R,"controlled_run",return_value=(0,"running 0 tests\ntest result: ok. 0 passed; 0 failed; 0 ignored;",0.1)):
                r=R.simulator_case(R.CASES["EXT.SRV.E04"]["checks"],root,str(root))
                self.assertEqual(r["status"],"INCONCLUSIVE")
                self.assertTrue(all(x["status"]=="INCONCLUSIVE" for x in r["tests"]))

class RealRunnerFixture(unittest.TestCase):
    """TEST DOUBLES ONLY: runner integration, not VI:MP gameplay or socket-judge results."""
    def cli(self,*args,cwd=None,env=None):
        return subprocess.run([sys.executable,str(Path(R.__file__).resolve()),*args],cwd=cwd,env=env,capture_output=True,text=True,timeout=30)
    def write_program(self,root,name,body):
        p=root/name;p.write_text("#!"+sys.executable+"\n"+body,encoding="utf8");p.chmod(0o700);return p
    def test_minimal_child_env(self):
        os.environ["QA_TEST_SECRET_123"]="not-for-child"
        try:
            self.assertNotIn("QA_TEST_SECRET_123",R.child_env()); self.assertEqual(R.child_env()["CARGO_NET_OFFLINE"],"true")
        finally:del os.environ["QA_TEST_SECRET_123"]
    def test_catalog(self):
        self.assertEqual(len(R.CASES),152)
        self.assertEqual(len([x for x in R.CASES if x.startswith("NET-X")]),20)
        self.assertEqual(R.CASES["R6"]["mode"],"sim_tests")
        self.assertEqual(R.CASES["C2"]["checks"],["shoot"])
        self.assertEqual(self.cli("list","--json").returncode,0)
        self.assertEqual(json.loads(self.cli("plan","F2").stdout)["checks"],["gait"])
    def test_blocked_no_binaries_never_passes(self):
        with tempfile.TemporaryDirectory() as d:
            out=Path(d)/"new"
            p=self.cli("run","F1","--out",str(out))
            self.assertEqual(p.returncode,2,p.stderr)
            r=json.loads((out/"result.json").read_text());self.assertEqual((r["status"],r["visual_status"],r["headless_status"]),("INCONCLUSIVE","NOT_RUN","BLOCKED"))
            sentinel=(out/"result.json").read_bytes()
            p=self.cli("run","F1","--out",str(out))
            self.assertEqual(p.returncode,2);self.assertEqual((out/"result.json").read_bytes(),sentinel)
    @unittest.skipUnless(sys.platform.startswith("linux"),"Linux socket ownership witness")
    def test_listener_owner(self):
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
            s.bind(("127.0.0.1",0));self.assertTrue(R.owns_listener(os.getpid(),s.getsockname()[1]))
            self.assertFalse(R.owns_listener(os.getpid(),s.getsockname()[1]+1))
            with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as wild:
                wild.bind(("0.0.0.0",0));self.assertFalse(R.owns_listener(os.getpid(),wild.getsockname()[1]))
    @unittest.skipUnless(sys.platform.startswith("linux"),"POSIX test doubles; not Windows native QA")
    def test_socket_supervisor_real_udp_handshake_and_cleanup(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            server=self.write_program(root,"test-server",'''import socket,sys,os,pathlib
args=sys.argv[1:];host,port=args[args.index("--bind")+1].rsplit(":",1)
assert host=="127.0.0.1"
cfg=pathlib.Path(args[args.index("--cfg")+1]).read_text()
assert "set sv_master 0" in cfg and "set vimp_db off" in cfg
assert pathlib.Path(args[args.index("--resources")+1]).is_dir()
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.bind((host,int(port)))
pathlib.Path("fixture-pid").write_text(str(os.getpid()))
m,a=s.recvfrom(32);assert m==b"QA_TEST_DOUBLE";s.sendto(b"QA_TEST_DOUBLE_REPLY",a)
while True: s.recvfrom(32)
''')
            bot=self.write_program(root,"test-bot",'''import sys,socket
if sys.argv[1:]==["--list-lanes"]:print("turn");sys.exit(0)
args=sys.argv[1:];assert args[-1]=="--check" and args[args.index("--lanes")+1]=="turn"
host,port=args[args.index("--server")+1].rsplit(":",1);assert host=="127.0.0.1"
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.settimeout(2);s.sendto(b"QA_TEST_DOUBLE",(host,int(port)))
assert s.recvfrom(64)[0]==b"QA_TEST_DOUBLE_REPLY"
print("check: watching 1 lanes for 60 s")
print("check: PASS turn")
print("check: 1 of 1 lanes pass")
''')
            p=self.cli("run","F1","--out","new","--server-bin",str(server),"--bot-bin",str(bot),cwd=root)
            self.assertEqual(p.returncode,2,p.stdout+p.stderr)
            r=json.loads((root/"new/result.json").read_text())
            self.assertEqual(r["headless_status"],"INCONCLUSIVE",r)
            self.assertIn("before its declared observation interval",r["subchecks"][0]["reason"])
            pid=int((root/"new/loopback-lab/fixture-pid").read_text())
            self.assertFalse(Path(f"/proc/{pid}").exists(),"owned server survived cleanup")
    @unittest.skipUnless(sys.platform.startswith("linux"),"POSIX test doubles")
    def test_exact_cargo_cli_no_false_whole_case_pass(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);repo=root/"repo";repo.mkdir()
            (repo/"Cargo.toml").write_text("[workspace]\n")
            for name in ("server","proto","bot"):(repo/name).mkdir()
            cargo=self.write_program(root,"cargo",'''import sys
a=sys.argv[1:];assert a[:3]==["test","--locked","--offline"]
assert a[-2:]==["--","--exact"] and a[3:6]==["-p","vimp-proto","--lib"]
n=a[-3];print("running 1 test");print(f"test {n} ... ok");print("test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 12 filtered out;")
''')
            env=dict(os.environ,PATH=str(root)+os.pathsep+os.environ["PATH"])
            p=self.cli("run","Q2","--out","test-output","--repo",str(repo),cwd=root,env=env)
            self.assertEqual(p.returncode,0,p.stdout+p.stderr)
            result=json.loads((root/"test-output/result.json").read_text())
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertEqual(result["subchecks"][0]["tests"][0]["name"],"tests::a_round_trip_longer_than_the_wait_is_seen")

    def test_watch_valid_request_blocked_and_never_repeated(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);queue=root/"queue";queue.mkdir();results=root/"results"
            nonce="11abcdef22abcdef"
            req=queue/(nonce+".json")
            req.write_text(json.dumps({"caseId":"C2","nonce":nonce}))
            args=("watch","--queue",str(queue),"--results",str(results),"--once")
            p=self.cli(*args);self.assertEqual(p.returncode,0,p.stdout+p.stderr)
            result=results/nonce/"result.json"
            before=result.read_bytes(); self.assertEqual(json.loads(before)["headless_status"],"BLOCKED")
            self.assertTrue((queue/"claims"/nonce/"completed.json").is_file())
            req.write_text(json.dumps({"caseId":"F1","nonce":nonce}))
            p=self.cli(*args);self.assertEqual(p.returncode,0)
            self.assertEqual(result.read_bytes(),before)
    def test_watch_untrusted_fields_and_nonce_mismatch_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);q=root/"q";q.mkdir();results=root/"r"
            bad=[
                {"caseId":"F1","nonce":"1"*16,"server":"185.150.189.159:7791"},
                {"caseId":"F1","nonce":"wrong"},
                {"caseId":"NONE","nonce":"3"*16},
            ]
            for i,doc in enumerate(bad,1):
                nonce=str(i)*16;(q/(nonce+".json")).write_text(json.dumps(doc))
                p=self.cli("watch","--queue",str(q),"--results",str(results),"--once")
                self.assertEqual(p.returncode,0,p.stdout+p.stderr)
                self.assertTrue((q/"claims"/nonce/"rejected.json").is_file());self.assertFalse((results/nonce).exists())
    @unittest.skipUnless(sys.platform.startswith("linux"),"symlink fixture")
    def test_watch_rejects_symlink_and_duplicate_json_key(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);q=root/"q";q.mkdir();results=root/"r"
            nonce="a"*16;target=root/"unrelated";target.write_text(json.dumps({"caseId":"C2","nonce":nonce}))
            (q/(nonce+".json")).symlink_to(target)
            args=("watch","--queue",str(q),"--results",str(results),"--once")
            p=self.cli(*args);self.assertEqual(p.returncode,0,p.stdout+p.stderr)
            self.assertTrue(target.is_file());self.assertTrue((q/"claims"/nonce/"rejected.json").is_file())
            nonce="b"*16
            (q/(nonce+".json")).write_text('{"caseId":"C2","caseId":"F1","nonce":"'+nonce+'"}')
            p=self.cli(*args);self.assertEqual(p.returncode,0,p.stdout+p.stderr)
            self.assertTrue((q/"claims"/nonce/"rejected.json").is_file());self.assertFalse((results/nonce).exists())

if __name__=="__main__":unittest.main(verbosity=2)
