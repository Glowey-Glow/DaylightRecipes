"""EG Link supplement to the gathering data (owner's approval of the 2026-12-14 review, D1 and D2): what
players' own loot windows on WoW Forever show that Professionally Lost's classic data lacks. Called by
Tools/proflost.py after it builds its tables, before it writes them (and runnable alone for a report:
`python -I Tools/eggather.py [--eglink DIR]`).

Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/; https://github.com/JIVESCORP/eg-link-output-wowf, every
`wowf` build added up: each build is only what players recorded on it, DATASETS.md). Changed: only what
our tables lack, in their form.

What is added (every share is a count from players' loot windows, so each is marked in GatherEstimate:
the pages say "Chances recorded by players" with it):
- D1 creatures: every creature players skinned (loot `npc:<id>|spell:<Skinning>`) in Forever's new zones
  (NEW_ZONES) that the data lacks, of the game's normal classification (creature_details classification 0:
  no rares or elites), with at least MIN_WINDOWS skins. Loot key "e<npc>": each item's chance = drops /
  windows, count = quantity / drops. Levels: creatures' recorded levels. Spawns: the places players killed
  it (creatures' `positions` and the skinning windows' `positions` on the zone's own map), one point per
  MOB_RADIUS yards, count 1 each (as the data's other players' points, from ForeverDB, are).
- D1 nodes: NEW_NODES, each with its skill from the game client's Lock table (the lock id is EG Link's
  object_details data[0]; Lock.Type 2 = a skill, Index 2 Herbalism / 3 Mining: LockType), with at least
  MIN_WINDOWS loot windows. Loot key "o<object>", as above. Spawns: where players walked up to it
  (npcs.approached) or looted it, one point per NODE_RADIUS yards, count 1, in the zones the data has.
- D1 cloth (a zone's cloth the data already has is kept as it is): the cloth (CLOTH) that creatures of the game's normal classification drop in CLOTH_ZONES, as
  a zone's `cloth` bands (README.md, "Gathering data"): per kill = the share of corpses with loot
  ((deaths - empty - unknown) / (deaths - unknown), EG Link's own rule) x quantity / windows; kills = the
  places players killed it, as for creatures. A creature with fewer than MIN_KILLS looked corpses is left out.
- D2 bonus materials: BONUS items from a node or creature the data already has (its skinning, herb or ore
  loot, every rank of the spell added up), with at least MIN_BONUS_WINDOWS windows: added to that source's own
  loot row. A classic row ("s"/"g" keys) is a template several sources share, so the source gets a copy
  of its own ("e<npc>" / "o<object>": the classic rows as they were, then the bonus); an ItemTree row
  ("i<entry>") is that creature's own already and is added to in place.
Left out: windows with a Legacy talent's bonus (`|bountifulHarvest`, `|luremaster`: extra yield), and
corpses looted in a group for cloth (`|group`: EG Link says its `empty` overcounts). Anything under its
minimum is reported, never written: with few windows a share is rough (DATASETS.md).
"""
import csv, json, math, os, re, sys

sys.dont_write_bytecode = True

EGLINK = 'E:/daylight/reference/eglink/repo/data/wowf'
CREDIT = 'Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0'
LICENSE_URL = '(https://creativecommons.org/licenses/by/4.0/; https://github.com/JIVESCORP/eg-link-output-wowf)'

SKIN_SPELLS = {8613, 8617, 8618, 10768}          # Skinning, each rank (the client's Spell table)
HERB_SPELLS = {2366, 2368, 3570, 11993}          # Herb Gathering
MINE_SPELLS = {2575, 2576, 3564, 10248}          # Mining
NEW_ZONES = {2548: 'Riverglades', 2521: 'Zephras Isle', 2482: 'Mount Hyjal'}
CLOTH_ZONES = {2548: 'Riverglades', 2521: 'Zephras Isle'}
# Forever's own nodes (object -> skill line): the starter veins and herbs, and the skill-300 ones.
NEW_NODES = {562111: 186, 656160: 182, 656161: 182, 566779: 186, 566786: 182, 566788: 182}
# Forever's bonus materials (the client's ItemSparse names them): Frilled Lichen, Rosecap, Stranglevine,
# Pyrite, Bauxite, Pitchblende, Heavy Thorium Ore, Pristine Leather, Pristine Hide, Pristine Scale, Fel Leather.
BONUS = {249399, 249424, 249274, 249391, 249425, 249426, 248815, 249427, 249428, 249429, 248825}
CLOTH = {2589, 2592, 4306, 4338, 14047}           # Linen, Wool, Silk, Mageweave, Runecloth
LOCK_LINE = {'2': 182, '3': 186}                  # LockType 2 Herbalism, 3 Mining
MIN_WINDOWS = 5       # loot windows before a new source's shares are written (one drop is then at most 20%)
# Loot windows before a bonus material's share is written: one drop is then at most 5%. Every bonus source
# with 50 windows or more shows 1-9% (the report), so one drop in fewer windows would overstate it.
MIN_BONUS_WINDOWS = 20
MIN_KILLS = 10        # looked corpses before a cloth rate is written (EG Link's own floor for a share)
MOB_RADIUS = 60       # yards: recorded kill spots this close are one spawn point
NODE_RADIUS = 15      # yards: recorded walk-ups this close are one node

TALENT = re.compile(r'\|(bountifulHarvest|luremaster):')


def say_default(line):
	print(line)


def load(root):
	"""Every wowf build added up: loot by source, kills, creatures, approached objects, object locks."""
	loot, kills, cre, appr, objd, details = {}, {}, {}, {}, {}, {}
	for build in sorted(os.listdir(root)):
		d = os.path.join(root, build)
		if not os.path.isdir(d):
			continue
		p = os.path.join(d, 'loot.json')
		if os.path.exists(p):
			with open(p, encoding='utf-8') as fh:
				L = json.load(fh)
			for k, v in L.get('sources', {}).items():
				if TALENT.search(k):
					continue
				s = loot.setdefault(k, {'windows': 0, 'items': {}, 'pos': []})
				s['windows'] += v.get('windows', 0)
				for it, r in v.get('items', {}).items():
					e = s['items'].setdefault(int(it), [0, 0])
					e[0] += r.get('drops', 0)
					e[1] += r.get('quantity', 0)
				s['pos'] += v.get('positions', [])
			for k, v in L.get('kills', {}).items():
				if TALENT.search(k):
					continue
				e = kills.setdefault(k, {'deaths': 0, 'empty': 0, 'unknown': 0})
				for f in e:
					e[f] += v.get(f, 0)
		p = os.path.join(d, 'creatures.json')
		if os.path.exists(p):
			with open(p, encoding='utf-8') as fh:
				for k, v in json.load(fh).get('creatures', {}).items():
					c = cre.setdefault(int(k), {'levels': set(), 'pos': []})
					c['levels'] |= {int(x) for x in v.get('levels', {}) if re.match(r'^\d+$', x)}
					c['pos'] += v.get('positions', [])
		p = os.path.join(d, 'creature_details.enUS.json')
		if os.path.exists(p):
			with open(p, encoding='utf-8') as fh:
				for k, v in json.load(fh).get('creatures', {}).items():
					details[int(k)] = v
		p = os.path.join(d, 'npcs.json')
		if os.path.exists(p):
			with open(p, encoding='utf-8') as fh:
				for k, v in json.load(fh).get('approached', {}).items():
					appr.setdefault(int(k), []).extend(v.get('positions', []))
		p = os.path.join(d, 'object_details.enUS.json')
		if os.path.exists(p):
			with open(p, encoding='utf-8') as fh:
				for k, v in json.load(fh).get('objects', {}).items():
					objd[int(k)] = v
	return {'loot': loot, 'kills': kills, 'cre': cre, 'appr': appr, 'objd': objd, 'details': details}


def locks(gamedata):
	"""Lock id -> (skill line, skill): the client's Lock table, a skill lock (Type 2) of LockType 2 or 3."""
	out = {}
	with open(os.path.join(gamedata, 'DBFilesClient', 'lock.csv'), encoding='utf-8') as fh:
		for r in csv.DictReader(fh):
			for i in range(8):
				if r.get('Type[%d]' % i) == '2' and r.get('Index[%d]' % i) in LOCK_LINE:
					out[int(r['ID'])] = (LOCK_LINE[r['Index[%d]' % i]], int(r['Skill[%d]' % i]))
					break
	return out


def gathered(E, kind, entry, spells):
	"""A node's or creature's gathering loot, every rank of the spell (and in a group or not) added up:
	(windows, { item: [drops, quantity] }, positions)."""
	windows, items, pos = 0, {}, []
	pre = '%s:%d|spell:' % (kind, entry)
	for k, s in E['loot'].items():
		if not k.startswith(pre):
			continue
		m = re.match(r'\d+', k[len(pre):])
		if not m or int(m.group(0)) not in spells:
			continue
		windows += s['windows']
		for it, (d, q) in s['items'].items():
			e = items.setdefault(it, [0, 0])
			e[0] += d
			e[1] += q
		pos += s['pos']
	return windows, items, pos


def share(windows, d, q):
	"""(chance %, average count) from drops and quantity over windows, rounded as the data's are."""
	chance = 100.0 * d / windows
	count = q / d if d else 1
	return round(chance, 3), round(count, 3)


def clusters(pos, radius):
	"""Recorded positions (world yards) as spots: [(mapX, mapY, n)], a spot every `radius` yards."""
	out = []
	for p in pos:
		if 'worldX' not in p or 'mapX' not in p:
			continue
		x, y = p['worldX'], p['worldY']
		for c in out:
			if (c[0] - x) ** 2 + (c[1] - y) ** 2 <= radius * radius:
				c[4] += 1
				break
		else:
			out.append([x, y, p['mapX'], p['mapY'], 1])
	return [(c[2], c[3], c[4]) for c in out]


def encode(spots, digits):
	"""Spots as the data's points: 5 base-92 characters each, count 1 (one spawn each)."""
	s = []
	for mx, my, _ in sorted(spots):
		x, y = round(min(max(mx, 0), 1) * 8463), round(min(max(my, 0), 1) * 8463)
		s.append(digits[x // 92] + digits[x % 92] + digits[y // 92] + digits[y % 92] + digits[1])
	return ''.join(s)


def by_zone(pos, zones):
	out = {}
	for p in pos:
		z = p.get('uiMap')
		if z in zones and 'inst' not in zones[z]:
			out.setdefault(z, []).append(p)
	return out


def normal(E, npc):
	d = E['details'].get(npc)
	return d is not None and d.get('classification') == 0


def supplement(loot, mobs, nodes, zones, gamedata, digits, root=EGLINK, say=say_default):
	"""Adds EG Link's facts to the tables proflost.py built (in place). Returns GatherEstimate:
	{ loot key: { item: true } } for every chance that is a count from players' loot windows."""
	E = load(root)
	lock = locks(gamedata)
	estimate = {}
	say('EG Link (%s): %d loot sources, %d creatures, %d objects with details' % (root, len(E['loot']), len(E['cre']), len(E['objd'])))

	def mark(key, item):
		estimate.setdefault(key, {})[item] = True

	def place(kind, entry, pos, radius, among):
		where = []
		for zid, ps in sorted(by_zone(pos, among).items()):
			spots = clusters(ps, radius)
			if not spots:
				continue
			z = zones[zid]
			rows = z.setdefault(kind, {})
			if entry in rows:
				continue
			rows[entry] = [len(spots), encode(spots, digits)]
			where.append('%d: %d' % (zid, len(spots)))
		return where

	# D1: creatures players skinned in Forever's new zones (placed in those zones only).
	new_zones = {z: zones[z] for z in NEW_ZONES if z in zones}
	skinned = set()
	for k in E['loot']:
		m = re.match(r'npc:(\d+)\|spell:(\d+)', k)
		if m and int(m.group(2)) in SKIN_SPELLS:
			skinned.add(int(m.group(1)))
	added, open_ = [], []
	for npc in sorted(skinned):
		if npc in mobs:
			continue
		windows, items, lpos = gathered(E, 'npc', npc, SKIN_SPELLS)
		c = E['cre'].get(npc, {'levels': set(), 'pos': []})
		pos = c['pos'] + lpos
		if not by_zone(pos, new_zones):
			continue
		if not normal(E, npc):
			open_.append('%d (not of normal classification: %s)' % (npc, (E['details'].get(npc) or {}).get('classification')))
			continue
		if windows < MIN_WINDOWS or not c['levels']:
			open_.append('%d (%d skins%s)' % (npc, windows, '' if c['levels'] else ', no level'))
			continue
		key = 'e%d' % npc
		rows = []
		for it, (d, q) in sorted(items.items(), key=lambda kv: (-kv[1][0], kv[0])):
			if d > 0:
				ch, n = share(windows, d, q)
				rows.append([it, ch, n])
				mark(key, it)
		if not rows:
			continue
		where = place('mobs', npc, pos, MOB_RADIUS, new_zones)
		if not where:
			open_.append('%d (no recorded place)' % npc)
			estimate.pop(key, None)
			continue
		loot[key] = rows
		mobs[npc] = [min(c['levels']), max(c['levels']), 393, key]
		added.append('%d (%d skins; %s)' % (npc, windows, ', '.join(where)))
	say('  creatures skinned in %s added: %d: %s' % ('/'.join(NEW_ZONES.values()), len(added), '; '.join(added)))
	say('  left out (Open): %s' % ('; '.join(open_) or 'none'))

	# D1: Forever's own nodes.
	for obj, line in sorted(NEW_NODES.items()):
		det = E['objd'].get(obj) or {}
		lk = (det.get('data') or [None])[0]
		skill = lock.get(lk)
		name = det.get('name')
		windows, items, lpos = gathered(E, 'object', obj, HERB_SPELLS if line == 182 else MINE_SPELLS)
		pos = E['appr'].get(obj, []) + lpos
		if not skill or skill[0] != line or not name:
			say('  node %d: Open (lock %s: %s)' % (obj, lk, skill))
			continue
		if windows < MIN_WINDOWS:
			say('  node %d %s: skill %d (Lock %d); Open: %d loot windows, %d recorded places' % (obj, name, skill[1], lk, windows, len(pos)))
			continue
		if obj in nodes:
			continue
		key = 'o%d' % obj
		rows = []
		for it, (d, q) in sorted(items.items(), key=lambda kv: (-kv[1][0], kv[0])):
			if d > 0:
				ch, n = share(windows, d, q)
				rows.append([it, ch, n])
				mark(key, it)
		where = place('nodes', obj, pos, NODE_RADIUS, zones)
		if not where:
			say('  node %d %s: skill %d (Lock %d); Open: no recorded place in a zone the data has' % (obj, name, skill[1], lk))
			estimate.pop(key, None)
			continue
		loot[key] = rows
		nodes[obj] = [skill[1], key, line, name]
		say('  node %d %s: skill %d (Lock %d), %d windows, places %s' % (obj, name, skill[1], lk, windows, ', '.join(where) or 'none (Open)'))

	# D2: bonus materials from sources the data has.
	bonus = []
	for kind, table, spells, line in (('object', nodes, HERB_SPELLS | MINE_SPELLS, None), ('npc', mobs, SKIN_SPELLS, 393)):
		for entry in sorted(table):
			windows, items, _ = gathered(E, kind, entry, spells)
			found = {it: v for it, v in items.items() if it in BONUS and v[0] > 0}
			if not found:
				continue
			if kind == 'object':
				row = table[entry]
				old = row[1]
			else:
				row = table[entry]
				at = next((i for i in range(2, len(row), 2) if row[i] == 393), None)
				if at is None:
					continue
				old = row[at + 1]
			if windows < MIN_BONUS_WINDOWS:
				bonus.append('%s:%d Open (%d windows: %s)' % (kind, entry, windows, found))
				continue
			mine = old.startswith('i') or old.startswith('e') or old.startswith('o')
			key = old if mine else ('o%d' % entry if kind == 'object' else 'e%d' % entry)
			if not mine:
				loot[key] = [list(r) for r in loot[old]]
				if kind == 'object':
					row[1] = key
				else:
					row[at + 1] = key
			have = {r[0] for r in loot[key]}
			for it, (d, q) in sorted(found.items()):
				if it in have:
					continue
				ch, n = share(windows, d, q)
				loot[key].append([it, ch, n])
				mark(key, it)
			bonus.append('%s:%d %s -> %s (%d windows: %s)' % (kind, entry, old, key, windows,
				', '.join('%d %d' % (it, v[0]) for it, v in sorted(found.items()))))
	say('  bonus materials: %d sources' % len(bonus))
	for b in bonus:
		say('    ' + b)

	# D1: cloth droppers in Forever's new zones.
	for zid in sorted(CLOTH_ZONES):
		z = zones.get(zid)
		if not z:
			continue
		per = {}      # item -> [ (lo, hi, kills, perKill, spots, type) ]
		for k, s in E['loot'].items():
			m = re.match(r'npc:(\d+)(\|quest)?$', k)
			if not m:
				continue
			npc = int(m.group(1))
			if not normal(E, npc):
				continue
			c = E['cre'].get(npc)
			if not c or not c['levels']:
				continue
			here = [p for p in c['pos'] + s['pos'] if p.get('uiMap') == zid]
			if not here:
				continue
			for it in CLOTH:
				if it in s['items']:
					per.setdefault(it, {}).setdefault(npc, []).append(k)
		for it, who in sorted(per.items()):
			bands = {}
			for npc, keys in sorted(who.items()):
				windows = sum(E['loot'][k]['windows'] for k in keys)
				q = sum(E['loot'][k]['items'].get(it, [0, 0])[1] for k in keys)
				kl = [E['kills'].get(k, {'deaths': 0, 'empty': 0, 'unknown': 0}) for k in keys]
				dead = sum(x['deaths'] for x in kl)
				empty = sum(x['empty'] for x in kl)
				unknown = sum(x['unknown'] for x in kl)
				looked = dead - unknown
				if looked < MIN_KILLS or windows <= 0:
					say('  cloth %d, %d in %d: Open (%d looked corpses)' % (it, npc, zid, looked))
					continue
				per_kill = (looked - empty) / looked * q / windows
				c = E['cre'][npc]
				pos = c['pos'] + [p for k in keys for p in E['loot'][k]['pos']]
				spots = clusters([p for p in pos if p.get('uiMap') == zid], MOB_RADIUS)
				lo, hi = min(c['levels']), max(c['levels'])
				typ = (E['details'].get(npc) or {}).get('type')
				if not spots or not isinstance(typ, int):
					continue
				bands.setdefault(lo // 5, []).append((lo, hi, len(spots), per_kill, spots, typ, npc))
			out = []
			for b in sorted(bands):
				rows = bands[b]
				kills = sum(r[2] for r in rows)
				pk = sum(r[2] * r[3] for r in rows) / kills
				spots = sorted((s for r in rows for s in r[4]), key=lambda s: -s[2])[:3]
				types = {r[5] for r in rows}
				out.append([max(r[0] for r in rows), min(r[0] for r in rows), max(r[1] for r in rows), kills,
					round(pk, 3), encode(spots, digits), types.pop() if len(types) == 1 else 7])
				say('  cloth %d in %d: band %d-%d, %d kills, %.3f a kill (%s)' % (it, zid, out[-1][1], out[-1][2], kills, pk,
					', '.join(str(r[6]) for r in rows)))
			if out and it not in z.get('cloth', {}):
				z.setdefault('cloth', {})[it] = out
	return estimate


if __name__ == '__main__':
	digits = [c for c in map(chr, range(33, 127)) if c not in (chr(34), chr(92))]
	root = sys.argv[sys.argv.index('--eglink') + 1] if '--eglink' in sys.argv else EGLINK
	E = load(root)
	print('read %d loot sources' % len(E['loot']))
