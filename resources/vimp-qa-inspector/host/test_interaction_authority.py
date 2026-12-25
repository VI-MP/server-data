import argparse,contextlib,io,json,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R

class Authority(unittest.TestCase):
    def test_npc_only_exact_dispatch(self):
        id="QA.INTERACTION.AUTHORITY"
        case=R.CASES[id]
        expected=["npc_handover_preserves_entity_when_owner_releases","npc_silent_handover_removes_when_no_one_reports"]
        self.assertEqual(case["mode"],"sim_tests")
        self.assertEqual(case["checks"],[{"target":"server-sim","name":name} for name in expected])
        self.assertIn("Script prop ownership transfer",case["scope"])
        with tempfile.TemporaryDirectory() as d,contextlib.redirect_stdout(io.StringIO()):
            root=Path(d);out=root/"out";calls=[]
            def run(argv,cwd,path,timeout):
                name=argv[-3];calls.append(name)
                self.assertEqual(argv[4:8],["-p","vimp-server","--test","sim"])
                return 0,f"running 1 test\ntest {name} ... ok\ntest result: ok. 1 passed; 0 failed; 0 ignored;",.05
            with patch.object(R,"repo_meta",return_value=(root,{})),patch.object(R.shutil,"which",return_value="cargo-double"),patch.object(R,"controlled_run",side_effect=run):
                args=argparse.Namespace(cmd="run",case=id,mode="auto",out=str(out),repo=str(root))
                self.assertEqual(R.dispatch(args),0)
            result=json.loads((out/"result.json").read_text())
            self.assertEqual(calls,expected)
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
        coverage=json.loads((Path(R.__file__).resolve().parents[1]/"html/coverage.json").read_text())
        self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[id])

if __name__=="__main__":unittest.main()
