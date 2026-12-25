"""Parser and dispatch boundary tests (not evidence of actual bot execution)."""
import argparse
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import qa_host_runner as R
import qa_bot_scenarios as S

PAYLOAD={
 "emote":"heard 42 ms after it began, when it began told to 4 ms; one who joined during another was told 31 ms after; its end reached both in 70 ms",
 "props":"3 props seen after 12 ms; one sliding at 5 m/s was 0.8 m behind at most and stopped in place; who came later had them 55 ms after the server's answer; one taken in the hand seen there after 12 ms, put down after 30 ms; a deleted one gone in 22 ms; the rest 77 ms after their player left",
 "objects":"a cone knocked away at 5 m/s was 0.8 m behind at most in the other game and at rest in its place after 80 ms; who came later had it 11 ms after the server's answer; another game's word meanwhile changed nothing",
 "tow":"the trailer was at most 0.12 m off its place behind the truck; one who touched it did not get it; the next driver had truck and trailer 210 ms after asking for the wheel",
 "ride":"from its poses the rider was up to 0.6 m off their place on the car; held on it, 0.12 m (only while walking on it); off it after 22 ms",
 "indoors":"seen in the room after 41 ms, by who came later too, and out after 45 ms",
 "fire":"seen burning after 41 ms, by who came later too, and out after 45 ms",
 "stun":"a third player saw them go down 420 ms after the shot, once for three shots, and lie for 4001 ms",
 "blast":"a third player saw the car thrown 120 ms after the blast and its player 300 ms after it; both rest 0.02 m from where they are",
}
def valid_log(name):
    speed=", at 20 m/s" if name in ("tow","ride") else ""
    return "\n".join([f"{name}: ping {p:>3} ms{speed}: {PAYLOAD[name]}" for p in S.PINGS]+[name+": ok"])+"\n"

class Parse(unittest.TestCase):
    def test_every_upstream_shape(self):
        self.assertEqual(set(PAYLOAD),S.SCENARIOS)
        for n in PAYLOAD:
            with self.subTest(n=n):
                r=S.parse_scenario(n,valid_log(n),0,15)
                self.assertEqual(r["status"],"PASS")
                self.assertEqual([x["ping_ms"] for x in r["rounds"]],list(S.PINGS))
                self.assertEqual(set(r["rounds"][0]["metrics"]),set(S.FIELDS[n]))
    def test_failed_metric_and_explicit_failure(self):
        for n in ("emote","tow"):
            l=valid_log(n).splitlines()
            for failed in (l[0]+": FAILED",f"{n}: ping   0 ms: FAILED: observed mismatch"):
                rows=[failed,*l[1:-1],n+": 1 rounds FAILED"]
                self.assertEqual(S.parse_scenario(n,"\n".join(rows),1,15)["status"],"FAIL")
    def test_forged_short_malformed_duplicate_or_inconsistent_output_never_passes(self):
        log=valid_log("emote");rows=log.splitlines()
        for s,rc,elapsed in [(log,0,0),("\n".join(rows[1:]),0,15),(log+rows[0],0,15),
             (log.replace("clock","bad"),1,15),(log.replace("42 ms","4000 ms"),0,15),
             (log.replace("emote: ok","emote: 1 rounds FAILED"),0,15),(log.replace(PAYLOAD["emote"],"looks ok"),0,15)]:
            self.assertEqual(S.parse_scenario("emote",s,rc,elapsed)["status"],"INCONCLUSIVE")
    def test_all_refused_is_not_a_protocol_defect(self):
        log="\n".join([f"emote: ping {p:>3} ms: FAILED: refused: fixture mismatch" for p in S.PINGS]+["emote: 4 rounds FAILED"])
        self.assertEqual(S.parse_scenario("emote",log,1,10)["status"],"INCONCLUSIVE")
    def test_new_case_mappings_and_partial_coverage(self):
        root=Path(R.__file__).resolve().parents[1]
        coverage=json.loads((root/"html/coverage.json").read_text())
        cases=[c for c in R.CASES.values() if c["mode"]=="bot_scenario"]
        self.assertEqual(len(cases),18)
        self.assertEqual(set(c["checks"][0] for c in cases),S.SCENARIOS)
        for c in cases:
            self.assertEqual(len(c["checks"]),1)
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[c["id"]])
    def test_all_scenarios_blocked_without_binaries(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)/"new"
            args=argparse.Namespace(out=str(root),kind="bot_scenario",start_at=None,repo=None,server_bin=None,bot_bin=None)
            with redirect_stdout(io.StringIO()):
                self.assertEqual(R.run_all(args),2)
            results=json.loads((root/"summary.json").read_text())
            self.assertEqual(results["counts"]["BLOCKED"],18)
            self.assertEqual(results["counts"]["PASS"],0)
            self.assertEqual(results["visual_status"],"NOT_RUN")
    def test_mode_mismatch_refuses_before_launch(self):
        with tempfile.TemporaryDirectory() as d:
            args=argparse.Namespace(cmd="run",case="F2",out=str(Path(d)/"run"),repo=None,server_bin=None,bot_bin=None,mode="bot_scenario")
            with patch.object(S,"scenario_case") as launch,redirect_stdout(io.StringIO()):
                self.assertEqual(R.dispatch(args),2)
                launch.assert_not_called()
if __name__=="__main__":unittest.main()
