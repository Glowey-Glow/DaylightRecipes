"""Builds Data/ForeverDB.lua: what ForeverRecipes' tables lack or have wrong, where ForeverDB.net's
data and a second record agree. Only adds rows (one kind of row is a price set right), never takes
one away; loaded last of the data files, so it reads every table as the others left it.

  ns.ForeverDBNpcs     npc -> a record in Npcs' form, added where no data table has the NPC
  ns.ForeverDBVendors  item -> { VendorSellers rows }: a material's vendor the data lacks
  ns.ForeverDBCosts    pattern item -> { [npc] = "N copper" }: a pattern's price set right
  ns.ForeverDBNewCosts pattern item -> { [npc] = "N copper" }: a pattern's price the data lacks

Each row needs ForeverDB.net's data (its addon's NPCs.lua: ns.npcs, ns.sold; GPL-3.0 with a section
7(b) credit, which Data/ForeverDB.lua carries) and a second record that agrees with it:

  NPCs (RANK_NPCS)   an NPC Ranks.lua (Glowey's Recipes) names that no data table places: ForeverDB's
                     record (seen in Forever), where Polestar's Codex places it on the same map within
                     PLACE_NEAR map units. The two Forever trainer guides name it (Ranks.lua's header).
  Vendors            a vendor sighting in game (the SavedVariables of Glowey's Recipes:
                     DaylightRecipesDB.vendors, each { who, unit, map, x, y }: the game's own record
                     of a vendor selling the item, at what price): the NPC is ForeverDB's of that name
                     on that map; the price is the client's BuyPrice (ItemSparse, build CLIENT_BUILD),
                     taken only where the price paid is that price or a reputation discount of it
                     (DISCOUNTS). A vendor the data already lists for the item is left as it is.
                     Summoned vendors (an engineer's Reagent Bot) are left out: they are nowhere.
  Pattern prices     a RecipeVendorCosts price in copper that differs from the client's BuyPrice for
                     the item, where ForeverDB's vendors sell it at that BuyPrice: set to it (the data
                     had a reputation-discounted price someone paid).
  Pattern prices     a pattern Polestar's sources sell at a vendor ("v" or "r" rows) with no price in
  the data lacks     the data (no RecipeVendorCosts row, no copper on Polestar's): the client's
                     BuyPrice, where ForeverDB's addon data sells the item at that same NPC for it.

  Merchant's Favor  (--favor) a pattern a Merchant's Favor vendor sells, which the data prices in
  prices          copper (Polestar's, the client's BuyPrice: never asked): ForeverDB.net's item page
                  names the count at that vendor (favor-evidence.csv: item, npc, favor, url), and
                  both the game's records back it: ForeverDB's addon data sells the item there for 0
                  copper, and the client's ItemExtendedCost has a Merchant's Favor cost (CurrencyTypes)
                  of that count with no money in it. Set as "N Merchant's Favor" in RecipeVendorCosts
                  (where ForeverRecipes keeps its own favor prices), the copper taken off Polestar's row.

  ns.ForeverDBFavor  pattern item -> { [npc] = "N Merchant's Favor" }

Left out on purpose (one source only, or the sources disagree): ForeverDB's vendors and pattern
sellers no sighting confirms, and trainer rows (ForeverDB's addon data counts trainers, it doesn't
name them).

Run from the DaylightRecipes_Data folder:

	python -I Tools/foreverdb.py <ForeverDB addon folder> --sv <SavedVariables\\DaylightRecipes.lua>
		--db2 <client CSV folder> [--favor <favor-evidence.csv>] [--addons <AddOns folder>] [--report FILE]

(The ForeverDB addon: https://foreverdb.net/downloads/addon-manifest.json. --db2: the folder
Tools/client.py --fetch fills, with ItemSparse.csv. --addons: where Polestar_Codex is. Every input is
read as text, never run.)
"""
import csv, os, re, sys, collections

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import polestar as P  # noqa: E402  (its Lua table reader and Codex decoder)

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, 'Data', 'ForeverDB.lua')
CLIENT_BUILD = '1.60.1.71309'
CREDIT = '-- Data: ForeverDB.net (https://foreverdb.net). Reuse requires this credit (GPL-3.0 section 7(b)).'
PLACE_NEAR = 1.0
# What a vendor's price can be off the full one: none, or 10% from Honored on (Glowey's Recipes'
# Calc.lua DISCOUNT: the SavedVariables' 329 sightings show only the full price and 0.9 of it).
DISCOUNTS = (1.0, 0.9)
SUMMONED = ('Reagent Bot', 'Repair Bot', 'Field Repair Bot', 'Portable Repair Bot', 'Jeeves')
# NPCs Ranks.lua names that the data doesn't place (npc -> why Ranks.lua names it).
RANK_NPCS = {
	3009: 'Bena Winterhoof: Journeyman Alchemy (Ranks.lua)',
}


def arg(argv, name):
	if name in argv:
		i = argv.index(name)
		v = argv[i + 1]
		del argv[i:i + 2]
		return v
	return None


def credited(path):
	with open(path, encoding='utf-8') as f:
		first = f.readline()
	if 'Data: ForeverDB.net' not in first:
		raise SystemExit('%s: no ForeverDB.net credit line: not its addon data' % path)


def sv_vendors(path):
	"""Every vendor sighting in the SavedVariables: (item, who, unit price, map, x, y)."""
	s = open(path, encoding='utf-8', errors='replace').read()
	m = re.search(r'^DaylightRecipesDB = \{', s, re.M)
	if not m:
		raise SystemExit('%s: no DaylightRecipesDB' % path)
	p = P.Parser(P.tokens(s[m.end() - 1:]))
	p.take()
	db = p.table()
	out = []

	def walk(t):
		if not isinstance(t, dict):
			return
		v = t.get('vendors')
		if isinstance(v, dict):
			for rules, items in v.items():
				if isinstance(items, dict):
					for item, rec in items.items():
						if isinstance(rec, dict) and isinstance(item, int) and rec.get('who') and rec.get('unit'):
							out.append((item, rec['who'], rec['unit'], rec.get('map'), rec.get('x'), rec.get('y')))
		for k, sub in t.items():
			if k != 'vendors' and isinstance(sub, dict):
				walk(sub)
	walk(db)
	return out


def client_items(folder):
	csv.field_size_limit(10 ** 9)
	out = {}
	with open(os.path.join(folder, 'ItemSparse.csv'), encoding='utf-8') as f:
		for r in csv.DictReader(f):
			out[int(r['ID'])] = (int(r['BuyPrice']), max(1, int(r['VendorStackCount'] or 1)), r['Display_lang'])
	return out


def client_favor(folder):
	"""The Merchant's Favor counts the client's ItemExtendedCost holds with no money: { count }."""
	csv.field_size_limit(10 ** 9)
	with open(os.path.join(folder, 'CurrencyTypes.csv'), encoding='utf-8') as f:
		ids = {int(r['ID']) for r in csv.DictReader(f) if r['Name_lang'] == "Merchant's Favor"}
	counts = set()
	with open(os.path.join(folder, 'ItemExtendedCost.csv'), encoding='utf-8') as f:
		for r in csv.DictReader(f):
			if int(r['Money'] or 0) != 0:
				continue
			for k in range(5):
				cid = r.get('CurrencyID_%d' % k)
				if cid and int(cid) in ids and int(r['CurrencyCount_%d' % k] or 0) > 0:
					counts.add(int(r['CurrencyCount_%d' % k]))
	return counts


def q(s):
	return '"' + (s or '').replace('\\', '\\\\').replace('"', '\\"') + '"'


def coord(v):
	return ('%.1f' % v).rstrip('0').rstrip('.') if isinstance(v, float) else str(v)


def main(argv):
	report = arg(argv, '--report')
	sv, db2, favor = arg(argv, '--sv'), arg(argv, '--db2'), arg(argv, '--favor')
	addons = arg(argv, '--addons') or r'D:\World of Warcraft\_forever_\Interface\AddOns'
	if not argv or not sv or not db2:
		raise SystemExit(__doc__)
	fdb_dir = argv[0]
	credited(os.path.join(fdb_dir, 'NPCs.lua'))
	fdb = P.lua_tables(os.path.join(fdb_dir, 'NPCs.lua'), ('npcs', 'sold'))
	fnpcs, sold = fdb['npcs'], fdb['sold']

	data = {}
	for f, names in (('Npcs.lua', ('Npcs',)), ('Polestar.lua', ('PolestarNpcs',)), ('Corrections.lua', ('CorrectionNpcs',)),
			('Sources.lua', ('VendorSellers', 'RecipeVendorCosts')), ('Polestar.lua', ('PolestarSources', 'FactionVendors'))):
		data.update(P.lua_tables(os.path.join(ROOT, 'Data', f), names))
	placed = set(data['Npcs']) | set(data.get('PolestarNpcs') or {}) | set(data.get('CorrectionNpcs') or {})
	zone = {}
	for rec in list(data['Npcs'].values()) + list((data.get('PolestarNpcs') or {}).values()):
		for loc in P.as_list(rec)[2:]:
			loc = P.as_list(loc)
			if len(loc) >= 2 and isinstance(loc[1], int) and loc[0]:
				zone.setdefault(loc[1], loc[0])
	items = client_items(db2)
	notes = collections.defaultdict(list)
	npcs_out, vendors_out, costs_out = {}, collections.defaultdict(dict), collections.defaultdict(dict)

	def fdb_npc(i):
		r = P.as_list(fnpcs.get(i))
		if len(r) < 7:
			return None
		return {'name': r[0], 'title': r[1], 'map': r[2], 'x': r[3], 'y': r[4], 'side': r[5] or None, 'seen': r[6] == 1}

	def record(i, name, side, mp, x, y):
		if not zone.get(mp):
			return None
		return '{%s,%s,{%s,%d,%s,%s}}' % (q(name), q(side) if side in ('A', 'H') else 'false', q(zone[mp]), mp, coord(x), coord(y))

	# 1. NPCs Ranks.lua names.
	cx = None
	for i, why in sorted(RANK_NPCS.items()):
		if i in placed:
			notes['npc: already in the data'].append('%d %s' % (i, why))
			continue
		f = fdb_npc(i)
		if not f or not f['seen']:
			notes['npc left out: ForeverDB has no Forever sighting'].append('%d %s' % (i, why))
			continue
		if cx is None:
			P.CODEX = os.path.join(addons, 'Polestar_Codex')
			cx = P.load_codex()
		rec = cx.get('npc', {}).get('recs', {}).get(i)
		spawns = P.decode_npc(rec)['spawns'] if rec is not None else []
		near = [s for s in spawns if s[0] == f['map'] and abs(s[1] - f['x']) <= PLACE_NEAR and abs(s[2] - f['y']) <= PLACE_NEAR]
		if not near:
			notes['npc left out: Polestar places it elsewhere or not at all'].append('%d %s' % (i, why))
			continue
		r = record(i, f['name'], f['side'], f['map'], f['x'], f['y'])
		if r:
			npcs_out[i] = r
			placed.add(i)
			notes['npc added (ForeverDB, Polestar within %.1f)' % PLACE_NEAR].append('%d %s at %s %s,%s' % (i, f['name'], f['map'], f['x'], f['y']))

	# 2. Material vendors the game showed.
	by_name = collections.defaultdict(list)
	for i in fnpcs:
		f = fdb_npc(i)
		if f:
			by_name[(f['name'], f['map'])].append(i)
	have = collections.defaultdict(set)
	for item, rows in (data['VendorSellers'] or {}).items():
		for row in P.as_list(rows):
			if isinstance(row, dict) and row.get('npc'):
				have[item].add(row['npc'])
	seen_rows = set()
	for item, who, unit, mp, x, y in sorted(sv_vendors(sv), key=lambda r: (r[0], r[1])):
		if who in SUMMONED:
			continue
		ids = by_name.get((who, mp)) or []
		if len(ids) != 1:
			notes['vendor left out: no single ForeverDB NPC of that name on that map'].append('%d %s (map %s)' % (item, who, mp))
			continue
		npc = ids[0]
		if npc in have[item] or (item, npc) in seen_rows:
			continue
		seen_rows.add((item, npc))
		if item not in items or items[item][0] <= 0:
			notes['vendor left out: the client has no price'].append('%d %s' % (item, who))
			continue
		price, stack, iname = items[item]
		paid = unit * stack
		if not any(abs(paid - price * d) <= max(1, price * 0.01) for d in DISCOUNTS):
			notes['vendor left out: price seen is no discount of the client\'s'].append('%d %s %s: seen %s, client %d' % (item, iname, who, paid, price))
			continue
		f = fdb_npc(npc)
		row = {'npc': npc, 'price': price, 'stack': stack}
		if f['side'] in ('A', 'H'):
			row['faction'] = f['side']
		vendors_out[item][npc] = row
		if npc not in placed:
			r = record(npc, f['name'], f['side'], mp, round(x, 1), round(y, 1))
			if r:
				npcs_out[npc] = r
				placed.add(npc)
		notes['vendor added (seen in game, client price)'].append('%d %s: %s (%d) %d copper a stack of %d' % (item, iname, who, npc, price, stack))

	# 3. Pattern prices.
	fdb_price = {}
	for item, flat in sold.items():
		flat = P.as_list(flat)
		prices = {flat[k + 1] for k in range(0, len(flat) - 3, 4)}
		if len(prices) == 1:
			fdb_price[item] = prices.pop()
	for item, costs in sorted((data['RecipeVendorCosts'] or {}).items()):
		if not isinstance(costs, dict) or item not in items:
			continue
		buy = items[item][0]
		for npc, text in sorted(costs.items()):
			m = re.fullmatch(r'(\d+) copper', text or '')
			if not m or int(m.group(1)) == buy or buy <= 0:
				continue
			if fdb_price.get(item) == buy:
				costs_out[item][npc] = '%d copper' % buy
				notes['pattern price set right (client = ForeverDB)'].append('%d %s at %d: %s -> %d copper' % (item, items[item][2], npc, text, buy))
			else:
				notes['pattern price left: client and ForeverDB disagree'].append('%d %s at %d: ours %s, client %d, ForeverDB %s' % (
					item, items[item][2], npc, text, buy, fdb_price.get(item)))

	# 3b. Pattern prices the data lacks.
	new_out = collections.defaultdict(dict)
	at_npc = {}
	for item, flat in sold.items():
		flat = P.as_list(flat)
		at_npc[item] = {flat[k]: flat[k + 1] for k in range(0, len(flat) - 3, 4)}
	rvc = data.get('RecipeVendorCosts') or {}
	for item, srcs in sorted((data.get('PolestarSources') or {}).items()):
		if item not in items or items[item][0] <= 0:
			continue
		buy = items[item][0]
		for x in P.as_list(srcs):
			x = P.as_list(x)
			if not x or x[0] not in ('v', 'r'):
				continue
			npc = x[1] if x[0] == 'v' else (x[3] if len(x) > 3 else None)
			if not isinstance(npc, int):
				continue
			if x[0] == 'v' and len(x) > 2 and isinstance(x[2], int) and x[2] > 0:
				continue
			# (An "r" row with no NPC: the faction's vendors, Polestar's FactionVendors.)
			who = [npc] if npc else [n for n in P.as_list((data.get('FactionVendors') or {}).get(x[1]) or []) if isinstance(n, int)]
			for npc in who:
				if isinstance(rvc.get(item), dict) and npc in rvc[item]:
					continue
				if at_npc.get(item, {}).get(npc) == buy:
					new_out[item][npc] = '%d copper' % buy
					notes['pattern price added (client BuyPrice = ForeverDB at that vendor)'].append('%d %s at %d: %d copper' % (item, items[item][2], npc, buy))
				else:
					notes['pattern price still missing (ForeverDB has no matching sale there)'].append('%d %s at %d: client %d, ForeverDB %s' % (
						item, items[item][2], npc, buy, at_npc.get(item, {}).get(npc)))

	# 4. Merchant's Favor prices.
	favor_out = collections.defaultdict(dict)
	if favor:
		counts = client_favor(db2)
		zero = {}
		for item, flat in sold.items():
			flat = P.as_list(flat)
			zero[item] = {flat[k] for k in range(0, len(flat) - 3, 4) if flat[k + 1] == 0}
		polestar_v = collections.defaultdict(set)
		for item, srcs in (data.get('PolestarSources') or {}).items():
			for x in P.as_list(srcs):
				x = P.as_list(x)
				if x and x[0] == 'v' and len(x) > 2 and isinstance(x[2], int) and x[2] > 0:
					polestar_v[item].add(x[1])
		with open(favor, encoding='utf-8') as f:
			for r in csv.DictReader(f):
				item, npc, n = int(r['item']), int(r['npc']), int(r['favor'])
				name = items.get(item, (0, 0, str(item)))[2]
				if npc not in polestar_v.get(item, ()):
					notes['favor left out: no copper price of the data\'s at that vendor'].append('%d %s at %d' % (item, name, npc))
				elif npc not in zero.get(item, ()):
					notes['favor left out: ForeverDB\'s addon data has no 0-copper sale there'].append('%d %s at %d' % (item, name, npc))
				elif n not in counts:
					notes['favor left out: no Merchant\'s Favor cost of that count in the client'].append('%d %s at %d: %d' % (item, name, npc, n))
				else:
					favor_out[item][npc] = "%d Merchant's Favor" % n
					notes['favor price set (ForeverDB.net item page, 0 copper in its addon data, client cost)'].append(
						'%d %s at %d: %d' % (item, name, npc, n))

	L = []
	w = L.append
	w('-- Generated by Tools/foreverdb.py; do not edit.')
	w('-- What ForeverRecipes\' tables lack or price wrong, where ForeverDB.net\'s data and a second record')
	w('-- agree: NPCs Glowey\'s Recipes\' ranks name (ForeverDB.net, placed alike by Polestar\'s Codex),')
	w('-- material vendors seen selling in the game (the NPC ForeverDB.net\'s, the price the game client\'s,')
	w('-- build %s), and pattern prices where the client and ForeverDB.net agree.' % CLIENT_BUILD)
	w(CREDIT)
	w('-- Game data and assets retain their respective rights.')
	w('local _, ns = ...')
	w('')
	w('-- NPC -> a record in ns.Npcs\' form: { name, faction or false, { zone, uiMapID, x, y } }.')
	w('ns.ForeverDBNpcs = {')
	for i in sorted(npcs_out):
		w('[%d]=%s,' % (i, npcs_out[i]))
	w('}')
	w('-- Item -> { ns.VendorSellers rows }: price in copper a stack of `stack` (the full price).')
	w('ns.ForeverDBVendors = {')
	for item in sorted(vendors_out):
		rows = []
		for npc in sorted(vendors_out[item]):
			r = vendors_out[item][npc]
			rows.append('{' + ','.join('["%s"]=%s' % (k, q(v) if isinstance(v, str) else v) for k, v in sorted(r.items())) + '}')
		w('[%d]={%s},' % (item, ','.join(rows)))
	w('}')
	w('-- Pattern item -> { [npc] = price text }, over ns.RecipeVendorCosts\' rows for the same vendor.')
	w('ns.ForeverDBCosts = {')
	for item in sorted(costs_out):
		w('[%d]={%s},' % (item, ','.join('[%d]=%s' % (n, q(t)) for n, t in sorted(costs_out[item].items()))))
	w('}')
	w('-- Pattern item -> { [npc] = price text }: a pattern\'s price at a vendor the data has none for.')
	w('ns.ForeverDBNewCosts = {')
	for item in sorted(new_out):
		w('[%d]={%s},' % (item, ','.join('[%d]=%s' % (n, q(t)) for n, t in sorted(new_out[item].items()))))
	w('}')
	w('-- Pattern item -> { [npc] = "N Merchant\'s Favor" }: what a Merchant\'s Favor vendor asks, in place of a copper price.')
	w('ns.ForeverDBFavor = {')
	for item in sorted(favor_out):
		w('[%d]={%s},' % (item, ','.join('[%d]=%s' % (n, q(t)) for n, t in sorted(favor_out[item].items()))))
	w('}')
	w('')
	w('-- Into the data\'s own tables: NPCs and vendors only where the data has none, prices over the same vendor\'s.')
	w('if type(ns.Npcs) == "table" then')
	w('\tfor id, rec in pairs(ns.ForeverDBNpcs) do')
	w('\t\tif ns.Npcs[id] == nil then ns.Npcs[id] = rec end')
	w('\tend')
	w('end')
	w('if type(ns.VendorSellers) == "table" then')
	w('\tfor item, rows in pairs(ns.ForeverDBVendors) do')
	w('\t\tlocal list = ns.VendorSellers[item]')
	w('\t\tif type(list) ~= "table" then list = {} ns.VendorSellers[item] = list end')
	w('\t\tfor _, row in ipairs(rows) do')
	w('\t\t\tlocal there')
	w('\t\t\tfor _, v in ipairs(list) do')
	w('\t\t\t\tif type(v) == "table" and v.npc == row.npc then there = true end')
	w('\t\t\tend')
	w('\t\t\tif not there then list[#list + 1] = row end')
	w('\t\tend')
	w('\tend')
	w('end')
	w('if type(ns.RecipeVendorCosts) == "table" then')
	w('\tfor item, costs in pairs(ns.ForeverDBCosts) do')
	w('\t\tlocal t = ns.RecipeVendorCosts[item]')
	w('\t\tif type(t) == "table" then')
	w('\t\t\tfor npc, text in pairs(costs) do')
	w('\t\t\t\tif t[npc] ~= nil then t[npc] = text end')
	w('\t\t\tend')
	w('\t\tend')
	w('\tend')
	w('end')
	w('if type(ns.RecipeVendorCosts) == "table" then')
	w('\tfor item, costs in pairs(ns.ForeverDBNewCosts) do')
	w('\t\tlocal t = ns.RecipeVendorCosts[item]')
	w('\t\tif type(t) ~= "table" then t = {} ns.RecipeVendorCosts[item] = t end')
	w('\t\tfor npc, text in pairs(costs) do')
	w('\t\t\tif t[npc] == nil then t[npc] = text end')
	w('\t\tend')
	w('\tend')
	w('end')
	w('for item, costs in pairs(ns.ForeverDBFavor) do')
	w('\tif type(ns.RecipeVendorCosts) == "table" then')
	w('\t\tlocal t = ns.RecipeVendorCosts[item]')
	w('\t\tif type(t) ~= "table" then t = {} ns.RecipeVendorCosts[item] = t end')
	w('\t\tfor npc, text in pairs(costs) do t[npc] = text end')
	w('\tend')
	w('\tif type(ns.MerchantFavorItems) == "table" then ns.MerchantFavorItems[item] = true end')
	w('\tfor _, s in ipairs(type(ns.PolestarSources) == "table" and ns.PolestarSources[item] or {}) do')
	w('\t\tif type(s) == "table" and s[1] == "v" and costs[s[2]] then s[3] = 0 end')
	w('\tend')
	w('end')
	w('ns.ForeverDBNpcs, ns.ForeverDBVendors, ns.ForeverDBCosts, ns.ForeverDBNewCosts, ns.ForeverDBFavor = nil, nil, nil, nil, nil')
	with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
		f.write('\n'.join(L) + '\n')

	R = ['%d NPCs, %d vendor rows (%d items), %d pattern prices, %d added, %d Merchant\'s Favor prices (%s)' % (len(npcs_out),
		sum(len(v) for v in vendors_out.values()), len(vendors_out), sum(len(v) for v in costs_out.values()),
		sum(len(v) for v in new_out.values()),
		sum(len(v) for v in favor_out.values()), os.path.relpath(OUT, ROOT))]
	for k in sorted(notes):
		R.append('  %-72s %d' % (k, len(notes[k])))
	print('\n'.join(R))
	if report:
		with open(report, 'w', encoding='utf-8') as f:
			f.write('\n'.join(R) + '\n')
			for k in sorted(notes):
				f.write('\n== %s\n' % k)
				for n in notes[k]:
					f.write('  %s\n' % n)


if __name__ == '__main__':
	main(sys.argv[1:])
