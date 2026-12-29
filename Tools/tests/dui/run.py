"""Glowey's Recipes against Daylight UI's REAL code: the What's New tour's options steps run on Daylight
UI's own options window (Options/Panel.lua, Widgets.lua, Motion.lua), never on a fake.

    python -I Tools/tests/dui/run.py              every Tools/tests/dui/test_*.lua
    python -I Tools/tests/dui/run.py test_tour    one test (name with or without .lua)

Tools/tests/run.py runs these too, after its own. Each test runs in a fresh Lua 5.1 state (lupa):
the standalone harness's wow.lua (E:/daylight/standalone-harness, or GLOWEY_HARNESS), stand_in.lua
here (as Glowey's Essentials' Tools/tests/stand_in.lua), then the installed Daylight UI exactly as the
client loads it (each .toc in order, every file given its addon name and namespace;
DAYLIGHTUI_ADDONS, else the Forever AddOns folder): the core, plus the modules a test names on a
first line "-- mods: A,B", then this addon's own .toc. Daylight UI is All Rights Reserved: it is only
read from where it is installed, never copied here. Without it the run says SKIP and passes.

A test returns its report; its last lines are "PASS: n checks, 0 failed" and "other errors: 0".
Left out of the zip players download (.pkgmeta ignores Tools). Needs `pip install lupa`.
"""
import glob
import io
import os
import re
import sys

import lupa.lua51 as l51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
ADDON = "DaylightRecipes"
ADDONS = os.environ.get("DAYLIGHTUI_ADDONS", r"D:/World of Warcraft/_forever_/Interface/AddOns")
HARNESS = os.environ.get("GLOWEY_HARNESS", r"E:/daylight/standalone-harness")


def text(p):
    with io.open(p, encoding="utf-8-sig") as fh:
        return fh.read()


def toc_files(folder, name):
    out = []
    for line in text(os.path.join(folder, name + ".toc")).splitlines():
        line = line.strip().replace("\\", "/")
        if not line or line.startswith("#"):
            continue
        if line.lower().endswith(".xml"):
            x, d = text(os.path.join(folder, line)), os.path.dirname(line)
            for m in re.finditer(r'<Script\s+file="([^"]+)"', x):
                out.append((d + "/" + m.group(1)).lstrip("/"))
        elif line.lower().endswith(".lua"):
            out.append(line)
    return out


def run(test_path):
    src = text(test_path)
    m = re.match(r"--\s*mods:\s*([\w,]+)", src)
    mods = tuple(m.group(1).split(",")) if m else ()
    L = l51.LuaRuntime(unpack_returned_tuples=True)
    comp = L.eval("function(src, n) local f, e = loadstring(src, n) if not f then error(e, 0) end return f end")
    g = L.globals()
    # (A test's "-- geometry: real" line: the harness works out where frames stand from their anchors,
    # REAL_GEOMETRY, as GloweyGear's Tools/tests/dui/run.py.)
    if re.search(r"^--\s*geometry:\s*real", src, re.M):
        L.execute("REAL_GEOMETRY = true")
    comp(text(os.path.join(HARNESS, "wow.lua")), "@wow.lua")()
    comp(text(os.path.join(HERE, "stand_in.lua")), "@stand_in.lua")()
    g.ADDON_ROOT = ROOT.replace(os.sep, "/")
    call = L.eval("function(f, a, ns, rel) local ok, e = pcall(f, a, ns) if not ok then LOADERR[#LOADERR+1] = rel .. ': ' .. tostring(e) end end")
    L.execute("LOADERR = {} NSOF = {}")

    def addon(folder, name):
        ns = L.eval("{}")
        g.NSOF[name] = ns
        for rel in toc_files(folder, name):
            call(comp(text(os.path.join(folder, rel)), "@" + name + "/" + rel), name, ns, name + "/" + rel)
        L.execute("FireAddonLoaded('%s')" % name)

    # (A "-- daylightui: none" line: this addon alone, on GloweyLib's own look.)
    if not re.search(r"^--\s*daylightui:\s*none", src, re.M):
        addon(os.path.join(ADDONS, "DaylightUI"), "DaylightUI")
    for mod in mods:
        addon(os.path.join(ADDONS, "DaylightUI_" + mod), "DaylightUI_" + mod)
    # (A "-- data: real" line: Glowey's Recipes: Data first, as the client loads it: its Export.lua's global.)
    if re.search(r"^--\s*data:\s*real", src, re.M):
        addon(os.path.join(ROOT, "DaylightRecipes_Data"), "DaylightRecipes_Data")
    addon(ROOT, ADDON)
    loaderr = list(g.LOADERR.values())
    if loaderr:
        raise RuntimeError("files failed to load: " + "; ".join(loaderr))
    return comp(src, "@" + os.path.basename(test_path))()


def main(wanted=None, exit=True):
    if not os.path.exists(os.path.join(ADDONS, "DaylightUI", "DaylightUI.toc")):
        print("SKIP no Daylight UI at %s (set DAYLIGHTUI_ADDONS)" % ADDONS)
        if exit:
            sys.exit(0)
        return 0, 0
    tests = sorted(glob.glob(os.path.join(HERE, "test_*.lua")))
    if wanted:
        names = {w if w.endswith(".lua") else w + ".lua" for w in wanted}
        tests = [t for t in tests if os.path.basename(t) in names]
    failed = 0
    for path in tests:
        name = "dui/" + os.path.basename(path)
        try:
            report = run(path)
            lines = str(report).splitlines()
            summary = next((l for l in lines if re.match(r"^(PASS|FAIL): ", l)), "")
            other = next((l for l in lines if l.startswith("other errors: ")), "other errors: ?")
            if not (summary.startswith("PASS") and other == "other errors: 0"):
                raise RuntimeError("\n" + str(report))
            print("PASS %-24s %s" % (name, summary[6:]))
        except Exception as err:  # a Lua error is a failed test, never a crash of the runner
            failed += 1
            print("FAIL %-24s %s" % (name, err))
    if exit:
        print("%d tests, %d failed" % (len(tests), failed))
        sys.exit(1 if failed else 0)
    return len(tests), failed


if __name__ == "__main__":
    main(sys.argv[1:])
