import argparse, contextlib, io, json, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as runner
class Batch(unittest.TestCase):
    def test_all_catalog_entries_blocked_without_inputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/"new"
            a=argparse.Namespace(out=str(path),kind="all",start_at=None,repo=None,server_bin=None,bot_bin=None)
            with contextlib.redirect_stdout(io.StringIO()),patch.object(runner.qa_loadscreen,"loadscreen_case",side_effect=runner.Blocked("resource toolchain unavailable in fixture")):
                self.assertEqual(runner.run_all(a),2)
            s=json.loads((path/"summary.json").read_text())
            self.assertEqual(s["completed"],len(runner.CASES))
            self.assertEqual(s["counts"]["BLOCKED"],len(runner.CASES))
            self.assertEqual(s["counts"]["PASS"],0)
            self.assertEqual(s["visual_status"],"NOT_RUN")
            self.assertEqual({r["case"] for r in s["results"]},set(runner.CASES))
    def test_real_dispatch_pass_stays_visual_not_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            a=argparse.Namespace(out=str(Path(tmp)/"new"),kind="all",start_at=next(reversed(runner.CASES)),repo=None,server_bin=None,bot_bin=None)
            def fake_dispatch(d):
                p=Path(d.out);p.mkdir();(p/"result.json").write_text(json.dumps({"headless_status":"PASS","status":"INCONCLUSIVE"}));return 0
            with patch.object(runner,"dispatch",side_effect=fake_dispatch):self.assertEqual(runner.run_all(a),0)
            s=json.loads((Path(a.out)/"summary.json").read_text())
            self.assertEqual(s["counts"]["PASS"],1);self.assertEqual(s["results"][0]["status"],"INCONCLUSIVE")
    def test_cancel_checkpoint(self):
        with tempfile.TemporaryDirectory() as tmp:
            a=argparse.Namespace(out=str(Path(tmp)/"new"),kind="all",start_at=None,repo=None,server_bin=None,bot_bin=None)
            def abort(d):
                p=Path(d.out);p.mkdir();(p/"result.json").write_text(json.dumps({"headless_status":"ABORTED","status":"INCONCLUSIVE"}));return 130
            with patch.object(runner,"dispatch",side_effect=abort):self.assertEqual(runner.run_all(a),130)
            s=json.loads((Path(a.out)/"summary.json").read_text())
            self.assertEqual(s["completed"],1);self.assertEqual(s["counts"]["ABORTED"],1);self.assertIsNotNone(s["next_case"])
if __name__=="__main__":unittest.main()
