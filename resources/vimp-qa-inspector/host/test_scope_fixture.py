"""Mocks cover host dispatch/parse/ownership boundaries, never engine behavior."""
import argparse, contextlib, io, json, tempfile, unittest
from pathlib import Path
from unittest.mock import patch, Mock
import qa_host_runner as R
import qa_scope_fixture as S

def valid():
    return "\n".join(["WELCOME 1 2 3 4","ALL_GRANTED",*(f"WITNESS {p} {w} reverse=false samples=5" for p,w in S.PHASES.items()),"TERMINAL SCOPE PASS VISUAL_NOT_RUN VOICE_NOT_RUN",""])

class Scope(unittest.TestCase):
    def test_strict_witness(self):
        text=valid()
        self.assertEqual(S.assess(text,0)["membership_samples"],45)
        for invalid in (text.replace("WELCOME 1 2 3 4","WELCOME 1 2 2 4"),text.replace("ALL_GRANTED",""),text.replace("WITNESS watch [true, true, true] reverse=false samples=5\n",""),text.replace("reverse=false","reverse=true"),text+text,text.replace("VOICE_NOT_RUN","VOICE_PASS")):
            self.assertEqual(S.assess(invalid,0)["status"],"BLOCKED")
        self.assertEqual(S.assess(text,1)["status"],"BLOCKED")
        self.assertEqual(S.assess("BLOCKED: watch wanted [true, true, true], got [true, false, false], reverse=false\n",2)["status"],"FAIL")

    def test_missing_opt_in(self):
        with tempfile.TemporaryDirectory() as d,patch.object(R,"launch") as launch:
            with self.assertRaises(R.Blocked):S.fixture_case(Path(d),None,None,None,R)
            launch.assert_not_called()

    def test_stable_source_guard(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/"proto").mkdir();(p/"proto"/"Cargo.toml").touch()
            with patch.object(S.subprocess,"check_output",side_effect=[S.STABLE+"\n",str(p)+"\n",""]):
                self.assertEqual(S.stable_proto(p,R),p/"proto")
            with patch.object(S.subprocess,"check_output",return_value="wrong"):
                with self.assertRaises(R.Blocked):S.stable_proto(p,R)
            with patch.object(S.subprocess,"check_output",side_effect=[S.STABLE,str(p)," M proto/src/lib.rs"]):
                with self.assertRaises(R.Blocked):S.stable_proto(p,R)

    def test_digest_guard(self):
        with tempfile.TemporaryDirectory() as d,patch.object(R,"launch") as launch,patch.object(R,"executable",return_value=Path(d)/"server"),patch.object(R,"sha",return_value="a"*64):
            with self.assertRaises(R.Blocked):S.fixture_case(Path(d),"/fixed","/fixed","b"*64,R)
            launch.assert_not_called()

    def test_dispatch_never_promotes_visual(self):
        with tempfile.TemporaryDirectory() as d,patch.object(S,"fixture_case",return_value={"status":"PASS","evidence":"real-loopback-scope"}) as fixed,contextlib.redirect_stdout(io.StringIO()):
            out=Path(d)/"result"
            args=argparse.Namespace(cmd="run",case=S.CASE_ID,mode="auto",out=str(out),server_bin="server",scope_repo="repo",scope_server_sha256="a"*64)
            self.assertEqual(R.dispatch(args),0)
            got=json.loads((out/"result.json").read_text())
            self.assertEqual((got["headless_status"],got["status"],got["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertNotIn("complete_server",got)
            self.assertEqual(fixed.call_args.args[1:4],("server","repo","a"*64))

    def test_cancel_before_dispatch(self):
        with tempfile.TemporaryDirectory() as d,patch.object(S,"fixture_case") as fixed,patch.object(R,"CANCEL_CHECK",return_value=True),contextlib.redirect_stdout(io.StringIO()):
            out=Path(d)/"result"
            args=argparse.Namespace(cmd="run",case=S.CASE_ID,mode="auto",out=str(out),server_bin="server")
            self.assertEqual(R.dispatch(args),130)
            self.assertEqual(json.loads((out/"result.json").read_text())["headless_status"],"ABORTED")
            fixed.assert_not_called()

    def test_cancel_terminates_both_owned_processes(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);proto=root/"proto";proto.mkdir()
            server=Mock(pid=100,stdin=Mock());server.poll.return_value=None
            probe=Mock(pid=101,stdin=None);probe.poll.return_value=None
            launched=[]
            def launch(*args,**kwargs):
                child=[server,probe][len(launched)];launched.append(child);return child
            def cancel():
                if len(launched)==2:raise KeyboardInterrupt
            with patch.object(R,"executable",return_value=root/"bin"),patch.object(R,"sha",return_value="a"*64),patch.object(S,"stable_proto",return_value=proto),patch.object(S.shutil,"which",return_value="cargo"),patch.object(R,"controlled_run",return_value=(0,"",0)),patch.object(R,"launch",side_effect=launch),patch.object(R,"owns_listener",return_value=True),patch.object(R,"ephemeral_port",return_value=55555),patch.object(R,"stop_owned") as stop,patch.object(R,"check_cancel",side_effect=cancel):
                with self.assertRaises(KeyboardInterrupt):S.fixture_case(root,"server","repo","a"*64,R)
                self.assertEqual([c.args[0] for c in stop.call_args_list],[probe,server])
                self.assertEqual(len(launched),2)

    def test_registry(self):
        self.assertEqual(R.CASES[S.CASE_ID]["mode"],"scope_fixture")
        self.assertNotIn("complete_server",R.CASES[S.CASE_ID])
        coverage=json.loads((S.HERE.parent/"html/coverage.json").read_text())
        self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[S.CASE_ID])
        self.assertIn('"scope_fixture"',(S.HERE.parent.parent/"vimp-qa/headless_cases.lua").read_text())
        self.assertIn("c.mode~='scope_fixture'",(S.HERE.parent/"host_bridge_server.lua").read_text())
if __name__=="__main__":unittest.main()
