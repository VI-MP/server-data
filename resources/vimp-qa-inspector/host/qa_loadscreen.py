"""Fixed local resource lifecycle and DOM probes, with bounded process group.
The actual Lua client is executed against controlled native doubles; Chromium
executes the actual HTML/CSS/JS, not the game's embedded browser.
"""
from pathlib import Path
import shutil
import os
import sys

HERE=Path(__file__).resolve().parent
RESOURCE=HERE.parent.parent/"vimp-loadscreen"

def lua_fallback():
    # Cross-platform installed Lua 5.4 library optional, no download. Separate
    # worker process isolates interpreter/native crashes from the QA bridge.
    import ctypes as c, ctypes.util
    name=ctypes.util.find_library("lua5.4")
    if not name:
        return 2
    lib=c.CDLL(name)
    lib.luaL_newstate.restype=c.c_void_p
    lib.luaL_openlibs.argtypes=[c.c_void_p]
    lib.luaL_loadfilex.argtypes=[c.c_void_p,c.c_char_p,c.c_char_p]
    lib.luaL_loadfilex.restype=c.c_int
    lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p]
    lib.lua_pcallk.restype=c.c_int
    lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p]
    lib.lua_tolstring.restype=c.c_char_p
    lib.lua_close.argtypes=[c.c_void_p]
    state=lib.luaL_newstate()
    if not state:return 2
    try:
        lib.luaL_openlibs(state)
        rc=lib.luaL_loadfilex(state,str(HERE/"loadscreen_lifecycle.lua").encode(),None)
        if not rc:rc=lib.lua_pcallk(state,0,0,0,0,None)
        if rc:
            msg=lib.lua_tolstring(state,-1,None)
            if msg:print(msg.decode(errors="replace"))
        return 1 if rc else 0
    finally:lib.lua_close(state)

def loadscreen_case(out,R):
    if not all((RESOURCE/p).is_file() for p in ("client.lua","html/index.html","html/app.js","html/style.css")):
        raise R.Blocked("sibling own vimp-loadscreen resource unavailable")
    lua=shutil.which("lua5.4")
    node=shutil.which("node")
    # Operator process environment only. Never read paths from NUI or queue.
    domargs=[node,str(HERE/"loadscreen_dom.cjs")] if node else None
    for key,flag,is_dir in (("VIMP_QA_NODE_MODULE_DIR","--module-dir",True),("VIMP_QA_CHROME_BIN","--browser-bin",False)):
        value=os.environ.get(key)
        if value and domargs:
            raw=Path(value)
            if not raw.is_absolute():raise R.Blocked("operator dependency path must be absolute")
            resolved=raw.resolve(strict=True)
            if (not resolved.is_dir() if is_dir else not resolved.is_file()):
                raise R.Blocked("operator dependency path invalid")
            domargs.extend([flag,str(resolved)])
    calls=[
      ("lua", [lua,str(HERE/"loadscreen_lifecycle.lua")] if lua else [sys.executable,str(HERE/"qa_loadscreen.py"),"--lua-probe"],"loadscreen_lifecycle: 17 checks ok"),
      ("dom",domargs,"loadscreen_dom: chromium layout/messages/fade ok"),
    ]
    results=[]
    for name,argv,witness in calls:
        R.check_cancel()
        if not argv:
            results.append({"lane":name,"status":"BLOCKED","reason":"installed toolchain missing"});continue
        try:
            rc,log,elapsed=R.controlled_run(argv,RESOURCE,out/(name+".log"),45)
            # Failure to load a toolchain, page crash, or assertion all demand
            # investigation, not a false fault attribution or success.
            status="PASS" if rc==0 and log.strip()==witness else "INCONCLUSIVE"
            results.append({"lane":name,"status":status,"exit_code":rc,"elapsed_s":round(elapsed,3),"log":name+".log"})
        except (R.Blocked,OSError) as e:
            results.append({"lane":name,"status":"BLOCKED","reason":str(e)})
    return {"evidence":"loadscreen-resource-probes","status":"PASS" if all(x["status"]=="PASS" for x in results) else "INCONCLUSIVE","checks":results,
            "source_hashes":{p:R.sha(RESOURCE/p) for p in ("client.lua","html/index.html","html/app.js","html/style.css")},
            "reason":"actual resource logic at scheduler/native doubles and standalone Chromium; no game-embedded rendering or native lifecycle certification"}

if __name__=="__main__":
    sys.exit(lua_fallback() if sys.argv[1:]==["--lua-probe"] else 2)
