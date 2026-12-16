"""Run the shared parser fixtures and OBS adapter tests with Lua 5.1/LuaJIT."""

import argparse
import ctypes
import json
from pathlib import Path
import subprocess


TESTS = Path(__file__).resolve().parent


def lua_bytes(value):
    if isinstance(value, str):
        value = value.encode("utf-8")
    return '"' + "".join(f"\\{byte:03d}" for byte in value) + '"'


def test_script():
    cases = json.loads((TESTS / "snapshots.json").read_text(encoding="utf-8"))
    lines = [
        'root = "integrations/obs/"',
        'local parser = dofile(root .. "zestage_snapshot.lua")',
    ]
    for case in cases:
        value = case.get("input")
        if value is None:
            value = bytes.fromhex(case["input_hex"])
        lines.append(f"local value, err = parser.parse({lua_bytes(value)})")
        name = lua_bytes(case["name"])
        if "error" in case:
            lines.append(f"assert(not value and err == {lua_bytes(case['error'])}, {name})")
        else:
            lines.append(f"assert(value and not err, {name})")
            for key in ("type", "header", "body", "footer", "body_pango"):
                expected = lua_bytes(case["expected"][key]) if key in case["expected"] else "nil"
                lines.append(f"assert(value.{key} == {expected}, {name})")
    lines.append(f'print("{len(cases)} parser fixtures passed")')
    lines.append('dofile(root .. "tests/adapter_test.lua")')
    return "\n".join(lines).encode("ascii")


def run_lua_library(path, script):
    lua = ctypes.CDLL(str(Path(path).resolve()))
    lua.luaL_newstate.restype = ctypes.c_void_p
    for function in (lua.luaL_openlibs, lua.lua_close):
        function.argtypes = [ctypes.c_void_p]
        function.restype = None
    lua.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p

    state = lua.luaL_newstate()
    if not state:
        raise RuntimeError("Could not initialize Lua")
    try:
        lua.luaL_openlibs(state)
        if lua.luaL_loadstring(state, script) or lua.lua_pcall(state, 0, 0, 0):
            problem = lua.lua_tolstring(state, -1, None)
            raise RuntimeError(problem.decode("utf-8", errors="replace"))
    finally:
        lua.lua_close(state)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--lua-library", help="Path to a Lua 5.1 library, such as OBS's lua51.dll")
    cli.add_argument("--lua", default="lua", help="Lua interpreter command")
    options = cli.parse_args()
    script = test_script()
    if options.lua_library:
        run_lua_library(options.lua_library, script)
    else:
        subprocess.run([options.lua, "-"], input=script, check=True)
