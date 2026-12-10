"""Offline tests for Glowey's Recipes: the shop strips and the rules of buying and learning,
Professionally Lost's retirement (Retire.lua), what shows at login and in which order, and the window (its rules, and
its real files run end to end on a strict stand-in for the game).

    python -I Tools/tests/run.py                every Tools/tests/test_*.lua
    python -I Tools/tests/run.py test_buying    one test (name with or without .lua)
    python -I Tools/tests/run.py dui/test_tour  one of the tests on Daylight UI's real code (Tools/tests/dui)

Each test runs in a fresh Lua 5.1 state (lupa): Tools/tests/mocks.lua (a strict vendor and trainer,
vendors that close and open under a run, bags that fill late, Professionally Lost's saved
variables (read only), timers the test plays forward), then the plugin's own files listed in FILES,
unchanged, then the test file. A test made of cases (T.case) runs them all and names every one
that fails, so a run against an older file shows each rule it breaks. A test passes when it returns its "ok, N checks"
line; any Lua error fails it. Needs `pip install lupa`. Left out of the zip players download
(.pkgmeta ignores Tools).
"""
import glob
import os
import sys

import lupa.lua51 as l51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ADDON = "DaylightRecipes"
# The files under test, in the order the .toc loads them. The rest of the plugin is stood in for
# by mocks.lua's Bootstrap. GloweyLib's shared services (Libs/GloweyLib, a junction to the library's
# repo) are the real ones: ns.Locale, ns.Text, ns.Items, ns.Settings, ns.AH.
FILES = ["Libs/GloweyLib/Locale.lua", "Locales/Locales.lua", "Libs/GloweyLib/Text.lua", "Libs/GloweyLib/Items.lua",
         "Libs/GloweyLib/Settings.lua", "Libs/GloweyLib/AH.lua",
         "Calc.lua", "Prices.lua", "Shop.lua"]


def _thread_clock():
    """Seconds of CPU this thread has run, for the tests' timing bounds (mocks.lua T.Clock), or None.
    os.clock is wall time on Windows, so a busy machine (other suites, the game) read as a slow job:
    test_gatherloop's and test_gatherterrain's bounds were flaky (2026-12-10). QueryThreadCycleTime
    counts only while this thread runs; its rate is taken once against perf_counter, the fastest of 5
    short busy waits (a wait that was paused counts fewer cycles, so the fastest is the true rate)."""
    if os.name != "nt":
        return None
    try:
        import ctypes
        import time
        k32 = ctypes.windll.kernel32
        k32.GetCurrentThread.restype = ctypes.c_void_p
        cyc = ctypes.c_uint64()

        def cycles():
            k32.QueryThreadCycleTime(ctypes.c_void_p(k32.GetCurrentThread()), ctypes.byref(cyc))
            return cyc.value
        rate = 0.0
        for _ in range(5):
            c0, t0 = cycles(), time.perf_counter()
            while time.perf_counter() - t0 < 0.01:
                pass
            rate = max(rate, (cycles() - c0) / (time.perf_counter() - t0))
        if rate <= 0:
            return None
        return lambda: cycles() / rate
    except Exception:  # no such call: the tests fall back to os.clock
        return None


THREAD_CLOCK = _thread_clock()


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def toc_order():
    """The FILES as the .toc orders them, so a test run fails when one is dropped from it."""
    listed = []
    for line in read(os.path.join(ROOT, ADDON + ".toc")).splitlines():
        line = line.strip().replace("\\", "/")
        if line and not line.startswith("#"):
            listed.append(line)
    missing = [f for f in FILES if f not in listed]
    if missing:
        raise RuntimeError("not in the .toc: " + ", ".join(missing))
    return sorted(FILES, key=listed.index)


def run(test_path):
    rt = l51.LuaRuntime()
    load = rt.eval("function(src, name) local f, e = loadstring(src, name) if not f then error(e, 0) end return f end")
    load(read(os.path.join(HERE, "mocks.lua")), "@mocks.lua")()
    rt.execute("NS = {} Bootstrap(NS)")
    # For a test that loads a file of the plugin itself (test_window_state.lua: WindowState.lua).
    rt.globals()["ADDON_ROOT"] = ROOT.replace(os.sep, "/")
    if THREAD_CLOCK:
        rt.globals()["THREAD_CLOCK"] = THREAD_CLOCK
    call = rt.eval("function(f, addon) return f(addon, NS) end")
    for rel in toc_order():
        call(load(read(os.path.join(ROOT, rel)), "@" + rel), ADDON)
    # (mocks.lua's AfterLoad: the real Calc.lua reads its prices from the tests' world.)
    rt.execute("if AfterLoad then AfterLoad(NS) end")
    return load(read(test_path), "@" + os.path.basename(test_path))()


def main():
    wanted = sys.argv[1:]
    tests = sorted(glob.glob(os.path.join(HERE, "test_*.lua")))
    if wanted:
        names = {w if w.endswith(".lua") else w + ".lua" for w in wanted}
        tests = [t for t in tests if os.path.basename(t) in names]
    failed = 0
    for path in tests:
        name = os.path.basename(path)
        try:
            result = run(path)
            if not (isinstance(result, str) and result.startswith("ok")):
                raise RuntimeError("the test did not return its ok line (got %r)" % (result,))
            print("PASS %-24s %s" % (name, result))
        except Exception as err:  # a Lua error is a failed test, never a crash of the runner
            failed += 1
            print("FAIL %-24s %s" % (name, err))
    # (Then the tests on Daylight UI's real code, Tools/tests/dui: SKIP without it installed. Only
    # with no test named, or one of theirs named "dui/...".)
    duiWanted = [w[4:] for w in wanted if w.startswith("dui/")]
    count = len(tests)
    if not wanted or duiWanted:
        sys.path.insert(0, os.path.join(HERE, "dui"))
        import run as dui  # noqa: E402  (Tools/tests/dui/run.py)
        n, f = dui.main(duiWanted, exit=False)
        count, failed = count + n, failed + f
    # (Then Glowey's Recipes: Profit's own tests, DaylightRecipesProfit/Tools/tests, kept in this repo
    # since 5.1.0: only with no test named. Its runner prints its own PASS/FAIL lines.)
    profit = os.path.join(ROOT, "DaylightRecipesProfit", "Tools", "tests", "run.py")
    if not wanted and os.path.exists(profit):
        import subprocess  # noqa: E402
        p = subprocess.run([sys.executable, "-I", profit], cwd=os.path.dirname(os.path.dirname(os.path.dirname(profit))),
                           capture_output=True, text=True, encoding="utf-8", errors="replace")
        out = p.stdout + p.stderr
        for line in out.splitlines():
            if line.startswith(("PASS", "FAIL")):
                print(line.replace("PASS ", "PASS profit/", 1).replace("FAIL ", "FAIL profit/", 1))
                count += 1
                failed += line.startswith("FAIL")
        if p.returncode != 0 and not any(l.startswith("FAIL") for l in out.splitlines()):
            failed += 1
            print("FAIL profit/run.py            " + (out.strip().splitlines() or ["no output"])[-1])
    print("%d tests, %d failed" % (count, failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
