"""Fixed-source runner boundary checks, not real engine or visual proof."""
import argparse,contextlib,io,json,tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R,qa_native_units as Q

class Units(unittest.TestCase):
    def test_verdict_hud(self):
        valid='\n'.join(['ok   check']*18+['gamehud_test: all passed'])
        self.assertEqual(Q.verdict(Q.HUD,valid,0),"PASS")
        self.assertEqual(Q.verdict(Q.HUD,valid,1),"INCONCLUSIVE")
        self.assertEqual(Q.verdict(Q.HUD,'ok   check\ngamehud_test: all passed',0),"INCONCLUSIVE")
        fail='\n'.join(['ok   check']*17+['FAIL bad','gamehud_test: 1 failed'])
        self.assertEqual(Q.verdict(Q.HUD,fail,1),"FAIL")
    def test_focus_witness(self):
        self.assertEqual(Q.verdict(Q.FOCUS,'focus_owners: 12 assertions ok',0),"PASS")
        self.assertEqual(Q.verdict(Q.FOCUS,'focus_owners: 12 assertions ok',1),"INCONCLUSIVE")
        with self.assertRaises(ValueError):Q.focus_source(b'no markers')
    def test_changed_reference_blocks(self):
        with patch.object(Q.subprocess,"check_output",return_value=b"invalid") as read:
            with self.assertRaises(R.Blocked):Q.read_sources(Path("."),["client/gamehud.h"],R)
            self.assertEqual(read.call_count,1)
    def test_digest_blocks(self):
        with patch.object(Q.subprocess,"check_output",side_effect=[Q.BLOBS['client/gamehud.h'][0].encode(),b"bad"]):
            with self.assertRaises(R.Blocked):Q.read_sources(Path("."),["client/gamehud.h"],R)
    def test_dispatch_no_visual(self):
        with tempfile.TemporaryDirectory() as d,patch.object(Q,"run",return_value={"status":"PASS","evidence":"exact-own-source-unit"}),contextlib.redirect_stdout(io.StringIO()):
            for case in (Q.HUD,Q.FOCUS):
                args=argparse.Namespace(cmd="run",case=case,out=str(Path(d)/case),repo="private",mode="auto",server_bin=None,bot_bin=None)
                self.assertEqual(R.dispatch(args),0)
                r=json.loads((Path(args.out)/"result.json").read_text())
                self.assertEqual((r["headless_status"],r["status"],r["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
                self.assertNotIn("complete_server",r)
    def test_manifest(self):
        self.assertEqual(R.CASES[Q.HUD]["mode"],"native_unit")
        self.assertEqual(R.CASES[Q.FOCUS]["mode"],"native_unit")
        self.assertEqual(R.CASES["QA.CLIENT.MAP.COMPOSITE"]["checks"],["props"])
if __name__=="__main__":unittest.main()
