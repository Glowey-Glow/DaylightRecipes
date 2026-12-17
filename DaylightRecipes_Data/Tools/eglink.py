"""Builds Data/EGLink.lua: the recipe sources players' own game windows show on WoW Forever that our tables
lack: trainers, vendors (with their price), drops, quest rewards, quests that teach a recipe, containers,
objects. Only adds; never takes a source away or changes one we have (skills and fees we have: fixes.py).
And the stock players saw vendors sell materials and tools in (ns.VendorStock, ns.VendorUnlimited,
ns.VendorStockFloor: routes research 2026-12-16, vendor-stock/FINDINGS.md).

Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0:
https://github.com/JIVESCORP/eg-link-output-wowf (data/wowf/<build>/*.json, every build read).

Into the table each reader already takes the item's sources from: ForeverRecipes' (Sellers, Drops,
QuestRewards) when it has the item, else Polestar's (PolestarSources), which Where.lua reads only then.

NPCs we have no record of: name, side and place from EG Link; for one only looted, the name and spawns of
TrinityCore's Forever world database (ForeverCore, GPL-2.0-or-later), in the zone players recorded NPCs around it in (checked on 797 NPCs
we place already: 788 in the same zone).
Left out: what a summoned bot sells (SUMMONED: it is nowhere), and an NPC with no English name.

Run from the DaylightRecipes_Data folder:

	py -I Tools/eglink.py <eg-link-output-wowf folder> --tdb <TDB_full_world_forever_*.sql> --db2 <client CSV folder>
"""
import collections, csv, glob, json, os, re, sys
import lupa.lua51 as l51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'Data', 'EGLink.lua')
SUMMONED = ('Reagent Bot', 'Repair Bot', 'Field Repair Bot', 'Portable Repair Bot', 'Jeeves')
NEAR = 400                           # yards: how far a recorded place tells a spawn's zone
FAVOR = 3402                         # the Merchant's Favor currency a price names (RecipeVendorCosts' words)
# (Before 2026-12-14 this was item 254432, which is the Carved Centaur Totem: the Desolace centaurs'
# currency, not Merchant's Favor. A price in an item is written as its English name and listed in
# ns.CostItems, so Calc.CostText shows the game's own name for it.)
SIDE = {'Alliance': 'A', 'Horde': 'H'}
EXTRA_ITEMS = (2901, 7005, 12207, 7974, 8932)   # Mining Pick, Skinning Knife; Giant Egg, Zesty Clam Meat, Alterac Swiss
MASK = {'55155555b1354c4d': 'A', 'aa2aaaaa4e0ab3b2': 'H'}   # a quest's raceMask: one side's races
# Learned with the profession (SkillLineAbility AcquireMethod 1), in no trainer window though their
# trainers were opened, and known by characters with the profession: our data listed trainers only.
AUTOMATIC = (3915, 7428, 12044)


def plain(v):
	if l51.lua_type(v) != 'table':
		return v
	d = {k: plain(x) for k, x in v.items()}
	n = len(d)
	return [d[i] for i in range(1, n + 1)] if n and set(d) == set(range(1, n + 1)) else d


def ours():
	"""Our tables as the data addon leaves them, without EGLink.lua."""
	L = l51.LuaRuntime(unpack_returned_tuples=True)
	run = L.eval('function(src, name, ns) local f, e = loadstring(src, name) if not f then error(e) end f("D", ns) end')
	ns = L.table()
	toc = open(os.path.join(ROOT, 'DaylightRecipes_Data.toc'), encoding='utf-8').read()
	for f in re.findall(r'^(Data\\\S+\.lua)', toc, re.M):
		if not f.endswith('EGLink.lua'):
			run(open(os.path.join(ROOT, f.replace('\\', '/')), encoding='utf-8').read(), f, ns)
	out = {}
	for k in ('Recipes', 'Trainers', 'Sellers', 'Drops', 'OtherDrops', 'QuestRewards', 'RecipeVendorCosts', 'PolestarTeach',
			'PolestarSources', 'CorrectionSources', 'Npcs', 'PolestarNpcs', 'CorrectionNpcs', 'Quests', 'PolestarNames',
			'CorrectionNames', 'NpcFactions', 'VendorSellers', 'ToolItems', 'VendorLimited', 'Camping'):
		v = plain(ns[k]) if ns[k] is not None else {}
		out[k] = {i + 1: x for i, x in enumerate(v)} if isinstance(v, list) else v
	return out


def lua(v):
	if v is None:
		return 'nil'
	if isinstance(v, bool):
		return 'true' if v else 'false'
	if isinstance(v, str):
		return '"%s"' % v.replace('\\', '\\\\').replace('"', '\\"')
	if isinstance(v, (list, tuple)):
		return '{%s}' % ','.join(lua(x) for x in v)
	return '%g' % v if isinstance(v, float) else str(v)


def rows(path, table):
	"""The VALUES tuples of a table in a mysqldump, as lists of strings."""
	head = 'INSERT INTO `%s` VALUES ' % table
	cell = re.compile(r"'((?:[^'\\]|\\.)*)'|([^,()']+)")
	with open(path, encoding='utf-8', errors='replace') as fh:
		for line in fh:
			if line.startswith(head):
				for m in re.finditer(r"\(((?:'(?:[^'\\]|\\.)*'|[^'()])*)\)", line[len(head):]):
					yield [re.sub(r'\\(.)', r'\1', a) if a or not b else b for a, b in cell.findall(m.group(1))]


def recorded(base):
	"""world map -> [(x, y, uiMapID, npc)]: every place players recorded an NPC at."""
	out = collections.defaultdict(set)
	for f, key in (('npcs', 'npcs'), ('trainers', 'trainers'), ('vendors', 'vendors')):
		for p in glob.glob(os.path.join(base, '*', f + '.json')):
			for n, v in json.load(open(p, encoding='utf-8'))[key].items():
				for a in v.get('positions') or []:
					if a.get('uiMap') and a.get('worldX') is not None:
						out[str(a['instance'])].add((a['worldX'], a['worldY'], a['uiMap'], int(n)))
	return out


def places(tdb, db2, want, spots):
	"""npc -> (name, { zone, uiMapID, x, y } or { instance } or None), from the world database."""
	num = lambda r, k: float(r[k])
	maps = {r['ID']: r for r in csv.DictReader(open(os.path.join(db2, 'uimap.csv'), encoding='utf-8'))}
	world = {r['ID']: r for r in csv.DictReader(open(os.path.join(db2, 'map.csv'), encoding='utf-8'))}
	boxes = {int(r['UiMapID']): r for r in csv.DictReader(open(os.path.join(db2, 'uimapassignment.csv'), encoding='utf-8'))
		if maps.get(r['UiMapID'], {}).get('Type') == '3'}
	names = {int(r[0]): r[3] for r in rows(tdb, 'creature_template') if int(r[0]) in want}
	spawns = collections.defaultdict(list)
	for r in rows(tdb, 'creature'):
		if int(r[1]) in want:
			spawns[int(r[1])].append((r[2], float(r[12]), float(r[13])))
	out = {}
	for n in want:
		best = collections.defaultdict(list)
		for mp, x, y in spawns[n]:
			if world.get(mp, {}).get('InstanceType', '0') != '0':
				best[(world[mp]['MapName_lang'],)].append(None)
				continue
			# (Zones' boxes overlap, so a spawn's zone is the one players' recorded places around it are in.)
			near = sorted(((x - a) ** 2 + (y - b) ** 2, m) for a, b, m, who in spots.get(mp, ()) if who != n and m in boxes
				and abs(x - a) < NEAR and abs(y - b) < NEAR)[:3]
			z = near and len({m for _, m in near}) == 1 and boxes[near[0][1]]
			if z and num(z, 'Region[0]') <= x <= num(z, 'Region[3]') and num(z, 'Region[1]') <= y <= num(z, 'Region[4]'):
				best[(maps[z['UiMapID']]['Name_lang'], int(z['UiMapID']))].append((
					100 * (num(z, 'Region[4]') - y) / (num(z, 'Region[4]') - num(z, 'Region[1]')),
					100 * (num(z, 'Region[3]') - x) / (num(z, 'Region[3]') - num(z, 'Region[0]'))))
		at = None
		if best:
			key = max(best, key=lambda k: len(best[k]))
			at = list(key)
			if len(key) == 2:
				pts = best[key]
				mx, my = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
				x, y = min(pts, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2)
				at += [round(x, 1), round(y, 1)]
		out[n] = (names.get(n), at)
	return out


def main(argv):
	def arg(name):
		i = argv.index(name)
		v = argv[i + 1]
		del argv[i:i + 2]
		return v
	tdb, db2 = arg('--tdb'), arg('--db2')
	base = os.path.join(argv[0], 'data', 'wowf')
	build = lambda p: int(re.search(r'1\.60\.1\.(\d+)', p).group(1))
	files = lambda n: [json.load(open(p, encoding='utf-8')) for p in sorted(glob.glob(os.path.join(base, '*', n)), key=build)]
	N = ours()
	uimap = {int(r['ID']): r['Name_lang'] for r in csv.DictReader(open(os.path.join(db2, 'uimap.csv'), encoding='utf-8'))}
	itemName, useSkill = {}, {}
	for r in csv.DictReader(open(os.path.join(db2, 'itemsparse.csv'), encoding='utf-8')):
		itemName[int(r['ID'])] = r['Display_lang']
		useSkill[int(r['ID'])] = int(r['RequiredSkillRank'] or 0)
	costItems = {}   # an item a price is paid in: English name -> item id (ns.CostItems)

	def priceText(e, c, old):
		for x in e.get('costItems') or []:
			if x.get('currencyId') == FAVOR:
				return "%d Merchant's Favor" % x['amount']
			if x.get('itemId') and itemName.get(x['itemId']):
				costItems[itemName[x['itemId']]] = x['itemId']
				return '%d %s' % (x['amount'], itemName[x['itemId']])
		return '%d copper' % c if c else old
	teach = {}
	for s, r in N['Recipes'].items():
		t = (r[4] if len(r) > 4 else None) if isinstance(r, list) else r.get(5)
		t = t or N['PolestarTeach'].get(s)
		if t:
			teach.setdefault(int(t), []).append(s)
	latin = lambda t: bool(t) and all(ord(c) < 0x250 for c in t)

	who = {}

	def seen(n, v):
		r = who.setdefault(int(n), {'side': None, 'pos': None, 'name': None})
		r['side'] = SIDE.get(v.get('side')) or r['side']
		r['pos'] = (v.get('positions') or [r['pos']])[0]
		if latin(v.get('name')):
			r['name'] = v['name']

	# What the windows show: the newest build last, over the older.
	trains, sells, loot = collections.defaultdict(dict), collections.defaultdict(dict), collections.defaultdict(set)
	rewards, taught, title, sideOf = collections.defaultdict(set), collections.defaultdict(set), {}, {}
	boss, giver = {}, {}
	full = lambda c: next((c[k] for k in ('4', '5') if k in c), round(c['6'] / 0.9) if c.get('6') else None)
	for d in files('creatures.json'):
		for n, v in d['creatures'].items():
			seen(n, v)
	npcSide = {}   # npc -> 'A', 'H' or False (none: a neutral NPC), as the newest build's npcs.json records it
	for d in files('npcs.json'):
		for n, v in d['npcs'].items():
			seen(n, v)
			npcSide[int(n)] = SIDE.get(v.get('side')) or False
			for k in ('takes', 'offers'):
				for q in v.get(k) or {}:
					if k == 'offers' or giver.get(int(q), ('',))[0] != 'offers':
						giver[int(q)] = (k, int(n))
	rankTrainers = set()   # NPCs whose window teaches a profession rank (Journeyman, Expert, Artisan)
	campSpells = {int(c[0]) for c in (N['Camping'].values() if isinstance(N['Camping'], dict) else N['Camping'])}
	campSkill = {}         # camping item's spell -> the skill trainers teach it at
	for d in files('trainers.json'):
		for n, v in d['trainers'].items():
			seen(n, v)
			for s, e in (v.get('services') or {}).items():
				if re.match(r'(Journeyman|Expert|Artisan) ', e.get('name') or '') and e.get('skill'):
					rankTrainers.add(int(n))
				if int(s) in campSpells and e.get('skillRank') is not None:
					campSkill[int(s)] = e['skillRank']
				if int(s) in N['Recipes']:
					old = trains[int(s)].get(int(n), (None, None))
					fee = full(e.get('costs') or {})
					trains[int(s)][int(n)] = (fee if fee is not None else old[0], e['skillRank'])
	# (Materials and tools: every recipe's reagents, every item that counts for a tool, the gathering
	# tools and what Artisan Cooking's quest asks: Ranks.lua's Clamlette Surprise.)
	wanted = set(EXTRA_ITEMS)
	for r in N['Recipes'].values():
		mats = (r[2] if isinstance(r, list) and len(r) > 2 else (r.get(3) if isinstance(r, dict) else None)) or []
		mats = list(mats.values()) if isinstance(mats, dict) else mats
		wanted |= {int(x) for x in mats[0::2] if isinstance(x, (int, float))}
	for items in N['ToolItems'].values():
		items = list(items.values()) if isinstance(items, dict) else items
		wanted |= {int(x) for x in items}
	mats = collections.defaultdict(dict)   # item -> { npc: (copper a stack, stack) }, the newest build's
	forSale, limited = set(), set()           # (item, npc) players saw for sale; of those, seen in limited stock
	# A material's stock at each vendor, build by build (oldest first): (item, npc) -> ['lim', most] or
	# ['unl', None]. Limited in a build: the most of every window there (a window shows what is left, so the
	# largest count seen is the truest); a later build that shows it without a limit lifts it, and a limit
	# seen after that counts only from there (routes research 2026-12-16, vendor-stock/FINDINGS.md).
	stockState = {}
	for d in files('vendors.json'):
		this = {}
		for n, v in d['vendors'].items():
			seen(n, v)
			for e in (v.get('entries') or {}).values():
				if e.get('itemId'):
					forSale.add((e['itemId'], int(n)))
					if e.get('limited') or e.get('stockMax'):
						limited.add((e['itemId'], int(n)))
				if e.get('itemId') in wanted and not e.get('costItems'):
					c = full(e.get('costs') or {})
					if c:
						mats[e['itemId']][int(n)] = (c, e.get('stack') or 1)
					if v.get('name') not in SUMMONED:
						pair, lim = (e['itemId'], int(n)), bool(e.get('limited') or e.get('stockMax'))
						was = this.get(pair)
						if lim:
							this[pair] = (True, max(int(e.get('stockMax') or 0), was[1] if was and was[0] else 0))
						elif was is None:
							this[pair] = (False, None)
				if e.get('itemId') in teach:
					c, old = full(e.get('costs') or {}), sells[e['itemId']].get(int(n))
					sells[e['itemId']][int(n)] = priceText(e, c, old)
		for pair, (lim, most) in this.items():
			st = stockState.get(pair)
			if lim:
				if not st or st[0] != 'lim':
					st = stockState[pair] = ['lim', 0]
				st[1] = max(st[1], most)
			else:
				stockState[pair] = ['unl', None]
	for d in files('loot.json'):
		for part in ('sources', 'rolls'):
			for k, v in (d.get(part) or {}).items():
				k = k.split('|')[0]
				for i in v.get('items') or {}:
					if int(i) in teach:
						loot[int(i)].add(k)
				if latin((v.get('names') or {}).get('enUS')):
					boss[k] = v['names']['enUS']
	for d in files('quests.enUS.json'):
		for q, v in d['quests'].items():
			q, r = int(q), v.get('rewards') or {}
			if v.get('title'):
				title[q] = v['title']
			if v.get('raceMask') in MASK:
				sideOf[q] = MASK[v['raceMask']]
			for x in (r.get('items') or []) + (r.get('choices') or []):
				if x.get('itemId') in teach:
					rewards[x['itemId']].add(q)
			for x in r.get('displaySpells') or []:
				if x.get('spellId') in N['Recipes']:
					taught[x['spellId']].add(q)
	for s in list(taught):        # (one with a recipe item: shown with the item's other sources)
		for i in (i for i, l in teach.items() if s in l):
			rewards[i] |= taught.pop(s, set())

	# What ours lack.
	rec = lambda n: N['CorrectionNpcs'].get(n) or N['Npcs'].get(n) or N['PolestarNpcs'].get(n)
	name = lambda n: (rec(n)[0] if isinstance(rec(n), list) else rec(n).get(1)) if rec(n) else who.get(n, {}).get('name')
	byName = collections.defaultdict(list)
	for t in ('Npcs', 'PolestarNpcs', 'CorrectionNpcs'):
		for n in N[t]:
			if n not in byName[name(n)]:
				byName[name(n)].append(n)
	stats = collections.Counter()
	first = lambda r: r[0] if isinstance(r, list) else r
	addT, addC, need = {}, collections.defaultdict(dict), set()
	into = {'Sellers': {}, 'Drops': {}, 'QuestRewards': {}, 'PolestarSources': {}, 'Extra': {}}
	for s, at in sorted(trains.items()):
		have = {r[0] for r in N['Trainers'].get(s, [])}
		fee = next((f for f, _ in at.values() if f is not None), None)
		new = [[n, fee or 0, k] for n, (_, k) in sorted(at.items()) if n not in have]
		if new:
			addT[s] = new
			need |= {r[0] for r in new}
	for i in sorted(teach):
		src = N['PolestarSources'].get(i) or []
		fix = (N['CorrectionSources'].get(i) or {}).get('add') or []
		own = any(N[t].get(i) for t in ('Sellers', 'Drops', 'OtherDrops', 'QuestRewards'))
		have = {(x[0], x[1]) for x in src + fix if len(x) > 1}
		for kind, t in (('v', 'Sellers'), ('d', 'Drops'), ('q', 'QuestRewards')):
			have |= {(kind, first(x)) for x in N[t].get(i) or []}

		def put(kind, id, price=None):
			if (kind, id) in have:
				return
			have.add((kind, id))
			stats[kind] += 1
			if kind in 'on':
				into['Extra'].setdefault(i, []).append([kind, id])
			elif own or not src:
				t = {'v': 'Sellers', 'd': 'Drops', 'q': 'QuestRewards'}[kind]
				into[t].setdefault(i, []).append([id] if kind == 'd' else id)
			else:
				into['PolestarSources'].setdefault(i, []).append([kind, id])
			if kind in 'vd':
				need.add(id)
			if price:
				addC[i][id] = price
		for n, price in sorted(sells.get(i, {}).items()):
			if name(n) not in SUMMONED:
				put('v', n, price)
		for q in sorted(rewards.get(i, ())):
			put('q', q)
		for k in sorted(loot.get(i, ())):
			kind, id = k.split(':')
			if kind == 'npc':
				put('d', int(id))
			elif kind == 'encounter':
				npc = byName.get(boss.get(k), [])
				if len(npc) == 1:
					put('d', npc[0])
				else:
					stats['boss with no one NPC, left out'] += 1
					print('boss left out', boss.get(k), npc, i)
			elif kind in ('item', 'object'):
				put(kind[0] if kind == 'object' else 'n', int(id))

	quests = {q for l in into['QuestRewards'].values() for q in l} | {q for l in taught.values() for q in l} \
		| {x[1] for l in into['PolestarSources'].values() for x in l if x[0] == 'q'}
	shown = quests | {q for l in N['QuestRewards'].values() for q in l} \
		| {x[1] for l in N['PolestarSources'].values() for x in l if x[0] == 'q'}
	givers = {q: giver[q][1] for q in sorted(shown) if q in giver and name(giver[q][1])}
	need |= set(givers.values())
	need |= rankTrainers   # (Ranks.lua names them: a place for every one, Krix the Riverglades fisher too)
	# Sellers of materials and tools ours lack (2026-12-14: 7 Flint and Tinder sellers where players saw 64,
	# no Alterac Swiss seller where they saw 10). Only a vendor with a side we can tell or none.
	addM = {}
	for i, sold in sorted(mats.items()):
		have = {(x.get('npc') if isinstance(x, dict) else None) for x in (N['VendorSellers'].get(i) or {}).values()} \
			if isinstance(N['VendorSellers'].get(i), dict) else \
			{(x.get('npc') if isinstance(x, dict) else None) for x in (N['VendorSellers'].get(i) or [])}
		new = [(n, c, st) for n, (c, st) in sorted(sold.items()) if n not in have and name(n) not in SUMMONED]
		if new:
			addM[i] = new
			need |= {n for n, _, _ in new}
			stats['material sellers'] += len(new)

	npcs, lost = {}, {n for n in need if not rec(n)}
	# (A place on a zone's map, not on a continent's: a dungeon's way in has no zone of its own.)
	zone = {int(r['ID']) for r in csv.DictReader(open(os.path.join(db2, 'uimap.csv'), encoding='utf-8')) if r['Type'] == '3'}
	spot = lambda n: (who.get(n, {}).get('pos') or {}).get('uiMap') in zone
	far = places(tdb, db2, {n for n in lost if not (who.get(n, {}).get('name') and spot(n))}, recorded(base))
	for n in sorted(lost):
		w = who.get(n) or {'side': None, 'pos': None, 'name': None}
		nm, at = w['name'] or far.get(n, (None,))[0], None
		p = w['pos']
		if spot(n):
			at = [uimap[p['uiMap']], p['uiMap'], round(100 * p['mapX'], 1), round(100 * p['mapY'], 1)]
		else:
			at = far.get(n, (None, None))[1]
		if nm:
			npcs[n] = [nm, w['side'] or False] + ([at] if at else [])
		else:
			stats['NPC with no English name, left out'] += 1
			print('no name', n)
	gone = lost - set(npcs)
	for s in list(addT):
		addT[s] = [r for r in addT[s] if r[0] not in gone]
	for i in list(addM):
		addM[i] = [r for r in addM[i] if r[0] not in gone]
	# Camping items' skill where trainers teach them at another (2026-12-14: Cooking's first, Polestar's 1,
	# taught at 20 like every profession's).
	camp = {}
	for c in (N['Camping'].values() if isinstance(N['Camping'], dict) else N['Camping']):
		if int(c[0]) in campSkill and campSkill[int(c[0])] != c[2]:
			camp[int(c[0])] = campSkill[int(c[0])]
	stats['camping skills'] = len(camp)
	# Camping items the game asks more skill to use than to learn (the client's ItemSparse RequiredSkillRank:
	# the Expert Campfire Kit, learned at 200, used at 220).
	campUse = {}
	for c in (N['Camping'].values() if isinstance(N['Camping'], dict) else N['Camping']):
		if useSkill.get(int(c[3]), 0) > camp.get(int(c[0]), c[2]):
			campUse[int(c[0])] = useSkill[int(c[3])]
	# The side players' windows record where ours differs (2026-12-14: Kor'gar, Polestar's "A", sells the
	# Thorium Tube schematic to both). EG Link's side agrees with ours on 609 of 616 NPCs both have, and
	# shows none for the neutral towns' vendors (Booty Bay, Gadgetzan) and a side for the capitals'.
	sides = {}
	for n, side in sorted(npcSide.items()):
		r = rec(n)
		if r:
			mine = (r[1] if len(r) > 1 else None) if isinstance(r, list) else r.get(2)
			if (mine or False) != side:
				sides[n] = side
	# (And a seller row's own side, the data's vendor tables: Argent Quartermaster Hasana sells as "H" there.)
	for listed in N['VendorSellers'].values():
		for v in (listed.values() if isinstance(listed, dict) else listed):
			if isinstance(v, dict) and v.get('npc') in npcSide and (v.get('faction') or False) != npcSide[v['npc']]:
				sides[v['npc']] = npcSide[v['npc']]
	stats['sides from players\' windows'] = len(sides)
	# Limited stock (Data/VendorLimited.lua, from CMaNGOS: Classic's) that players' windows show without a
	# limit at that vendor, never once limited (2026-12-14: 126 of the 132 pairs they saw).
	unlimit = collections.defaultdict(list)
	for i, at in sorted(N['VendorLimited'].items()):
		for npc in sorted(int(k) for k in at):
			if (int(i), npc) in forSale and (int(i), npc) not in limited:
				unlimit[int(i)].append(npc)
				stats['limits lifted'] += 1
			elif (int(i), npc) in limited:
				stats['limits players saw too'] += 1
	for t in ('Sellers', 'Drops'):
		for i in list(into[t]):
			into[t][i] = [r for r in into[t][i] if first(r) not in gone]
	for i in list(into['PolestarSources']):
		into['PolestarSources'][i] = [r for r in into['PolestarSources'][i] if r[0] == 'q' or r[1] not in gone]

	have = set(N['Quests']) | set((N['PolestarNames'] or {}).get('quest') or {}) | set((N['CorrectionNames'] or {}).get('quest') or {})
	out = ['-- Generated by Tools/eglink.py; do not edit.',
		'-- Recipe sources players\' own trainer, vendor, loot and quest windows show on WoW Forever that the other',
		'-- files lack, and the stock vendors sell materials in. Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0',
		'-- (https://creativecommons.org/licenses/by/4.0/; https://github.com/JIVESCORP/eg-link-output-wowf). Changed: only',
		'-- what our tables lack, in their form. Names and places of some enemies: TrinityCore\'s Forever world',
		'-- database (GPL-2.0-or-later) through the client\'s map tables.',
		'local _, ns = ...', '']

	def table(var, note, data):
		out.append('-- ' + note)
		out.append('local %s = {' % var)
		out.extend('[%d]=%s,' % (k, lua(v)) for k, v in sorted(data.items()) if v not in ([], {}))
		out.extend(['}', ''])
	table('npcs', 'NPC -> its record, in ns.Npcs\' form.', npcs)
	table('trainers', 'Recipe -> { { npc, full fee, skill }, ... }', addT)
	# The reputation faction of a trainer or vendor Data/NpcFactions.lua lacks (the game's 10% off from Honored),
	# from the world database through the client's tables: it agrees with 837 of the 842 both have.
	temp = {r['ID']: int(r['Faction']) for r in csv.DictReader(open(os.path.join(db2, 'factiontemplate.csv'), encoding='utf-8'))}
	gains = {int(r['ID']) for r in csv.DictReader(open(os.path.join(db2, 'faction.csv'), encoding='utf-8')) if int(r['ReputationIndex']) >= 0}
	asks = {r[0] for l in list(N['Trainers'].values()) + list(addT.values()) for r in l} | {n for v in addC.values() for n in v}
	rep = {int(r[0]): temp.get(r[10]) for r in rows(tdb, 'creature_template') if int(r[0]) in asks}
	table('factions', 'Trainer or vendor -> its reputation faction, as ns.NpcFactions.',
		{n: f for n, f in rep.items() if f in gains and n not in N['NpcFactions']})
	table('sellers', 'Recipe item -> { vendor npc, ... }', into['Sellers'])
	table('drops', 'Recipe item -> { { npc }, ... } (seen to drop it: no chance known)', into['Drops'])
	table('rewards', 'Recipe item -> { quest, ... }', into['QuestRewards'])
	table('polestar', 'Recipe item -> rows in ns.PolestarSources\' form.', into['PolestarSources'])
	table('found', 'Recipe item -> { "n", container item } or { "o", object }, as ns.CorrectionSources\' add.', into['Extra'])
	table('taught', 'Recipe -> { quest that teaches it, ... }', {s: sorted(q) for s, q in taught.items()})
	table('quests', 'Quest -> its English title.', {q: title[q] for q in quests if q not in have and q in title})
	out.append('-- Recipe item -> { [vendor npc] = price text }, as ns.RecipeVendorCosts.')
	out.append('local costs = {')
	out.extend('[%d]={%s},' % (i, ','.join('[%d]=%s' % (n, lua(c)) for n, c in sorted(v.items()))) for i, v in sorted(addC.items()))
	out.extend(['}', ''])
	out.append('-- Material or tool -> { { npc, copper a stack (the full price), stack } }: sellers players recorded that ours lack.')
	out.append('local materials = {')
	out.extend('[%d]={%s},' % (i, ','.join('{%d,%d,%d}' % r for r in sold)) for i, sold in sorted(addM.items()) if sold)
	out.extend(['}', ''])
	out.append('-- Item -> { vendor npc, ... }: limited stock in Data/VendorLimited.lua (Classic\'s) that players saw unlimited.')
	out.append('local unlimited = {')
	out.extend('[%d]={%s},' % (i, ','.join(map(str, v))) for i, v in sorted(unlimit.items()))
	out.extend(['}', ''])
	out.append('-- NPC -> its side as players\' windows record it ("A", "H", false: none), where ours differs.')
	out.append('local sides = {%s}' % ','.join('[%d]=%s' % (n, lua(v)) for n, v in sorted(sides.items())))
	out.append('')
	out.append('-- Camping item\'s spell -> the skill trainers teach it at, where Polestar\'s row says another.')
	out.append('local campSkill = {%s}' % ','.join('[%d]=%d' % kv for kv in sorted(camp.items())))
	out.append('-- Camping item\'s spell -> the skill the item asks to be used (the client\'s ItemSparse), where more.')
	out.append('local campUse = {%s}' % ','.join('[%d]=%d' % kv for kv in sorted(campUse.items())))
	out.append('')
	out.append('-- An item a price above is paid in: its English name -> item id (Calc.CostText names it in the game\'s language).')
	out.append('ns.CostItems = ns.CostItems or {}')
	out.extend('ns.CostItems[%s] = %d' % (lua(k), v) for k, v in sorted(costItems.items()))
	out.append('')
	# Materials' and tools' stock at each vendor players saw sell them (stockState, above): limited ->
	# ns.VendorStock[item][npc] = the most one visit holds; seen only without a limit, or lifted by a later
	# build -> ns.VendorUnlimited[item] = { npc... }. An item no vendor was seen sell without a limit (every
	# seller limited) -> ns.VendorStockFloor[item] = the smallest stock seen: what a seller of it nobody
	# recorded is taken to hold, "(Max Qty Unknown)" (owner, 2026-12-16). Not seen: no row (unknown). No
	# restock time: EG Link records none.
	vstock, vunl = collections.defaultdict(dict), collections.defaultdict(list)
	for (i, n), (k, most) in stockState.items():
		if k == 'lim' and most > 0:
			vstock[i][n] = most
		elif k == 'unl':
			vunl[i].append(n)
	vfloor = {i: min(at.values()) for i, at in vstock.items() if i not in vunl}
	stats['material stock rows'] = sum(map(len, vstock.values()))
	stats['material unlimited rows'] = sum(map(len, vunl.values()))
	stats['material pairs limited then lifted'] = sum(1 for (i, n), (k, _) in stockState.items() if k == 'unl' and (i, n) in limited)
	stats['materials limited at every seller'] = len(vfloor)
	out.append('-- Material or tool -> { [vendor npc] = the most one visit holds }: seen in limited stock (the newest limit).')
	out.append('ns.VendorStock = {')
	out.extend('[%d]={%s},' % (i, ','.join('[%d]=%d' % kv for kv in sorted(at.items()))) for i, at in sorted(vstock.items()))
	out.append('}')
	out.append('-- Material or tool -> { vendor npc, ... }: seen for sale without a limit.')
	out.append('ns.VendorUnlimited = {')
	out.extend('[%d]={%s},' % (i, ','.join(map(str, sorted(v)))) for i, v in sorted(vunl.items()))
	out.append('}')
	out.append('-- Material or tool limited at every vendor seen -> the smallest stock seen (a seller not recorded: at most this).')
	out.append('ns.VendorStockFloor = {%s}' % ','.join('[%d]=%d' % kv for kv in sorted(vfloor.items())))
	out.append('')
	out.append('-- Quest -> the side whose races can take it, and the NPC it starts at (else the one it ends at).')
	out.append('ns.QuestSides = {%s}' % ','.join('[%d]="%s"' % (q, sideOf[q]) for q in sorted(shown) if q in sideOf))
	out.append('ns.QuestGivers = {%s}' % ','.join('[%d]=%d' % x for x in givers.items()))
	out.append('')
	out.append('-- Learned with the profession.')
	out.append('for _, spell in ipairs({ %s }) do ns.AutomaticRecipes[spell] = true end' % ', '.join(map(str, AUTOMATIC)))
	out.append('''
-- Into the data's own tables: after the rows there, never twice.
local function Add(into, from)
	for key, rows in pairs(from) do
		local list, have = into[key], {}
		if type(list) ~= "table" then list = {} into[key] = list end
		local function Id(row)
			if type(row) ~= "table" then return row end
			return type(row[1]) == "string" and row[1] .. ":" .. tostring(row[2]) or row[1]
		end
		for _, row in ipairs(list) do have[Id(row)] = true end
		for _, row in ipairs(rows) do
			if not have[Id(row)] then list[#list + 1] = row end
		end
	end
end
Add(ns.Trainers, trainers)
Add(ns.Sellers, sellers)
Add(ns.Drops, drops)
Add(ns.QuestRewards, rewards)
Add(ns.PolestarSources, polestar)
Add(ns.AutomaticQuests, taught)
for item, rows in pairs(found) do
	local fix = ns.CorrectionSources[item] or {}
	ns.CorrectionSources[item] = fix
	fix.add = fix.add or {}
	Add(fix, { add = rows })
end
for item, rows in pairs(costs) do
	local t = ns.RecipeVendorCosts[item] or {}
	ns.RecipeVendorCosts[item] = t
	for npc, text in pairs(rows) do t[npc] = t[npc] or text end
end
for id, rec in pairs(npcs) do ns.Npcs[id] = ns.Npcs[id] or rec end
-- (The side players' windows record: on the NPC's record in every table, and on its seller rows.)
for id, side in pairs(sides) do
	for _, t in ipairs({ ns.Npcs, ns.PolestarNpcs, ns.CorrectionNpcs }) do
		local r = type(t) == "table" and t[id]
		if type(r) == "table" then r[2] = side end
	end
end
if type(ns.VendorSellers) == "table" then
	for _, list in pairs(ns.VendorSellers) do
		for _, v in ipairs(list) do
			if type(v) == "table" and sides[v.npc] ~= nil then v.faction = sides[v.npc] or nil end
		end
	end
end
-- (Camping items' skill as trainers teach them.)
if type(ns.Camping) == "table" then
	for _, c in ipairs(ns.Camping) do
		if type(c) == "table" and campSkill[c[1]] then c[3] = campSkill[c[1]] end
		if type(c) == "table" and campUse[c[1]] then c[6] = campUse[c[1]] end
	end
end
-- (Limited stock players saw without a limit: no longer limited there.)
if type(ns.VendorLimited) == "table" then
	for item, list in pairs(unlimited) do
		local at = ns.VendorLimited[item]
		if type(at) == "table" then
			for _, npc in ipairs(list) do at[npc] = nil end
			if next(at) == nil then ns.VendorLimited[item] = nil end
		end
	end
end
-- (Sellers of materials and tools: after the data's own rows, a vendor never twice; its side from its record.)
if type(ns.VendorSellers) == "table" then
	for item, rows in pairs(materials) do
		local list = ns.VendorSellers[item]
		if type(list) ~= "table" then list = {} ns.VendorSellers[item] = list end
		for _, r in ipairs(rows) do
			local there
			for _, v in ipairs(list) do
				if type(v) == "table" and v.npc == r[1] then there = true end
			end
			if not there then
				local rec = ns.Npcs[r[1]]
				list[#list + 1] = { npc = r[1], price = r[2], stack = r[3], faction = rec and rec[2] or nil }
			end
		end
	end
end
for id, faction in pairs(factions) do ns.NpcFactions[id] = ns.NpcFactions[id] or faction end
for id, name in pairs(quests) do ns.Quests[id] = ns.Quests[id] or { name } end
-- (Orange starts at the skill a trainer teaches it at, as Data/Fixes.lua does for the rows it had.)
for spell, rows in pairs(trainers) do
	local t = ns.Recipes[spell] and ns.Recipes[spell][2]
	for _, row in ipairs(rows) do
		if type(t) == "table" and type(t[1]) == "number" and row[3] > 0 and row[3] < t[1] then t[1] = row[3] end
	end
end
''')
	with open(OUT, 'w', encoding='utf-8', newline='\n') as fh:
		fh.write('\n'.join(out))
	stats['trainer rows'] = sum(map(len, addT.values()))
	stats['recipes given trainers'] = len(addT)
	stats['recipes quests teach'] = len(taught)
	stats['NPC records'] = len(npcs)
	stats['quest givers'] = len(givers)
	print(dict(stats))
	print('no place:', [v[0] for v in npcs.values() if len(v) < 3])


if __name__ == '__main__':
	main(sys.argv[1:])
