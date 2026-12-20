"""Runs course_test.lua (map geometry, foundry build, encounter placement) under lupa. Exit code = failures."""
import pathlib, sys
try:
    from lupa.lua54 import LuaRuntime
except ImportError:
    from lupa import LuaRuntime
here = pathlib.Path(__file__).resolve().parent
scripts = here.parents[1] / "mods" / "ue4ss" / "MGOverdrive" / "Scripts"
lua = LuaRuntime()
lua.globals().SCRIPTS_PATH = str(scripts).replace("\\", "/") + "/"
print(lua.eval("_VERSION"))
fails = lua.execute((here / "course_test.lua").read_text(encoding="utf-8"))
sys.exit(int(fails or 0))
