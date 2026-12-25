from pathlib import Path
import unittest,tempfile,argparse,io,json
from contextlib import redirect_stdout
from unittest.mock import patch
import qa_host_runner as R
import qa_pause as P

class Pause(unittest.TestCase):
    def test_exact_result(self):
        self.assertEqual(P.parse_pause("pausecalc_test: 16 of 16 checks passed",0),"PASS")
        self.assertEqual(P.parse_pause("FAILED: short hitch\npausecalc_test: 15 of 16 checks passed",1),"FAIL")
        for log,rc in [("pausecalc_test: 16 of 16 checks passed",1),("pausecalc_test: 0 of 0 checks passed",0),("pausecalc_test: 15 of 16 checks passed",0)]:
            self.assertEqual(P.parse_pause(log,rc),"INCONCLUSIVE")
    def test_pins_before_execution(self):
        with patch.object(P.subprocess,"check_output",return_value=b"bad\n"):
            with self.assertRaises(R.Blocked):P.pinned_sources(".",R)
    def test_case_scope(self):
        self.assertEqual(R.CASES["R8"]["mode"],"cpp_pause")
        with tempfile.TemporaryDirectory() as d:
            out=Path(d)/"new";args=argparse.Namespace(cmd="run",case="R8",mode="auto",out=str(out),repo="not-used",server_bin=None,bot_bin=None)
            with patch.object(P,"pause_case",return_value={"status":"PASS","evidence":"test double"}),redirect_stdout(io.StringIO()):
                self.assertEqual(R.dispatch(args),0)
            result=json.loads((out/"result.json").read_text())
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
if __name__=="__main__":unittest.main()
