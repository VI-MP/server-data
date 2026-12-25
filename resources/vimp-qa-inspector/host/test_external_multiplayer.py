"""Recipe wiring tests; actual Rust assertions need local source/build."""
import json
import unittest
from pathlib import Path
from unittest.mock import patch
import qa_host_runner as R
import tempfile
from contextlib import redirect_stdout
import io
import argparse

SPECS = {'QA.EXT.META.REENTRY.UNCHANGED': [('server-sim', 'entity_state_goes_only_to_who_sees_it'), ('server-lib', 'script::tests::state_bag_handle_resolvers_follow_the_live_entity_registry'), ('server-lib', 'script::tests::a_state_bag_dies_with_its_entity_and_its_player')], 'QA.EXT.ZONE.DIMENSION.STATIONARY': [('server-sim', 'new_identity_is_not_sent_to_seers_in_the_previous_bucket'), ('server-sim', 'instant_pose_relay_stops_before_next_tick_when_a_player_switches_buckets'), ('server-sim', 'queued_pose_batch_is_rechecked_after_a_bucket_switch')], 'QA.EXT.STREAM.BUDGET.MIXED': [('server-lib', 'entities::tests::saturated_pose_budget_reaches_every_id'), ('server-sim', 'snapshot_budget::snapshot_budget_first_pose_scope'), ('server-sim', 'snapshot_budget::snapshot_budget_wire_matrix'), ('server-sim', 'people_are_shared_after_hello_npcs_within_their_own_limit'), ('server-sim', 'traffic_claims_expand_vehicle_quota')], 'QA.EXT.SCOPE.OVERRIDE': [('server-sim', 'culling_radius_is_directional_and_the_entity_wins_over_the_observer')], 'QA.EXT.VOICE.CROSSROUTE': [('server-sim', 'proximity_voice_stays_in_the_routing_bucket'), ('server-sim', 'a_speaker_learns_who_hears_them'), ('server-lib', 'script::tests::client_voice_channel_and_target_removals')]}
class ExternalRecipeTests(unittest.TestCase):
    def test_exact_manifest_scope_and_no_visual_certification(self):
        root=Path(R.__file__).resolve().parents[1]
        coverage=json.loads((root/"html/coverage.json").read_text())
        lua=(root.parent/"vimp-qa/headless_cases.lua").read_text()
        for k,checks in SPECS.items():
            self.assertEqual(R.CASES[k]["mode"],"sim_tests")
            self.assertEqual(R.CASES[k]["checks"],[{"target":t,"name":n} for t,n in checks])
            self.assertIn("no visual certification",R.CASES[k]["result_scope"])
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[k])
            self.assertIn(f'["{k}"] = "sim_tests"',lua)
    def test_headless_pass_remains_partial_for_each_external_case(self):
        with tempfile.TemporaryDirectory() as temp:
            for k,checks in SPECS.items():
                out=Path(temp)/k
                a=argparse.Namespace(cmd="run",case=k,mode="auto",out=str(out),repo="unused",server_bin=None,bot_bin=None)
                with patch.object(R,"simulator_case",return_value={"status":"PASS","evidence":"unit double"}) as run,redirect_stdout(io.StringIO()):
                    self.assertEqual(R.dispatch(a),0)
                    run.assert_called_once_with([{"target":t,"name":n} for t,n in checks],out,"unused")
                result=json.loads((out/"result.json").read_text())
                self.assertEqual(result["status"],"INCONCLUSIVE")
                self.assertEqual(result["visual_status"],"NOT_RUN")
if __name__=="__main__":unittest.main()
