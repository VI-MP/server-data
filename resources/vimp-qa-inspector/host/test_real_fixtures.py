"""Boundary tests only. Actual server fixtures require a trusted explicit binary."""
import argparse
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import qa_host_runner as R
import qa_real_fixtures as F


class FixtureBoundary(unittest.TestCase):
    def test_catalog_consistency_and_partial_scope(self):
        root=Path(R.__file__).resolve().parents[1]
        coverage=json.loads((root/"html/coverage.json").read_text(encoding="utf-8"))
        ids={k for k,v in R.CASES.items() if v["mode"]=="real_fixture"}
        self.assertEqual(ids,set(F.FIXTURES))
        for k in ids:
            self.assertEqual(R.CASES[k]["checks"],[k])
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[k])
            self.assertIn("no visual certification",R.CASES[k]["result_scope"])

    def test_all_five_blocked_without_explicit_binary(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)/"new"
            a=argparse.Namespace(out=str(root),kind="real_fixture",start_at=None,repo=None,server_bin=None,bot_bin=None)
            with redirect_stdout(io.StringIO()):
                self.assertEqual(R.run_all(a),2)
            result=json.loads((root/"summary.json").read_text())
            self.assertEqual(result["counts"]["BLOCKED"],5)
            self.assertEqual(result["counts"]["PASS"],0)
            self.assertEqual(result["visual_status"],"NOT_RUN")

    def test_forced_mode_on_unrelated_case_never_launches(self):
        with tempfile.TemporaryDirectory() as d:
            args=argparse.Namespace(case="F2",cmd="run",out=str(Path(d)/"new"),repo=None,server_bin=None,bot_bin=None,mode="real_fixture")
            with patch.object(F,"fixture_case") as launch, redirect_stdout(io.StringIO()):
                self.assertEqual(R.dispatch(args),2)
                launch.assert_not_called()

    def test_heartbeat_reads_consecutive_not_stale_duplicate_or_skipped(self):
        beat=F.Heartbeat("nonce")
        for text in ("wrong|1,100","nonce|1,100","nonce|2,200","nonce|2,10000","nonce|1,900","nonce|3,5800"):
            beat.consume(text)
        self.assertEqual(beat.gaps,[100,5600])
        self.assertEqual(beat.ambiguous_long_gaps,[])
        beat.consume("nonce|10,10000") # skipped data => no fabricated consecutive stall
        self.assertEqual(beat.gaps,[100,5600])
        self.assertEqual(beat.ambiguous_long_gaps,[4200])

    def test_heartbeat_handles_tick_wrap(self):
        beat=F.Heartbeat("nonce")
        beat.consume("nonce|5,4294967246")
        beat.consume("nonce|6,50")
        self.assertEqual(beat.gaps,[100])

if __name__=="__main__":
    unittest.main()
