from pathlib import Path
import unittest,tempfile,argparse,io,json
from contextlib import redirect_stdout
from unittest.mock import patch
import qa_host_runner as R
import qa_outfit as O

class Outfit(unittest.TestCase):
    def test_exact_result(self):
        ok="\n".join(["  ok   slot"]*126+["outfit_test: all passed"])
        bad="\n".join(["  ok   slot"]*125+["  FAIL slot","outfit_test: FAILED"])
        self.assertEqual(O.parse_outfit(ok,0),"PASS")
        self.assertEqual(O.parse_outfit(bad,1),"FAIL")
        self.assertEqual(O.parse_outfit("outfit_test: all passed",0),"INCONCLUSIVE")
        self.assertEqual(O.parse_outfit(ok,1),"INCONCLUSIVE")
    def test_pins_before_execution(self):
        with patch.object(O.subprocess,"check_output",return_value=b"bad\n"):
            with self.assertRaises(R.Blocked):O.pinned_sources(".",R)
    def test_case_scope_and_optional_server_witness(self):
        case="QA.EXT.TRAINER.OUTFIT.AUTHORITY"
        self.assertEqual(R.CASES[case]["mode"],"cpp_outfit")
        self.assertEqual(R.CASES[case]["sim_checks"],[{"target":"server-sim","name":"a_players_outfit_parts_reach_whoever_joins_later"}])
        with tempfile.TemporaryDirectory() as d:
            out=Path(d)/"new";args=argparse.Namespace(cmd="run",case=case,mode="auto",out=str(out),repo="not-used",server_bin=None,bot_bin=None)
            with patch.object(O,"outfit_case",return_value={"status":"PASS","evidence":"test double"}),redirect_stdout(io.StringIO()):
                self.assertEqual(R.dispatch(args),0)
            result=json.loads((out/"result.json").read_text())
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
if __name__=="__main__":unittest.main()
