"""Runs motion_test.lua under Lua 5.4 via lupa (pip install lupa). Exit code = failures."""
import pathlib, shutil, sys, tempfile
try:
    from lupa.lua54 import LuaRuntime
except ImportError:
    from lupa import LuaRuntime
here = pathlib.Path(__file__).resolve().parent
motion = here.parents[1] / "mods" / "ue4ss" / "MGOverdrive" / "Scripts" / "motion.lua"
lua = LuaRuntime()
lua.globals().MOTION_PATH = str(motion).replace("\\", "/")
print(lua.eval("_VERSION"))
tmp = pathlib.Path(tempfile.mkdtemp(prefix="mgod-test-"))
try:
    (tmp / "SaveGames").mkdir()
    lua.globals().TEST_TMP = str(tmp).replace("\\", "/")
    fails = lua.execute((here / "motion_test.lua").read_text(encoding="utf-8"))
finally:
    shutil.rmtree(tmp, ignore_errors=True)
sys.exit(int(fails or 0))
