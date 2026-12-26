"""Builds the gathering data from Professionally Lost's GPL-3.0 data files, re-encoded into this addon's
own schema (README.md, "Gathering data"): DaylightRecipes_GatherData/Gather.lua (the gathering tables,
an addon of their own that Glowey's Recipes loads when a gathering feature first needs them) and
Data/GatherItems.lua (the items those tables have a place for, small, in this addon, so a tooltip
knows whether to load them). Run from the DaylightRecipes_Data folder with Professionally Lost's folder
(its addon, as installed):

	python -I Tools/proflost.py "D:/World of Warcraft/_forever_/Interface/AddOns/ProfessionallyLost" [--uimap FILE] [--gatherlite FILE] [--report FILE]
		[--gamedata DIR] [--tact TACTTool.exe] [--wow "D:/World of Warcraft"] [--no-shapes]

Professionally Lost's generated data files are GPL-3.0 under its LICENSE.txt (derived from CMaNGOS
classic-db, GPL-3.0): Data/Gather.lua, Data/Disenchant.lua and Data/Guides/*.lua. Only its
Data/Gather.lua is read, and only as text: it is parsed here as Lua table literals, never run (its
1.11 "packed" part, a table constructor string per entry, is parsed the same way). Its Data/Guides
are never read.

What is taken, and what is left out (the owner's rules: nothing with no stated license; see
LICENSE.md):
- Data/Gather.lua: gathering nodes, skinnable creatures and what each gives (CMaNGOS classic-db),
  every zone's spawn points for them, its fishing and its cloth droppers. Left out:
  * (with KEEP_ITEMTREE False only: the rule before 2026-12-10) the rows it marks "i<entry>" and
    "t<zone>" (skinning and open-water fishing loot ItemTree's players recorded; ItemTree states no
    license); KEEP_ITEMTREE True (owner decision 2026-12-10) ships them;
  * "x393", a creature with no loot in any input;
  * "water" (open-water fishing points Professionally Lost itself says it doesn't read), the
    trainers and rank NPCs (Recipes' own Ranks.lua has them), "smelt" (Recipes' own recipe data has
    Mining's smelting), the "index" lists, and the English names of creatures and of the creatures
    leading a cloth spot (the game's own are shown).
  Taken as they are: "territory" (uiMapID -> "A"/"H", the client's AreaTable FactionGroupMask: whose
  ground a zone is) as GatherTerritory, and "sides" (creature -> "A"/"H": a creature only that
  faction farms) as GatherSides.
  Points in Forever's new zones (GATHERLITE_ZONES) come from GatherLite (MIT), which takes them from
  Wowhead: kept, marked from = "GatherLite" in the zone's row, after the check --gatherlite runs
  (see the report; method and results in README.md).
- Data/Guides/*.lua and Data/Disenchant.lua are no longer read: Glowey's Recipes used none of what
  was taken from them (specializations, tool stand-ins, made-on-demand and rare materials, disenchant
  groups and bands; ForeverRecipes' Data/Disenchant.lua here says what each item disenchants into).

Every header line of the file read is carried into the file written (the ForeverDB.net line among
them, as its GPL-3.0 section 7(b) term asks).

Each spawn point in the zone it belongs to (assign_zones): Professionally Lost's file puts a spawn in
every zone whose map rectangle holds it, so neighbors bleed into each other (the Barrens' creatures
in Mulgore, Burning Steppes' Black Lotus at the top edge of Elwynn Forest's map; about half of all
points sit in two zones or more). The game client's own UiMapAssignment table (build BUILD below,
read through wago.tools as Tools/client.py reads the client's tables: game data, facts) gives each
zone map's world rectangle, so every point is put back into world coordinates and a spawn listed by
several zones is found as one. It is kept in one zone only: of the zones whose ground it stands on
(zone_shapes: the highlight the world map lays over each zone on its continent, the client's
UiMapArt.HighlightFileDataID texture, read from the local client export and the game's files through
tools/gamedata's TACTTool), else of those whose ground isn't known, else of all, the one whose levels
fit it (a creature's levels, a node's skill as levels at 5 skill a level, against the zone's), and of
those the one it sits deepest inside (its distance in yards to that zone map's nearest edge). (Levels
first, the Barrens' herbs round Lushwater Oasis went to Mulgore: Peacebloom's skill sits nearer
Mulgore's levels.) The client's UiMapAssignment has one row a zone map, the whole map (UiMin 0,0 to
UiMax 1,1, with the zone's own AreaID), so a spawn that only one zone lists stays where it is. Without
--uimap FILE (the table's CSV, https://wago.tools/db2/UiMapAssignment/csv?build=BUILD; the local
export's uimapassignment.csv with its X[0] columns renamed X_0 serves too) it is downloaded.
--no-shapes leaves the ground out (the rule before 5.2.0).
"""
import csv, io, os, re, sys, urllib.request

sys.dont_write_bytecode = True

ARGS = sys.argv[1:]


def opt(name):
	return ARGS[ARGS.index(name) + 1] if name in ARGS else None


GATHERLITE = opt('--gatherlite')
REPORT = opt('--report')
UIMAP = opt('--uimap')
BUILD = '1.60.1.71309'      # the client build of Professionally Lost 1.11.1's data (its ForeverDB line)
GAMEDATA = opt('--gamedata') or 'E:/daylight/gamedata/' + BUILD
TACT = opt('--tact') or 'E:/daylight/tools/gamedata/bin/TACTTool/TACTTool.exe'
WOW = opt('--wow') or 'D:/World of Warcraft'
SHAPES = '--no-shapes' not in ARGS
# EG Link's open data (Tools/eggather.py), the repo's data/wowf folder; --no-eglink leaves it out.
EGLINK = None if '--no-eglink' in ARGS else (opt('--eglink') or 'E:/daylight/reference/eglink/repo/data/wowf')
EG_CREDIT = 'Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0'
EG_WHERE = 'https://creativecommons.org/licenses/by/4.0/; https://github.com/JIVESCORP/eg-link-output-wowf'
SKIP = {GATHERLITE, REPORT, UIMAP, opt('--gamedata'), opt('--tact'), opt('--wow'), opt('--eglink')}
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PL = next((a for a in ARGS if not a.startswith('--') and a not in SKIP),
	r'D:\World of Warcraft\_forever_\Interface\AddOns\ProfessionallyLost')
DATA = os.path.join(PL, 'Data')

# Forever's new zones, whose herb and ore points Professionally Lost took from GatherLite (its
# Gather.lua header names Zephras Isle, Riverglades and Shen'dralas; Mount Hyjal's points match
# GatherLite's one for one too: --gatherlite shows it).
GATHERLITE_ZONES = {2482: 'Mount Hyjal', 2521: 'Zephras Isle', 2548: 'Riverglades', 2652: "Shen'dralas"}
GATHER_LINES = (182, 186, 393, 185)      # Herbalism, Mining, Skinning, Cooking (a creature's meat)

# --------------------------------------------------------------------------------------------
# Reading Lua table literals (never run)
# --------------------------------------------------------------------------------------------

TOK = re.compile(r'\s*(?:(--\[\[.*?\]\])|(--[^\n]*)|("(?:[^"\\\n]|\\.)*")|(\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)|(true|false|nil)|([A-Za-z_]\w*)|(\.\.\.|==|~=|.))', re.S)


def unescape(s):
	return re.sub(r'\\(.)', lambda m: {'n': '\n', 't': '\t'}.get(m.group(1), m.group(1)), s)


def tokens(s):
	pos, out, n = 0, [], len(s)
	while pos < n:
		m = TOK.match(s, pos)
		if not m or m.end() == pos:
			break
		pos = m.end()
		if m.group(1) is not None or m.group(2) is not None:
			continue
		if m.group(3) is not None:
			out.append(('s', unescape(m.group(3)[1:-1])))
		elif m.group(4) is not None:
			v = m.group(4)
			out.append(('n', float(v) if any(c in v for c in '.eE') else int(v)))
		elif m.group(5) is not None:
			out.append(('k', {'true': True, 'false': False, 'nil': None}[m.group(5)]))
		elif m.group(6) is not None:
			out.append(('i', m.group(6)))
		elif m.group(7).strip():
			out.append(('p', m.group(7)))
	return out


class Parser:
	def __init__(self, toks, i=0):
		self.t, self.i = toks, i

	def peek(self, k=0):
		return self.t[self.i + k] if self.i + k < len(self.t) else ('e', None)

	def take(self):
		self.i += 1
		return self.t[self.i - 1]

	def expect(self, v):
		t = self.take()
		if t != ('p', v):
			raise ValueError('expected %r at token %d, got %r' % (v, self.i, t))

	def value(self):
		t = self.take()
		if t[0] in ('s', 'n', 'k'):
			return t[1]
		if t == ('p', '-') and self.peek()[0] == 'n':
			return -self.take()[1]
		if t == ('p', '{'):
			return self.table()
		raise ValueError('unexpected %r at token %d' % (t, self.i))

	def table(self):
		arr, hsh = [], {}
		while True:
			t = self.peek()
			if t == ('p', '}'):
				self.take()
				break
			if t == ('p', '['):
				self.take()
				k = self.value()
				self.expect(']')
				self.expect('=')
				hsh[k] = self.value()
			elif t[0] == 'i' and self.peek(1) == ('p', '='):
				self.take()
				self.take()
				hsh[t[1]] = self.value()
			else:
				arr.append(self.value())
			if self.peek() in (('p', ','), ('p', ';')):
				self.take()
		if hsh:
			for i, v in enumerate(arr):
				hsh[i + 1] = v
			return hsh
		return arr


def tables(src):
	"""Every `name = { ... }` / `name[key] = { ... }` in a file: [(name, key or None, table)]."""
	toks = tokens(src)
	out, i = [], 0
	while i < len(toks):
		if toks[i] == ('p', '=') and i + 1 < len(toks) and toks[i + 1] == ('p', '{'):
			key = None
			j = i - 1
			if toks[j] == ('p', ']'):
				key = toks[j - 1][1]
				j -= 3
			name = toks[j][1] if toks[j][0] == 'i' else None
			p = Parser(toks, i + 2)
			out.append((name, key, p.table()))
			i = p.i
		else:
			i += 1
	return out


def read(path):
	with open(path, encoding='utf-8') as fh:
		return fh.read()


def header(src):
	"""The file's comment lines up to its first table (its notices), as they are."""
	out = []
	for line in src.splitlines():
		if line.startswith('--'):
			out.append(line.rstrip())
		elif '= {' in line:
			break
	return out

# --------------------------------------------------------------------------------------------
# Spawn points: 5 characters each, base-92 digits (ASCII 33-126 without the double quote and the
# backslash): x (2 digits), y (2 digits) out of 92*92-1, then the spawn count.
# --------------------------------------------------------------------------------------------

DIGITS = [c for c in map(chr, range(33, 127)) if c not in (chr(34), chr(92))]
DIGIT = {c: i for i, c in enumerate(DIGITS)}


def clusters(s):
	return [s[i:i + 5] for i in range(0, len(s), 5)]


def decode(c):
	return ((DIGIT[c[0]] * 92 + DIGIT[c[1]]) / 8463, (DIGIT[c[2]] * 92 + DIGIT[c[3]]) / 8463, DIGIT[c[4]])

# --------------------------------------------------------------------------------------------
# Each spawn point in the zone it belongs to (the header: "Each spawn point in the zone ...")
# --------------------------------------------------------------------------------------------


def uimap_rects():
	"""uiMapID -> (continent map id, min x, min y, max x, max y): each zone map's world rectangle."""
	if UIMAP:
		text = read(UIMAP)
	else:
		url = 'https://wago.tools/db2/UiMapAssignment/csv?build=%s' % BUILD
		req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
		with urllib.request.urlopen(req, timeout=120) as r:
			text = r.read().decode('utf-8')
	rects = {}
	for row in csv.DictReader(io.StringIO(text)):
		# (Only a row for the whole map: a zone's own. The table has nothing else for these maps.)
		if (row['UiMin_0'], row['UiMin_1'], row['UiMax_0'], row['UiMax_1']) != ('0', '0', '1', '1'):
			continue
		rects[int(row['UiMapID'])] = (int(row['MapID']), float(row['Region_0']), float(row['Region_1']),
			float(row['Region_3']), float(row['Region_4']))
	return rects


# A zone's own ground, from the client: the highlight the world map lays over a zone on its continent
# (UiMapXMapArt -> UiMapArt.HighlightFileDataID, interface/worldmap/<zone>/<zone>highlight.blp). It is
# the zone map's 1002 x 668 drawn into the texture's width (so its top 668/1002 of the rows), lit where
# the zone's ground is: Mulgore's is the valley between its ridges. Read from the local client export
# (game-data skill: E:/daylight/gamedata/<build>/DBFilesClient) and, for the texture, the game's own
# files through TACTTool (tools/gamedata/bin), cached in the export's worldmap-highlight folder.
# Pillow decodes BLP. Facts from the game, used to sort points only; nothing of it is written out.
SHAPE_GROW = 1      # texels a lit texel reaches (about 50 yards on a zone map): the ridge at its edge
SHAPE_SLACK = 6     # rows a texture may be lit past its map's rows (blur) before it doesn't fit the rule


def zone_shapes(zone_ids):
	"""uiMapID -> (width, rows, set of (x, y) lit texels, grown): a zone's ground. A zone without a
	highlight (or one not laid out as above) is left out: no shape known."""
	try:
		from PIL import Image
	except ImportError:
		sys.exit('zone shapes need Pillow (pip install pillow): or pass --no-shapes to keep the old rule')
	tables = os.path.join(GAMEDATA, 'DBFilesClient')
	if not os.path.isdir(tables):
		sys.exit('zone shapes: no client export at %s (game-data skill: tools/gamedata/extract.py), '
			'or pass --gamedata DIR / --no-shapes' % GAMEDATA)
	art = {}
	with open(os.path.join(tables, 'uimapxmapart.csv'), encoding='utf-8') as fh:
		for row in csv.DictReader(fh):
			if row['PhaseID'] == '0':
				art.setdefault(int(row['UiMapID']), row['UiMapArtID'])
	with open(os.path.join(tables, 'uimapart.csv'), encoding='utf-8') as fh:
		file_of = {row['ID']: row['HighlightFileDataID'] for row in csv.DictReader(fh)}
	cache = os.path.join(GAMEDATA, 'worldmap-highlight')
	os.makedirs(cache, exist_ok=True)
	shapes, none = {}, []
	for zid in sorted(zone_ids):
		fid = file_of.get(art.get(zid), '0')
		if fid in ('', '0'):
			none.append(zid)
			continue
		path = os.path.join(cache, fid + '.blp')
		if not os.path.exists(path):
			import subprocess
			subprocess.run([TACT, '-p', 'wowf', '-d', WOW, '-m', 'fdid', '-i', fid, '-o', path],
				capture_output=True)
		if not os.path.exists(path):
			sys.exit('zone shapes: TACTTool could not read file %s (%s)' % (fid, TACT))
		img = Image.open(path).convert('L')
		w, h = img.size
		rows = round(w * 668 / 1002)
		px = img.load()
		lit = {(x, y) for y in range(h) for x in range(w) if px[x, y] > 0}
		if not lit or max(y for _, y in lit) >= rows + SHAPE_SLACK:
			none.append(zid)
			continue
		grown = {(x + dx, y + dy) for x, y in lit
			for dx in range(-SHAPE_GROW, SHAPE_GROW + 1) for dy in range(-SHAPE_GROW, SHAPE_GROW + 1)}
		shapes[zid] = (w, rows, grown)
	say('zone shapes (world map highlights): %d zones; none known for %s'
		% (len(shapes), ', '.join(map(str, none)) or 'none'))
	return shapes


def on_ground(shape, mx, my):
	"""True when the zone-map point (0-1) is on the zone's ground, False when not."""
	w, rows, grown = shape
	return (min(int(mx * w), w - 1), min(int(my * rows), rows - 1)) in grown


def level_gap(lo, hi, zlo, zhi):
	return max(0, zlo - hi, lo - zhi)


def assign_zones(zones, mobs, nodes):
	"""Drops, from every zone but its own, a spawn several zones list (zones' 'mobs' and 'nodes'
	strings rewritten). Returns (points dropped, by kind)."""
	rects = uimap_rects()
	say('UiMapAssignment (client build %s): %d zone maps' % (BUILD, len(rects)))
	shapes = zone_shapes([z for z in zones if 'inst' not in zones[z]]) if SHAPES else {}
	CELL = 4                 # yards: a spawn's spot in two zones differs by under a yard
	groups = {}              # (kind, entry, continent, cell x, cell y) -> [ { zone, at, deep } ]
	where = []               # every point: (zone, kind, entry, cluster index, group)
	for zid in sorted(zones):
		z = zones[zid]
		rect = rects.get(zid)
		if not rect or 'inst' in z:
			continue
		m, x0, y0, x1, y1 = rect
		for kind in ('mobs', 'nodes'):
			for entry, sp in z.get(kind, {}).items():
				for i, c in enumerate(clusters(sp)):
					mx, my, _ = decode(c)
					# (A map's x runs along the world's -y, its y along the world's -x.)
					wy, wx = y1 - mx * (y1 - y0), x1 - my * (x1 - x0)
					deep = min(wx - x0, x1 - wx, wy - y0, y1 - wy)
					cx, cy = int(wx // CELL), int(wy // CELL)
					found = None
					for dx in (-1, 0, 1):
						for dy in (-1, 0, 1):
							for g in groups.get((kind, entry, m, cx + dx, cy + dy), ()):
								if abs(g['wx'] - wx) <= 2 and abs(g['wy'] - wy) <= 2:
									found = g
					if not found:
						found = {'wx': wx, 'wy': wy, 'in': {}}
						groups.setdefault((kind, entry, m, cx, cy), []).append(found)
					found['in'].setdefault(zid, deep)
					if zid in shapes:
						found.setdefault('ground', {})[zid] = on_ground(shapes[zid], mx, my)
					where.append((zid, kind, entry, i, found))

	def fit(kind, entry, zid):
		zlo, zhi = zones[zid]['lvl']
		if kind == 'mobs':
			rec = mobs.get(entry)
			return level_gap(rec[1], rec[2], zlo, zhi) if rec else 0
		rec = nodes.get(entry)
		skill = rec[1] if rec else None
		if not isinstance(skill, (int, float)):
			return 0
		# (A node's skill as levels: the game's gathering bands run about 5 skill a level.)
		return level_gap(skill / 5 - 10, skill / 5, zlo, zhi)

	owner = {}
	for zid, kind, entry, i, g in where:
		if id(g) in owner or len(g['in']) < 2:
			continue
		# (On the ground of one or more of the zones: one of those; else one whose ground isn't known;
		# else any. Of those, the levels' rule, then the deepest.)
		ground = g.get('ground', {})
		pick = ([zz for zz in g['in'] if ground.get(zz)] or [zz for zz in g['in'] if zz not in ground]
			or list(g['in']))
		owner[id(g)] = min(pick, key=lambda zz: (fit(kind, entry, zz), -g['in'][zz], zz))
	drop = {}
	for zid, kind, entry, i, g in where:
		if len(g['in']) > 1 and owner[id(g)] != zid:
			drop.setdefault((zid, kind, entry), set()).add(i)
	counts = {'mobs': 0, 'nodes': 0}
	for (zid, kind, entry), idx in drop.items():
		kept = [c for i, c in enumerate(clusters(zones[zid][kind][entry])) if i not in idx]
		counts[kind] += len(idx)
		if kept:
			zones[zid][kind][entry] = ''.join(kept)
		else:
			del zones[zid][kind][entry]
	shared = sum(1 for gl in groups.values() for g in gl if len(g['in']) > 1)
	say('  spawns several zones listed: %d; points taken out of the other zones: %d of creatures, %d of nodes'
		% (shared, counts['mobs'], counts['nodes']))
	edge_filter(zones, nodes, rects, shapes)
	return counts


# Herb and ore points piled on a zone map's edge (2026-12-09, M2/M3): Professionally Lost's file has
# spawns of the zone next door pressed onto the map's border (Durotar's Mageroyal at x 0.2 is the
# Barrens' 45.3, 36.6; both Deadwind Pass points at x 99.6), and only a spawn several zones list is
# sorted by assign_zones. Such a point's true place is lost, and the neighbor lists the real spawn, so
# it is dropped: a herb or ore point within EDGE of the map's border that is off the zone's own ground
# (zones with a known shape), or, for a zone with no shape (Silithus, Mount Hyjal, Zephras Isle, the
# cities), that stands inside another gathered zone's world rectangle on the same continent.
EDGE = 0.005
ORE_HERB = (182, 186)


def edge_filter(zones, nodes, rects, shapes):
	gathered = [zid for zid in zones if 'inst' not in zones[zid] and zones[zid].get('nodes') and zid in rects]
	dropped = {}
	for zid in sorted(gathered):
		z = zones[zid]
		m, x0, y0, x1, y1 = rects[zid]
		for entry in list(z['nodes']):
			rec = nodes.get(entry)
			line = rec[3] if rec else None
			if line not in ORE_HERB:
				continue
			kept = []
			for c in clusters(z['nodes'][entry]):
				mx, my, _ = decode(c)
				edge = mx < EDGE or mx > 1 - EDGE or my < EDGE or my > 1 - EDGE
				off = False
				if edge:
					if zid in shapes:
						off = not on_ground(shapes[zid], mx, my)
					else:
						wy, wx = y1 - mx * (y1 - y0), x1 - my * (x1 - x0)
						for other in gathered:
							if other == zid:
								continue
							om, ox0, oy0, ox1, oy1 = rects[other]
							if om == m and ox0 <= wx <= ox1 and oy0 <= wy <= oy1:
								off = True
								break
				if off:
					dropped[zid] = dropped.get(zid, 0) + 1
				else:
					kept.append(c)
			if kept:
				z['nodes'][entry] = ''.join(kept)
			else:
				del z['nodes'][entry]
	say('  herb and ore points piled on a map edge, dropped: %d in %d zones (%s)' % (sum(dropped.values()), len(dropped),
		', '.join('%d: %d' % (k, v) for k, v in sorted(dropped.items()))))
	return dropped

# --------------------------------------------------------------------------------------------
# Writing Lua
# --------------------------------------------------------------------------------------------


def lua(v):
	if v is None:
		return 'nil'
	if v is True:
		return 'true'
	if v is False:
		return 'false'
	if isinstance(v, int):
		return str(v)
	if isinstance(v, float):
		if v == int(v):
			return str(int(v))
		return ('%.3f' % v).rstrip('0').rstrip('.')
	if isinstance(v, str):
		return '"' + v.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'
	if isinstance(v, (list, tuple)):
		return '{ ' + ', '.join(lua(x) for x in v) + ' }' if v else '{}'
	if isinstance(v, dict):
		parts = []
		for k in sorted(v, key=lambda k: (isinstance(k, str), k)):
			if isinstance(k, str) and re.match(r'^[A-Za-z_]\w*$', k):
				parts.append('%s = %s' % (k, lua(v[k])))
			else:
				parts.append('[%s] = %s' % (lua(k), lua(v[k])))
		return '{ ' + ', '.join(parts) + ' }' if parts else '{}'
	raise TypeError(type(v))


def block(name, rows, comment=None):
	out = []
	if comment:
		out += ['-- ' + c for c in comment]
	out.append('ns.%s = {' % name)
	for k in sorted(rows, key=lambda k: (isinstance(k, str), k)):
		out.append('\t[%s] = %s,' % (lua(k), lua(rows[k])))
	out.append('}')
	return out

# --------------------------------------------------------------------------------------------
# Gather.lua
# --------------------------------------------------------------------------------------------

report = []


def say(line):
	report.append(line)
	print(line)


def unpack(G):
	"""Professionally Lost 1.11's "packed" part: loot, mobs and the heavy fields of zones as one table
	constructor string per key (parsed as literals here, as the rest)."""
	packed = G.get('packed')
	if not packed:
		return
	def lit(s):
		return Parser(tokens(s)).value()
	G['loot'] = {k: lit(v) for k, v in packed.get('loot', {}).items()}
	G['mobs'] = {k: lit(v) for k, v in packed.get('mobs', {}).items()}
	for zid, s in packed.get('zones', {}).items():
		G['zones'].setdefault(zid, {}).update(lit(s))
	say('packed part read: %d loot rows, %d creatures, %d zones' % (len(G['loot']), len(G['mobs']), len(packed.get('zones', {}))))


def previous():
	"""The Gather.lua this script wrote before: (GatherLoot, GatherZones), or ({}, {})."""
	path = os.path.join(ROOT, 'DaylightRecipes_GatherData', 'Gather.lua')
	if not os.path.exists(path):
		return {}, {}
	found = {name: t for name, _, t in tables(read(path))}
	return found.get('GatherLoot', {}), found.get('GatherZones', {})


# Owner decision 2026-12-10 ("ship it anyway"): ItemTree's rows (i<entry> skinning, t<zone> open-water
# fishing) are kept and shipped, used until proven false; they replace the 2026-12-07 rule that left
# them out. False puts the old rule back.
KEEP_ITEMTREE = True


def itemtree_key(k):
	if KEEP_ITEMTREE:
		return False
	return isinstance(k, str) and (k.startswith('i') or k.startswith('t'))


# Zone levels corrected (2026-12-25): uiMapID -> (lo, hi), written instead of the source's, which counts
# neighbors' creatures into a zone (Felwood 18-51, Darkshore 11-49, Mount Hyjal 1-60). From the client's
# export 1.60.1.71542: the subzones of Felwood (47-54) and Deadwind Pass (50-60), and groupfinderactivity.csv
# (Felwood 46-60, Darkshore 8-24, Mount Hyjal 55-60, Zephras Isle 1-14), which each range lies inside. The
# last three are also G.ZONE_LEVELS in Gathering.lua. Only the row written changes: assign_zones sorts the
# spawns by the source's levels, as before.
ZONE_LEVELS = {
	1430: (50, 57),      # Deadwind Pass
	1439: (11, 19),      # Darkshore
	1448: (47, 54),      # Felwood
	1450: (50, 60),      # Moonglade
	2482: (55, 60),      # Mount Hyjal
	2521: (1, 12),       # Zephras Isle
}

# Second IDs of nodes the source has under another (2026-12-25): ID -> the known node, whose skill, loot
# and name it gets (no spawns of its own). Same name in EG Link's object_details and same skill in the
# client's Lock table (export 1.60.1.71542). Left out, as no source gives their loot: Indurium (19903),
# Icecap (619105) and the Wilting herbs (677486, 677487).
NODE_ALIASES = {
	1667: 1610,                                                     # Incendicite Mineral Vein
	2055: 1731, 3763: 1731, 103713: 1731,                           # Copper Vein
	2054: 1732, 3764: 1732, 103711: 1732,                           # Tin Vein
	105569: 1733,                                                   # Silver Vein
	150080: 1734,                                                   # Gold Vein
	150079: 2040, 176645: 2040,                                     # Mithril Deposit
	150081: 2047, 181108: 2047,                                     # Truesilver Deposit
	150082: 324, 176643: 324,                                       # Small Thorium Vein
	3724: 1618, 3725: 1617, 3726: 1619,                             # Peacebloom, Silverleaf, Earthroot
	3727: 1620, 3729: 1621, 3730: 1622,                             # Mageroyal, Briarthorn, Bruiseweed
	176642: 142141, 176636: 142142, 176637: 142145,                 # Arthas' Tears, Sungrass, Gromsblood
	176638: 176583, 176639: 176584, 176640: 176586, 176641: 176587, # Golden Sansam, Dreamfoil, Mountain Silversage, Plaguebloom
}


def gather():
	src = read(os.path.join(DATA, 'Gather.lua'))
	notices = header(src)
	# (Only the data table: the file ends in code since 1.11, never read.)
	end = src.find(chr(10) + '}' + chr(10))
	G = next(t for name, _, t in tables(src[:end + 3] if end >= 0 else src) if name == 'GatherData')
	unpack(G)
	loot, mobs, nodes, zones = G['loot'], G['mobs'], G['nodes'], G['zones']
	assign_zones(zones, mobs, nodes)
	itemtree = {k for k in loot if itemtree_key(k)}
	prev_loot, prev_zones = previous()
	kept_fish = 0
	empty = {k for k, v in loot.items() if not v}
	say('Gather.lua: %d loot rows, %d creatures, %d nodes, %d zones' % (len(loot), len(mobs), len(nodes), len(zones)))
	say('  ItemTree loot rows (i<entry>, t<zone>) %s; left out: %d ItemTree rows, %d rows with no loot (%s)' % ('kept' if KEEP_ITEMTREE else 'left out', len(itemtree), len(empty), ', '.join(sorted(empty))))
	out_mobs, dropped_mobs = {}, set()
	for entry, (name, lo, hi, keys) in mobs.items():
		row = [lo, hi]
		for line in sorted(keys):
			key = keys[line]
			if line in GATHER_LINES and key not in itemtree and key not in empty:
				row += [line, key]
		if len(row) > 2:
			out_mobs[entry] = row
		else:
			dropped_mobs.add(entry)
	say('  creatures left out (no loot once those go): %d' % len(dropped_mobs))
	out_nodes = {}
	for entry, rec in nodes.items():
		name, skill, key, line = rec[0], rec[1], rec[2], rec[3]
		# (A node that gives nothing is a quest object, not a gathering node: left out.)
		if key not in empty:
			out_nodes[entry] = [skill if skill is not None else False, key, line, name]
	say('  nodes left out (they give nothing: quest objects): %d' % (len(nodes) - len(out_nodes)))
	out_zones, points_dropped = {}, 0
	used = set()
	for zid, z in zones.items():
		lo, hi = ZONE_LEVELS.get(zid) or (z['lvl'][0], z['lvl'][1])
		row = {'map': z['map'], 'w': z['w'], 'h': z['h'], 'lo': lo, 'hi': hi}
		if 'inst' in z:
			row['inst'] = z['inst']
		if zid in GATHERLITE_ZONES:
			row['from'] = 'GatherLite'
		# A kind's spawns: every point's count, a point several kinds share by this kind's share.
		share = {}
		for m in z.get('mix', []):
			for c in clusters(m[0]):
				for entry, pct in m[1].items():
					share[(entry, c)] = pct / 100
		mrows = {}
		for entry, s in z.get('mobs', {}).items():
			if entry in out_mobs:
				mrows[entry] = [sum(decode(c)[2] for c in clusters(s)), s]
				for i in range(3, len(out_mobs[entry]), 2):
					used.add(out_mobs[entry][i])
			else:
				points_dropped += len(clusters(s))
		if mrows:
			row['mobs'] = mrows
		nrows = {}
		for entry, s in z.get('nodes', {}).items():
			if entry not in out_nodes:
				points_dropped += len(clusters(s))
				continue
			n = sum(decode(c)[2] * share.get((entry, c), 1) for c in clusters(s))
			nrows[entry] = [round(n, 1), s]
			used.add(out_nodes[entry][1])
		if nrows:
			row['nodes'] = nrows
		if 'fish' in z:
			key = z['fish']['loot']
			if itemtree_key(key):
				# (ItemTree's catch: the classic table the previous import had for the zone, if any.)
				old = (prev_zones.get(zid) or {}).get('fish')
				key = old[1] if old and not itemtree_key(old[1]) else None
				if key and key not in loot and key in prev_loot:
					flat = prev_loot[key]
					loot[key] = [[flat[i], flat[i + 1], flat[i + 2]] for i in range(0, len(flat), 3)]
				if key and key in loot:
					kept_fish += 1
				else:
					key = None
			if key:
				row['fish'] = [z['fish']['base'], key]
				used.add(key)
		if 'cloth' in z:
			cloth = {}
			for item, bands in z['cloth'].items():
				# { need, lo, hi, kills, perKill, spots, about, type, who? }: "about" (English names) left out.
				cloth[item] = [[b[0], b[1], b[2], b[3], b[4], b[5], b[7]] + ([b[8]] if len(b) > 8 else []) for b in bands]
			row['cloth'] = cloth
		out_zones[zid] = row
	say('  spawn points left out with those creatures and nodes: %d' % points_dropped)
	# EG Link's supplement (Tools/eggather.py: Forever's new creatures, nodes, cloth and bonus materials;
	# CC BY 4.0), then the loot rows in use counted again: a source it gave a row of its own no longer
	# uses the shared classic one.
	estimate = {}
	if EGLINK:
		sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
		import eggather
		estimate = eggather.supplement(loot, out_mobs, out_nodes, out_zones, GAMEDATA, DIGITS, EGLINK, say)
		used = set()
		for z in out_zones.values():
			for entry in z.get('mobs', {}):
				used.update(out_mobs[entry][i] for i in range(3, len(out_mobs[entry]), 2))
			for entry in z.get('nodes', {}):
				used.add(out_nodes[entry][1])
			if 'fish' in z:
				used.add(z['fish'][1])
	# (After the supplement, so a known node's own row with bonus materials is the one shared.)
	aliased = 0
	for entry, known in sorted(NODE_ALIASES.items()):
		if entry not in out_nodes and known in out_nodes:
			out_nodes[entry] = list(out_nodes[known])
			aliased += 1
	say('  second IDs of known nodes added: %d of %d' % (aliased, len(NODE_ALIASES)))
	say('  zones whose ItemTree fishing (t<zone>) went back to the classic table: %d' % kept_fish)
	out_loot = {}
	for key, rows in loot.items():
		if key in used:
			flat = []
			for item, chance, count in rows:
				flat += [item, chance, count]
			out_loot[key] = flat
	say('  written: %d loot rows, %d creatures, %d nodes, %d zones' % (len(out_loot), len(out_mobs), len(out_nodes), len(out_zones)))
	return notices, out_loot, out_mobs, out_nodes, out_zones, G, estimate


def check_gatherlite(G):
	"""PL's points in GATHERLITE_ZONES against GatherLite's own file: each within 25 yards of one of
	GatherLite's points of the same node, and the other way."""
	if not GATHERLITE:
		say('GatherLite check: not run (pass --gatherlite <GatherLite>/plugins/database/data/forever.lua)')
		return
	GL = next(t for name, _, t in tables(read(GATHERLITE)) if name == 'predefined')
	for zid, zname in sorted(GATHERLITE_ZONES.items()):
		z = G['zones'][zid]
		w, h = z['w'], z['h']
		a_hit = a_all = b_hit = b_all = 0
		for entry, s in z.get('nodes', {}).items():
			pts = [decode(c)[:2] for c in clusters(s)]
			raw = GL.get(entry, {}).get(zid) or []
			gl = [(raw[i], raw[i + 1]) for i in range(0, len(raw), 2)]

			def near(p, others):
				return any(((p[0] - o[0]) * w) ** 2 + ((p[1] - o[1]) * h) ** 2 <= 625 for o in others)
			a_all += len(pts)
			a_hit += sum(1 for p in pts if near(p, gl))
			b_all += len(gl)
			b_hit += sum(1 for p in gl if near(p, pts))
		say('GatherLite check, %s (%d): %d of %d points within 25 yd of GatherLite\'s, %d of %d of GatherLite\'s within 25 yd of one'
			% (zname, zid, a_hit, a_all, b_hit, b_all))

# --------------------------------------------------------------------------------------------


GPL_HEAD = [
	'-- %s (GPL-3.0-only, LICENSE.md). Generated by DaylightRecipes_Data/Tools/proflost.py; do not edit by hand.',
	'-- Re-encoded from Professionally Lost\'s generated data (by PinnoWasHere; those files are GPL-3.0',
	'-- under its LICENSE.txt, derived from CMaNGOS classic-db, https://github.com/cmangos/classic-db, GPL-3.0).',
]
# What the header says of the licenses must be true of what is shipped (CurseForge audit COMPLY-A-1 /
# SANITY-A-2, 2026-12-17: it said "only the parts with a stated license" while the ItemTree rows shipped).
HEAD_LICENSED = ('-- Only the parts with a stated license are here: see the script\'s header and '
	'DaylightRecipes_Data/README.md.')
HEAD_ITEMTREE = [
	'-- Every part here has a stated license except ItemTree\'s loot rows (i<entry> skinning, t<zone> open-water',
	'-- fishing, below): ItemTree states no license. They come as Professionally Lost\'s GPL-3.0 Data/Gather.lua',
	'-- carries them, and ship by the owner\'s decision of 2026-12-10, used until shown wrong. See LICENSE.md,',
	'-- the script\'s header and DaylightRecipes_Data/README.md.',
]


def head(title):
	return [GPL_HEAD[0] % title] + GPL_HEAD[1:] + (HEAD_ITEMTREE if KEEP_ITEMTREE else [HEAD_LICENSED])


def write(path, lines):
	# (CRLF, as the files are kept in the working tree.)
	with open(path, 'w', encoding='utf-8', newline='\r\n') as fh:
		fh.write('\n'.join(lines) + '\n')
	say('wrote %s (%d KB)' % (os.path.relpath(path, ROOT), os.path.getsize(path) // 1024))


def main():
	notices, loot, mobs, nodes, zones, G, estimate = gather()
	territory = {k: v for k, v in (G.get('territory') or {}).items() if v in ('A', 'H')}
	sides = {k: v for k, v in (G.get('sides') or {}).items() if v in ('A', 'H') and k in mobs}
	say('territory: %d zone maps; sides: %d creatures' % (len(territory), len(sides)))
	check_gatherlite(G)
	# (EG Link's facts, when the supplement ran: its credit line, as CC BY 4.0 asks.)
	eg = [
		'-- Forever\'s new creatures, nodes and cloth, and its bonus materials (Tools/eggather.py: GatherEstimate',
		'-- names each chance it gave): ' + EG_CREDIT,
		'-- ' + EG_WHERE + '. Changed: only what the tables lack, in their form.',
	] if EGLINK else []
	out = head("Glowey's Recipes: Gathering Data") + eg + [
		'-- Professionally Lost\'s Data/Gather.lua says, of itself (its notices, kept as they are):',
	] + ['--  ' + n[2:] for n in notices if not n.startswith('-- Data: ForeverDB.net')] + [
		'-- Its "-- Data: ForeverDB.net" line, as it is (GPL-3.0 section 7(b): keep it):',
	] + [n for n in notices if n.startswith('-- Data: ForeverDB.net')] + [
		'-- The format of the tables below is in DaylightRecipes_Data/README.md ("Gathering data").',
		'local _, ns = ...',
		'',
	]
	out += block('GatherLoot', loot, ['loot key -> { item, chance %, average count, item, ... }'])
	out += block('GatherMobs', mobs, ['creature -> { min level, max level, skill line, loot key, skill line, loot key, ... }'])
	out += block('GatherNodes', nodes, ['node -> { skill (false: a fishing pool), loot key, skill line, English name (matched, never shown) }'])
	out += block('GatherZones', zones, ['uiMapID (100000 + map id: an instance) -> { map, w, h, lo, hi, inst, from, mobs, nodes, fish, cloth }'])
	out += block('GatherTerritory', territory, ['uiMapID -> "A" or "H": that faction\'s ground (the client\'s AreaTable FactionGroupMask); the rest is contested'])
	out += block('GatherSides', sides, ['creature -> "A" or "H": only that faction farms it (hostile to it alone)'])
	out += block('GatherEstimate', estimate, ['loot key -> { [item] = true }: that item\'s chance there is a count from players\' loot windows (EG Link)'])
	write(os.path.join(ROOT, 'DaylightRecipes_GatherData', 'Gather.lua'), out)

	# Every item the gathering tables have a place for: what a creature, a node or open water gives
	# (every loot row written is one of theirs), and the cloth a zone's creatures drop.
	items = {item: True for rows in loot.values() for item in rows[0::3]}
	for z in zones.values():
		for item in z.get('cloth', {}):
			items[item] = True
	say('GatherItems: %d items with a place to farm them' % len(items))
	out = head("Glowey's Recipes: Data") + eg + [
		'-- The items DaylightRecipes_GatherData/Gather.lua has a place for (from Professionally Lost\'s',
		'-- Data/Gather.lua, as that file): Glowey\'s Recipes loads the gathering tables for these only.',
		'-- Its "-- Data: ForeverDB.net" line, as it is (GPL-3.0 section 7(b): keep it):',
	] + [n for n in notices if n.startswith('-- Data: ForeverDB.net')] + [
		'-- The format is in README.md ("Gathering data").',
		'local _, ns = ...',
		'',
	]
	out += block('GatherItems', items, ['item -> true: something gives it (a node, a creature, open water, cloth)'])
	write(os.path.join(ROOT, 'Data', 'GatherItems.lua'), out)

	if REPORT:
		with open(REPORT, 'w', encoding='utf-8') as fh:
			fh.write('\n'.join(report) + '\n')


if __name__ == '__main__':
	main()
