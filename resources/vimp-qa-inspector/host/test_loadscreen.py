"""Host dispatch boundaries, not embedded WebView or game certification."""
import argparse,contextlib,io,json,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R
import qa_loadscreen as Q

class Loadscreen(unittest.TestCase):
    def test_exact_lane_witness(self):
        calls=[]
        def run(argv,cwd,path,timeout):
            calls.append((argv,cwd,path,timeout))
            if path.name=="lua.log":return 0,"loadscreen_lifecycle: 17 checks ok",.1
            return 0,"loadscreen_dom: chromium layout/messages/fade ok",.1
        with tempfile.TemporaryDirectory() as d,patch.object(R,"controlled_run",side_effect=run),patch.object(Q.shutil,"which",return_value="installed"),contextlib.redirect_stdout(io.StringIO()):
            args=argparse.Namespace(cmd="run",case="QA.CLIENT.NUI.LOADSCREEN",out=str(Path(d)/"run"),repo=None,mode="auto",server_bin=None,bot_bin=None)
            self.assertEqual(R.dispatch(args),0)
            r=json.loads((Path(args.out)/"result.json").read_text())
            self.assertEqual((r["headless_status"],r["status"],r["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertNotIn("complete_server",r)
        self.assertEqual(len(calls),2)
        self.assertTrue(all(cwd==Q.RESOURCE and timeout<=45 for _,cwd,_,timeout in calls))
    def test_incomplete_evidence_never_passes(self):
        with tempfile.TemporaryDirectory() as d,patch.object(R,"controlled_run",return_value=(0,"unexpected",.1)),patch.object(Q.shutil,"which",return_value="installed"):
            self.assertEqual(Q.loadscreen_case(Path(d),R)["status"],"INCONCLUSIVE")
    def test_cancel(self):
        with tempfile.TemporaryDirectory() as d,patch.object(R,"CANCEL_CHECK",return_value=True),patch.object(R,"controlled_run") as run:
            with self.assertRaises(KeyboardInterrupt):Q.loadscreen_case(Path(d),R)
            run.assert_not_called()

if __name__=="__main__":unittest.main()
