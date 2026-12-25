#!/usr/bin/env python3
"""Run Lua 5.4 tests via installed liblua; no game or native calls."""
import ctypes as c,ctypes.util,os,sys
from pathlib import Path
root=Path(__file__).resolve().parent.parent.parent;os.chdir(root)
lib=c.CDLL(ctypes.util.find_library('lua5.4') or 'liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.luaL_loadfilex.argtypes=[c.c_void_p,c.c_char_p,c.c_char_p];lib.luaL_loadfilex.restype=c.c_int
lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_pcallk.restype=c.c_int
lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.POINTER(c.c_size_t)];lib.lua_tolstring.restype=c.c_char_p;lib.lua_close.argtypes=[c.c_void_p]
for path in sys.argv[1:] or ['tests/server_spec.lua','tests/client_spec.lua']:
 L=lib.luaL_newstate();lib.luaL_openlibs(L);r=lib.luaL_loadfilex(L,path.encode(),None)
 if not r:r=lib.lua_pcallk(L,0,0,0,0,None)
 if r:
  print(path, (lib.lua_tolstring(L,-1,None) or b'Lua error').decode(errors='replace'));lib.lua_close(L);sys.exit(1)
 lib.lua_close(L)
