"""Compatibility CLI for the now-integrated fixed scope fixture."""
import argparse, sys
from pathlib import Path
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here.parents[2]/"resources"/"vimp-qa-inspector"/"host"))
import qa_host_runner as R
p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--server-bin",required=True)
p.add_argument("--server-sha256",required=True)
p.add_argument("--proto-dir",required=True,type=Path,help="proto directory under exact unmodified own Stable git checkout")
p.add_argument("--workdir",required=True)
a=p.parse_args()
if a.proto_dir.resolve().name!="proto":p.error("Expected the Stable checkout's proto directory")
sys.exit(R.main(["run","QA.EXT.SPECTATE.SCOPE","--server-bin",a.server_bin,
    "--scope-server-sha256",a.server_sha256,"--scope-repo",str(a.proto_dir.resolve().parent),"--out",a.workdir]))
