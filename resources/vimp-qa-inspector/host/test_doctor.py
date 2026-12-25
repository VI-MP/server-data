import argparse
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import qa_doctor

class DoctorTests(unittest.TestCase):
    def test_missing_inputs_reported_without_execution(self):
        args=argparse.Namespace(repo=None,server_bin=None,bot_bin=None,candidate_root=None)
        with patch.object(qa_doctor.runner, "CASES", {"F1":{"mode":"bot_socket"},"D04":{"mode":"real_fixture"},"UNKNOWN":{"mode":"imagined"}}):
            report=qa_doctor.inspect(args,which=lambda n:None)
        self.assertEqual(report["scope"],"preflight-only")
        self.assertEqual(report["counts"],{"MISSING_PREREQUISITES":2,"UNKNOWN_MODE":1})
        self.assertEqual(report["cases"][0]["missing"],["server_bin","bot_bin"])
        self.assertEqual(report["cases"][1]["missing"],["server_bin"])
        self.assertNotIn("PASS",str(report))
    def test_reads_presence_not_version_or_contents(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/"fixture.exe"
            path.write_text("not a program")
            path.chmod(0o700)
            args=argparse.Namespace(repo=None,server_bin=str(path),bot_bin=str(path),candidate_root=d)
            with patch.object(qa_doctor.runner,"CASES",{"F1":{"mode":"bot_socket"},"EXT.DIST.L01":{"mode":"candidate_tests"},"EXT.DIST.L02":{"mode":"candidate_tests"}}):
                report=qa_doctor.inspect(args,which=lambda n:None)
            self.assertEqual(report["counts"],{"PREREQUISITES_PRESENT":2,"MISSING_PREREQUISITES":1})
            self.assertNotIn(d,str(report))
            self.assertEqual(report["cases"][2]["missing"],["node"])

if __name__=="__main__":
    unittest.main()
