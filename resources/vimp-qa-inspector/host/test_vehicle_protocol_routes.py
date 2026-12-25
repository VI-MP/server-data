"""Exact car-origin and shared-NPC protocol routes; host dispatch double only.

The two exact test selectors were separately executed on operator-owned Stable
0.3.9 source with its exact local testdata, 1 passed each, no game/server.
"""
import argparse
import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R


class VehicleProtocolRoutes(unittest.TestCase):
    def test_virtual_group_and_throw_sim_dispatch(self):
        exact_group = "synctest::tests::rifle_transmits_counted_groups_and_does_not_replay_missed_slots"
        exact_witness = "every_lane_is_seen_as_it_is"
        for case, names, lane in [("C3", [exact_group, exact_witness], "rifle"),
                                  ("C9", [exact_witness], "throw")]:
            with self.subTest(case=case), tempfile.TemporaryDirectory() as d:
                root = Path(d)
                calls = []
                def run(argv, cwd, path, timeout):
                    name = argv[-3]
                    calls.append(name)
                    self.assertEqual(argv[-2:], ["--", "--exact"])
                    self.assertEqual(argv[4:7], ["-p", "vimp-bot", "--lib" if name==exact_group else "--test"])
                    return 0, f"running 1 test\ntest {name} ... ok\ntest result: ok. 1 passed; 0 failed; 0 ignored;\n", .1
                with patch.object(R, "repo_meta", return_value=(root, {"commit":"fixture", "dirty":False})), \
                     patch.object(R.shutil, "which", return_value="cargo-double"), \
                     patch.object(R, "controlled_run", side_effect=run), contextlib.redirect_stdout(io.StringIO()):
                    args = argparse.Namespace(cmd="run",case=case,out=str(root/"run"),repo="local-fixture",
                                              mode="sim_tests", server_bin=None, bot_bin=None)
                    self.assertEqual(R.dispatch(args),0)
                result = json.loads((Path(args.out)/"result.json").read_text())
                self.assertEqual((result["headless_status"], result["status"], result["visual_status"]),
                                 ("PASS","INCONCLUSIVE","NOT_RUN"))
                self.assertEqual(calls, names)
                self.assertEqual(R.CASES[case]["checks"], [lane])
                with patch.object(R,"socket_case",return_value={"status":"PASS","evidence":"double"}) as sock,contextlib.redirect_stdout(io.StringIO()):
                    args=argparse.Namespace(cmd="run",case=case,out=str(root/"socket"),repo=None,
                                               mode="auto",server_bin="owned-server",bot_bin="owned-bot")
                    self.assertEqual(R.dispatch(args),0)
                self.assertEqual(sock.call_args.args[0]["checks"], [lane])
                result=json.loads((Path(args.out)/"result.json").read_text())
                self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),
                                 ("PASS","INCONCLUSIVE","NOT_RUN"))

    def test_exact_dispatch_and_partial_boundary(self):
        car = "pvp::a_death_is_told_with_its_killer"
        npc = "people_are_shared_after_hello_npcs_within_their_own_limit"
        for case, name in [("X3", car), ("C14", car), ("C13", npc),
                           ("C6", car), ("R1", car), ("R4", car)]:
            with self.subTest(case=case), tempfile.TemporaryDirectory() as d:
                root = Path(d)
                calls = []

                def run(argv, cwd, path, timeout):
                    calls.append(argv)
                    self.assertEqual(argv[-3:], [name, "--", "--exact"])
                    return (0, f"running 1 test\ntest {name} ... ok\n"
                            "test result: ok. 1 passed; 0 failed; 0 ignored; "
                            "200 filtered out; finished in 0.03s\n", .1)

                with patch.object(R, "repo_meta", return_value=(root, {"commit": "fixture", "dirty": False})), \
                     patch.object(R.shutil, "which", return_value="cargo-double"), \
                     patch.object(R, "controlled_run", side_effect=run), contextlib.redirect_stdout(io.StringIO()):
                    args = argparse.Namespace(cmd="run", case=case, out=str(root/"run"),
                                              repo="dummy-local", mode="auto", server_bin=None, bot_bin=None)
                    self.assertEqual(R.dispatch(args), 0)
                result = json.loads((Path(args.out)/"result.json").read_text())
                self.assertEqual((result["headless_status"], result["status"], result["visual_status"]),
                                 ("PASS", "INCONCLUSIVE", "NOT_RUN"))
                self.assertEqual(len(calls), 1)


if __name__ == "__main__":
    unittest.main()
