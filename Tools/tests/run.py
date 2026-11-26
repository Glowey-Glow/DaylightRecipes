"""Offline tests for Glowey's Recipes: Profit.

    python -I Tools/tests/run.py            every Tools/tests/test_*.lua
    python -I Tools/tests/run.py test_x     one test

Each test runs in a fresh Lua 5.1 state (lupa) with the small helpers below (T.case, T.ok, T.eq,
T.done) and a CreateFrame that makes inert frames; the test loads the plugin's own files over its
stand-in for Glowey's Recipes' API. Needs `pip install lupa`. Left out of the zip (.pkgmeta).
"""
import glob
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
            print("PASS %-24s %s" % (name, run(p)))
        except Exception as e:  # noqa: BLE001 - every failure is reported, none stops the run
            failed += 1
            print("FAIL %-24s %s" % (name, e))
    print("%d tests, %d failed" % (len(paths), failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
