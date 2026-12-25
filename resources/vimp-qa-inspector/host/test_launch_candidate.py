import tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as H
import qa_launch_candidate as C

class CandidateTests(unittest.TestCase):
    def test_manifest_matches_exact_candidates(self):
        self.assertEqual({k for k,v in H.CASES.items() if v["mode"]=="candidate_tests"},set(C.RECIPES))
    def test_missing_or_tampered_source_blocks_before_launch(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)
            with patch.object(H,"controlled_run") as run:
                with self.assertRaises(H.Blocked): C.case_run("EXT.DIST.L01",p,None,H)
                (p/"launch-v2-registry").mkdir()
                (p/"launch-v2-registry/registry.py").write_text("bad")
                with self.assertRaises(H.Blocked): C.case_run("EXT.DIST.L01",p,p,H)
                run.assert_not_called()
    def test_rejects_missing_or_contradictory_success(self):
        self.assertIsNone(C.parse_log("registry","OK",0))
        self.assertIsNone(C.parse_log("receiver",'{"tests":228,"passed":228,"failed":0,"failures":[],"accepted":28,"unique_receipts":27}',0))
        self.assertIsNone(C.parse_log("manager","ℹ tests 26\nℹ pass 26\nℹ fail 0\nℹ skipped 0",1))
if __name__=="__main__": unittest.main()
