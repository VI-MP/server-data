"""Runner boundaries/doubles only; actual mapper source executed separately."""
import argparse, contextlib, io, json, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import qa_mapper as M, qa_host_runner as R

class Mapper(unittest.TestCase):
    def test_parse(self):
        self.assertEqual(M.parse_mapper("mapper_test: ok\n",0),"PASS")
        self.assertEqual(M.parse_mapper("FAIL: map\n1 failed\n",1),"FAIL")
        for log,rc in [("mapper_test: ok",1),("FAIL: map\n2 failed",1),("mapper_test: ok\nmapper_test: ok",0),("",0),("compiler crashed",1)]:
            self.assertEqual(M.parse_mapper(log,rc),"INCONCLUSIVE")
    def test_changed_git_blob_refused(self):
        with patch.object(M.subprocess,"check_output",return_value=b"bad\n") as c:
            with self.assertRaises(R.Blocked): M.pinned_sources(Path("."),R)
            self.assertEqual(c.call_count,1)
    def test_digest_mismatch_refused(self):
        with patch.object(M.subprocess,"check_output",side_effect=[M.BLOBS["mapper.h"][0].encode(),b"bad"]):
            with self.assertRaises(R.Blocked): M.pinned_sources(Path("."),R)
    def test_cancel_before_git(self):
        with patch.object(R,"CANCEL_CHECK",return_value=True),patch.object(M.subprocess,"check_output") as call:
            with self.assertRaises(KeyboardInterrupt): M.pinned_sources(Path("."),R)
            call.assert_not_called()
    def test_cpp_dispatch_preserves_partial(self):
        with tempfile.TemporaryDirectory() as d,patch.object(M,"mapper_case",return_value={"status":"PASS","evidence":"mapper-cpp-exact"}),contextlib.redirect_stdout(io.StringIO()):
            args=argparse.Namespace(cmd="run",case="QA.CLIENT.MAP.PARSER",out=str(Path(d)/"run"),repo="dummy-local",mode="auto",server_bin=None,bot_bin=None)
            self.assertEqual(R.dispatch(args),0)
            result=json.loads((Path(args.out)/"result.json").read_text())
            self.assertEqual((result["headless_status"],result["status"],result["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertNotIn("complete_server",result)
    def test_stream_dispatch_exact(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d); calls=[]
            def run(argv,cwd,path,timeout):
                calls.append(argv); name=argv[-3]
                self.assertEqual(argv[:4],["cargo-double","test","--locked","--offline"])
                self.assertEqual(argv[-2:],["--","--exact"])
                return 0,f"running 1 test\ntest {name} ... ok\ntest result: ok. 1 passed; 0 failed; 0 ignored;",.1
            with patch.object(R,"repo_meta",return_value=(root,{"commit":"fixture","dirty":False})),patch.object(R.shutil,"which",return_value="cargo-double"),patch.object(R,"controlled_run",side_effect=run),contextlib.redirect_stdout(io.StringIO()):
                for id in ("QA.CLIENT.MAP.STREAM","QA.CLIENT.MAP.REVISION"):
                    args=argparse.Namespace(cmd="run",case=id,out=str(root/id),repo=d,mode="auto",server_bin=None,bot_bin=None)
                    self.assertEqual(R.dispatch(args),0)
                    r=json.loads((root/id/"result.json").read_text())
                    self.assertEqual((r["headless_status"],r["status"],r["visual_status"]),("PASS","INCONCLUSIVE","NOT_RUN"))
            self.assertEqual(len(calls),15)
    def test_manifest_coverage_and_lua(self):
        root=Path(R.__file__).resolve().parents[1]
        coverage=json.loads((root/"html/coverage.json").read_text())
        modes=(root.parent/"vimp-qa/headless_cases.lua").read_text()
        for id,mode in (("QA.CLIENT.MAP.PARSER","cpp_mapper"),("QA.CLIENT.MAP.PLACEMENT","cpp_mapper"),("QA.CLIENT.MAP.STREAM","sim_tests"),("QA.CLIENT.MAP.REVISION","sim_tests")):
            self.assertEqual(R.CASES[id]["mode"],mode)
            self.assertIn({"mode":"headless","runner":"qa_host_runner.py","partial":True},coverage[id])
            self.assertIn(f'["{id}"] = "{mode}"',modes)

if __name__=="__main__": unittest.main()
