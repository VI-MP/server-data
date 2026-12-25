"""Ground item and hand-state route boundaries, mocked host process layer."""
import argparse,contextlib,io,json,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R

class Ground(unittest.TestCase):
    def test_ground_protocol_exact_shared_source(self):
        name="a_dropped_weapon_is_seen_by_all_and_taken_once_with_20_percent_loss"
        with tempfile.TemporaryDirectory() as d,contextlib.redirect_stdout(io.StringIO()):
            root=Path(d);calls=[]
            def run(argv,cwd,path,timeout):
                calls.append(argv)
                return 0,f"running 1 test\ntest {name} ... ok\ntest result: ok. 1 passed; 0 failed; 0 ignored;",.05
            with patch.object(R,"repo_meta",return_value=(root,{})),patch.object(R.shutil,"which",return_value="cargo-double"),patch.object(R,"controlled_run",side_effect=run):
                for suffix in ("PICKUP","DROP"):
                    id="QA.INTERACTION.WEAPON."+suffix
                    self.assertEqual(R.CASES[id]["checks"],[{"target":"server-sim","name":name}])
                    out=root/suffix
                    self.assertEqual(R.dispatch(argparse.Namespace(cmd="run",case=id,mode="auto",out=str(out),repo=str(root))),0)
                    result=json.loads((out/"result.json").read_text())
                    self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
                self.assertEqual(len(calls),2)
                for argv in calls:self.assertEqual(argv[-3:],[name,"--","--exact"])
    def test_holster_socket_only(self):
        id="QA.INTERACTION.WEAPON.HOLSTER"
        self.assertEqual(R.CASES[id]["checks"],["rifle"])
        self.assertEqual(R.CASES[id]["mode"],"bot_socket")
        with tempfile.TemporaryDirectory() as d,contextlib.redirect_stdout(io.StringIO()),patch.object(R,"socket_case",return_value={"status":"PASS"}) as socket:
            out=Path(d)/"out"
            self.assertEqual(R.dispatch(argparse.Namespace(cmd="run",case=id,mode="auto",out=str(out),server_bin="server",bot_bin="bot")),0)
            result=json.loads((out/"result.json").read_text())
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertEqual(socket.call_args.args[0]["checks"],["rifle"])
    def test_no_complete_routes(self):
        coverage=json.loads((Path(R.__file__).resolve().parents[1]/"html/coverage.json").read_text())
        for suffix in ("PICKUP","DROP","HOLSTER"):
            id="QA.INTERACTION.WEAPON."+suffix
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[id])
            self.assertNotIn("complete_server",R.CASES[id])
if __name__=="__main__":unittest.main()
