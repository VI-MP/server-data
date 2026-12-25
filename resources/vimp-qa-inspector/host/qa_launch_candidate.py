"""Optional, explicitly supplied, hash-pinned first-party QA candidate code.
Not a released launcher, game, public diagnostics service, or runtime adapter.
No external dependencies or game/installation paths; each test runs in a new sandbox directory.
"""
import hashlib,json,re,shutil,sys
from pathlib import Path

FILES = {'registry': {'launch-v2-registry/registry.py': '7c8413bc4545cb643fc1884169b5019bb1ed889b25fa34699f80ead8c123b79a', 'launch-v2-registry/test_registry.py': '006dfd9437b0a1ddae31e79b6cc3b25caa4a2c7d34faa6c287305cec70c05bf6'}, 'manager': {'launch-v2-manager/manager.mjs': '11802066e4cbc31aadd6a98a03da1a70fd45e945f86111d836ab50261c04b9dd', 'launch-v2-manager/manager.test.mjs': 'bf95a7888917994e670cce5387fce33dffc447eeee32c19b4997ba2dec741949', 'launch-v2-manager/mock.mjs': '50b8be445e7214362fa02af1c508e44a2bdaec036c8c4e6e28832dfb59da395e'}, 'consent': {'launch-v2-registry/registry.py': '7c8413bc4545cb643fc1884169b5019bb1ed889b25fa34699f80ead8c123b79a', 'launch-v2-manager/manager.mjs': '11802066e4cbc31aadd6a98a03da1a70fd45e945f86111d836ab50261c04b9dd', 'launch-v2-manager/mock.mjs': '50b8be445e7214362fa02af1c508e44a2bdaec036c8c4e6e28832dfb59da395e', 'launch-v2-diagnostics/diagnostic.mjs': '78e35c47d79ec7d1c3d43944550eeebae980c1a8a9a77e6e42b5e2e0c7f884d6', 'launch-v2-service/local.mjs': '4e05f4b9db09bdd0a982d94279058b736e6ba1bd2f1331a992e58faae9ff18f8', 'launch-v2-service/worker.mjs': '07b3b787b700fdf0683c9a7b8be51d9dd71d5544ac75e216ba5fe9297494874a', 'launch-v2-service/store.mjs': 'ba96333c919a7b42cdcaf55d4c5d502eed041e1a9fb40af6a890bad2544a540e', 'launch-v2-service/contract.mjs': 'd2fe7f656d67f6987e319b2af444bb92bd6744be45268870b49dc45180ade10d', 'launch-v2-service/schema.sql': '36a172904f149d346a7828c0f52e6ebde0f2387a3b43302e26f7234b9e0d700b', 'launch-v2-qa/qa-integration.mjs': '13481bad4fc3447539d5853a2ba57467f720593cdad0f10db68761bb5dd3ebd4', 'launch-v2-qa/qa-service.mjs': '34ddde89ded57cc1752bed2801830668d8be33f21b7781a75853db1588a2a231', 'launch-v2-qa/diagnostic-corpus.json': '5a1988dec6e62fd22c11da2629eaece0a9700ff73c7ebb602325548b83558f03'}}
RECIPES = {
    "EXT.DIST.L01":("registry",),
    "EXT.DIST.L02":("manager",),
    "EXT.DIST.L03":("manager",),
    "EXT.SRV.O02":("consent",),
}

def copy_pinned(root,out,group,host):
    if not root: raise host.Blocked("explicit private QA candidate root required")
    root=Path(root)
    if root.is_symlink() or not root.is_dir(): raise host.Blocked("candidate root unavailable")
    root=root.resolve(); out.mkdir()
    for name,digest in FILES[group].items():
        host.check_cancel()
        path=root/name
        if path.is_symlink() or path.parent.is_symlink() or not path.is_file() or path.resolve().parent != root/path.parent.name:
            raise host.Blocked("pinned candidate missing or nonlocal")
        if path.stat().st_size>1024*1024:raise host.Blocked("candidate file size exceeded")
        raw=path.read_bytes()
        if hashlib.sha256(raw).hexdigest()!=digest:raise host.Blocked("candidate source hash mismatch")
        dest=out/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(raw)

def parse_log(group,log,rc):
    if group=="registry":
        good=bool(re.search(r"Ran 28 tests? in [\d.]+s",log) and re.search(r"^OK\s*$",log,re.M))
        return 28 if rc==0 and good else None
    if group=="manager":
        good=all(re.search(r"^ℹ "+name+r" "+str(n)+r"\s*$",log,re.M) for name,n in (("tests",26),("pass",26),("fail",0),("skipped",0)))
        return 26 if rc==0 and good else None
    try:
        d=json.loads(log)
        expected=22 if group=="integration" else 228
        good=d["tests"]==d["passed"]==expected and d["failed"]==0 and d["failures"]==[]
        if group=="receiver":good=good and d["accepted"]==d["unique_receipts"]==28
        return expected if rc==0 and good else None
    except (ValueError,KeyError,TypeError):return None

def case_run(case,out,root,host):
    if case not in RECIPES:raise host.Blocked("unknown first-party candidate recipe")
    group=RECIPES[case][0];lab=out/"candidate-lab"
    copy_pinned(root,lab,group,host)
    node=shutil.which("node")
    if group!="registry" and not node:raise host.Blocked("Node v24+ required for the pinned candidate")
    if group=="registry":recipes=[("registry",[sys.executable,"launch-v2-registry/test_registry.py"])]
    elif group=="manager":recipes=[("manager",[node,"--test","launch-v2-manager/manager.test.mjs"])]
    else:
        if not shutil.which("python3"):raise host.Blocked("candidate requires python3")
        recipes=[("integration",[node,"launch-v2-qa/qa-integration.mjs"]),("receiver",[node,"launch-v2-qa/qa-service.mjs"])]
    results=[]
    for kind,args in recipes:
        host.check_cancel()
        rc,log,elapsed=host.controlled_run(args,lab,out/(kind+".log"),60)
        count=parse_log(kind,log,rc)
        results.append({"test_group":kind,"assertions_or_cases_passed":count,"exit_code":rc,"elapsed_s":round(elapsed,3),"status":"PASS" if count is not None else "INCONCLUSIVE","log":kind+".log"})
    return {"evidence":"first-party-private-candidate","status":"PASS" if all(x["status"]=="PASS" for x in results) else "INCONCLUSIVE",
            "reason":"actual candidate assertions in an isolated folder; not integrated shipping launcher or gameplay","tests":results}
