"""Offline tests for Glowey's Recipes: Profit.

    python -I Tools/tests/run.py            every Tools/tests/test_*.lua
    python -I Tools/tests/run.py test_x     one test

Each test runs in a fresh Lua 5.1 state (lupa) with the small helpers below (T.case, T.ok, T.eq,
T.done) and a CreateFrame that makes inert frames; the test loads the plugin's own files over its
stand-in for Glowey's Recipes' API. A test named test_real*.lua runs instead in Glowey's Recipes'
own harness (the DaylightRecipes repo this folder sits in since 5.1.0: its Tools/tests/run.py and mocks.lua, the
game's stand-in), so it can load that addon's real Calc.lua, Prices.lua and API.lua and this
plugin over them. Needs `pip install lupa`. Left out of the zip (.pkgmeta).
"""
import glob
import importlib.util
import os
import sys

import lupa.lua51 as l51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

PRELUDE = r"""
ERRORS = {}
geterrorhandler = function() return function(e) ERRORS[#ERRORS + 1] = tostring(e) end end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
local function Frame()
	local f = { scripts = {}, shown = true }
	function f:Hide() self.shown = false end
	function f:Show() self.shown = true end
	function f:SetScript(name, fn) self.scripts[name] = fn end
	function f:RegisterEvent() end
	return f
end
function CreateFrame() return Frame() end
C_Timer = { After = function() end }
T = { n = 0, failed = {} }
function T.ok(cond, what)
	T.n = T.n + 1
	if not cond then error("FAILED: " .. tostring(what), 2) end
end
function T.eq(got, want, what)
	T.n = T.n + 1
	if got ~= want then error(("FAILED: %s (got %s, wanted %s)"):format(tostring(what), tostring(got), tostring(want)), 2) end
end
function T.case(name, fn)
	local ok, err = pcall(fn)
	if not ok then T.failed[#T.failed + 1] = name .. " [" .. tostring(err) .. "]" end
end
function T.done()
	if #ERRORS > 0 then error("an error reached the error handler: " .. ERRORS[1]) end
	if #T.failed > 0 then error(#T.failed .. " case(s) failed: " .. table.concat(T.failed, " || ")) end
	return "ok, " .. T.n .. " checks"
end
"""


def run(path):
    rt = l51.LuaRuntime()
    rt.globals().ADDON_ROOT = ROOT.replace("\\", "/")
    rt.execute(PRELUDE)
    with open(path, encoding="utf-8") as fh:
        src = fh.read()
    load = rt.eval("function(src, name) local f, e = loadstring(src, name) if not f then error(e, 0) end return f end")
    return load(src, "@" + os.path.basename(path))()


# (Inside the DaylightRecipes repo since 5.1.0; beside it before.)
RECIPES_RUN = os.path.join(os.path.dirname(ROOT), "Tools", "tests", "run.py")
if not os.path.exists(RECIPES_RUN):
    RECIPES_RUN = os.path.join(os.path.dirname(ROOT), "DaylightRecipes", "Tools", "tests", "run.py")


def run_real(path):
    """A test_real*.lua: in Glowey's Recipes' harness (its run.py's run())."""
    if not os.path.exists(RECIPES_RUN):
        raise RuntimeError("Glowey's Recipes not found beside this repo (" + RECIPES_RUN + ")")
    spec = importlib.util.spec_from_file_location("recipes_tests_run", RECIPES_RUN)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    result = mod.run(path)
    if not (isinstance(result, str) and result.startswith("ok")):
        raise RuntimeError("the test did not return its ok line (got %r)" % (result,))
    return result


def main():
    names = sys.argv[1:]
    paths = sorted(glob.glob(os.path.join(HERE, "test_*.lua")))
    if names:
        want = {n if n.endswith(".lua") else n + ".lua" for n in names}
        paths = [p for p in paths if os.path.basename(p) in want]
    failed = 0
    for p in paths:
        name = os.path.basename(p)
        try:
            result = run_real(p) if name.startswith("test_real") else run(p)
            print("PASS %-24s %s" % (name, result))
        except Exception as e:  # noqa: BLE001 - every failure is reported, none stops the run
            failed += 1
            print("FAIL %-24s %s" % (name, e))
    print("%d tests, %d failed" % (len(paths), failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
