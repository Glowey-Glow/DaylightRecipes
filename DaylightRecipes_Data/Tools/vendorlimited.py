"""Builds Data/VendorLimited.lua: which vendors sell a recipe's item (a pattern, or a material) in
limited stock, and how many at most. Run from the DaylightRecipes_Data folder with CMaNGOS classic-db's
full dump (https://github.com/cmangos/classic-db, Full_DB/ClassicDB_*.sql.gz, GPL-3.0):

	python -I Tools/vendorlimited.py <ClassicDB_1_12_1_zNNNN.sql.gz> [--report FILE]

Two sources, both needed for a row (the route treats a limited pattern as a candidate with an "or"
row, never as a stock it can buy without end):
- CMaNGOS classic-db: npc_vendor (entry, item, maxcount > 0) and npc_vendor_template through
  creature_template.VendorTemplateId: the vendor sells at most maxcount, restocked over time.
- ForeverRecipes' Data/Sources.lua (built from ForeverDB.app, with places from ForeverDB.net): the
  same vendor sells the same item on Forever (ns.Sellers for patterns, ns.VendorSellers for
  materials). A CMaNGOS row whose vendor ForeverRecipes doesn't list for the item is left out
  (Forever moved or dropped it).
Facts only (ids and counts); the dump's comments and names are never written.
"""
import gzip, os, re, sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from proflost import tables, read  # noqa: E402  (the same Lua literal reader, never runs Lua)

ROOT = os.path.dirname(HERE)
ARGS = sys.argv[1:]
REPORT = ARGS[ARGS.index('--report') + 1] if '--report' in ARGS else None
DUMP = next((a for a in ARGS if not a.startswith('--') and a != REPORT), None)
report = []


def say(line):
	report.append(line)
	print(line)


ROW = re.compile(r"\(([^()]*?)\)")


def sql_rows(text, table):
	"""Every row of `INSERT INTO `table` VALUES (...),(...);` as lists of raw strings."""
	out = []
	for m in re.finditer(r"INSERT INTO `%s` VALUES (.*?);\n" % re.escape(table), text, re.S):
		body = m.group(1)
		# (Rows are "(a,b,'text, with (parens)')": split on the top-level commas of each row.)
		i, n = 0, len(body)
		while i < n:
			if body[i] != '(':
				i += 1
				continue
			j, row, cur, q = i + 1, [], [], False
			while j < n:
				c = body[j]
				if q:
					if c == '\\':
						cur.append(body[j:j + 2])
						j += 2
						continue
					if c == "'":
						q = False
					cur.append(c)
				elif c == "'":
					q = True
					cur.append(c)
				elif c == ',':
					row.append(''.join(cur))
					cur = []
				elif c == ')':
					row.append(''.join(cur))
					break
				else:
					cur.append(c)
				j += 1
			out.append(row)
			i = j + 1
	return out


def columns(text, table):
	m = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % re.escape(table), text, re.S)
	return [c for c in re.findall(r"^\s*`(\w+)`", m.group(1), re.M)] if m else []


def main():
	if not DUMP:
		sys.exit('pass CMaNGOS classic-db\'s Full_DB dump (.sql.gz)')
	with gzip.open(DUMP, 'rt', encoding='utf-8', errors='replace') as fh:
		text = fh.read()
	src = read(os.path.join(ROOT, 'Data', 'Sources.lua'))
	found = {name: t for name, _, t in tables(src) if name in ('Sellers', 'VendorSellers')}
	forever = {}
	for item, npcs in found.get('Sellers', {}).items():
		for npc in npcs:
			if isinstance(npc, int):
				forever.setdefault(item, set()).add(npc)
	for item, rows in found.get('VendorSellers', {}).items():
		for r in rows:
			if isinstance(r, dict) and isinstance(r.get('npc'), int):
				forever.setdefault(item, set()).add(r['npc'])
	say('ForeverRecipes: %d items with a Forever vendor' % len(forever))

	limited = {}                 # (npc, item) -> maxcount
	restock = {}                 # (npc, item) -> incrtime (seconds between restocks)
	for row in sql_rows(text, 'npc_vendor'):
		npc, item, most = int(row[0]), int(row[1]), int(row[2])
		if most > 0:
			limited[(npc, item)] = most
			restock[(npc, item)] = int(row[3] or 0)
	direct = len(limited)
	ctcols = columns(text, 'creature_template')
	te, tv = ctcols.index('Entry'), ctcols.index('VendorTemplateId')
	by_template = {}
	for row in sql_rows(text, 'creature_template'):
		t = int(row[tv] or 0)
		if t:
			by_template.setdefault(t, []).append(int(row[te]))
	for row in sql_rows(text, 'npc_vendor_template'):
		t, item, most = int(row[0]), int(row[1]), int(row[2])
		if most > 0:
			for npc in by_template.get(t, ()):
				if (npc, item) not in limited:
					limited[(npc, item)] = most
					restock[(npc, item)] = int(row[3] or 0)
	say('CMaNGOS: %d limited (vendor, item) rows (%d direct, %d through vendor templates)'
		% (len(limited), direct, len(limited) - direct))

	out, dropped, every = {}, 0, {}
	for (npc, item), most in limited.items():
		if item not in forever:
			continue
		if npc in forever[item]:
			out.setdefault(item, {})[npc] = most
			if restock.get((npc, item), 0) > 0:
				every.setdefault(item, []).append(restock[(npc, item)])
		else:
			dropped += 1
	say('kept: %d items, %d vendors rows; left out (vendor not on ForeverRecipes\' list for the item): %d'
		% (len(out), sum(len(v) for v in out.values()), dropped))

	lines = [
		"-- Glowey's Recipes: Data (GPL-3.0-only, LICENSE.md). Generated by Tools/vendorlimited.py; do not edit by hand.",
		"-- Limited stock from CMaNGOS classic-db (https://github.com/cmangos/classic-db, GPL-3.0): npc_vendor and",
		"-- npc_vendor_template maxcount; kept only where ForeverRecipes' Data/Sources.lua (by Ismail, GPL-3.0,",
		"-- from ForeverDB.app) lists the same vendor for the item on Forever.",
		"-- Data: ForeverDB.net (https://foreverdb.net). Reuse requires this credit (GPL-3.0 section 7(b)).",
		"-- item -> { [vendor npc] = most it holds at once }; VendorRestock: item -> { fastest, slowest } seconds",
		"-- between restocks (incrtime) across those vendors.",
		"local _, ns = ...",
		"",
		"ns.VendorLimited = {",
	]
	for item in sorted(out):
		parts = ', '.join('[%d] = %d' % (npc, out[item][npc]) for npc in sorted(out[item]))
		lines.append('\t[%d] = { %s },' % (item, parts))
	lines.append('}')
	lines.append('')
	lines.append('ns.VendorRestock = {')
	for item in sorted(every):
		lo, hi = min(every[item]), max(every[item])
		lines.append('	[%d] = { %d, %d },' % (item, lo, hi))
	lines.append('}')
	path = os.path.join(ROOT, 'Data', 'VendorLimited.lua')
	with open(path, 'w', encoding='utf-8', newline='\n') as fh:
		fh.write('\n'.join(lines) + '\n')
	say('wrote Data/VendorLimited.lua (%d KB)' % (os.path.getsize(path) // 1024 + 1))
	if REPORT:
		with open(REPORT, 'w', encoding='utf-8') as fh:
			fh.write('\n'.join(report) + '\n')


if __name__ == '__main__':
	main()
