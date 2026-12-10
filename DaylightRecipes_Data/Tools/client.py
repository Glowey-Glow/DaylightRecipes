"""Builds Data/Client.lua: what ForeverRecipes' tables leave out or have otherwise than the game.

ForeverRecipes' export (Data/Recipes.lua) drops every recipe whose gray skill is past 300, though
many of those are learned and made well before 300 (Runecloth Bandage: learned at 260, yellow at
260, gray at 320), and it widens recipes whose yellow and gray skill are the same (20/20 becomes
20/22/25). This script puts both right from the game's own tables, without touching the files
ForeverRecipes ships:

  ns.ClientRanges   recipe -> { yellow, gray } where Data/Recipes.lua differs from the client
  ns.ClientMats     recipe -> { item, count, ... }: the client's materials where Data/Recipes.lua's
                    row has others (set over that row as the file loads, then removed)
  ns.ClientRecipes  the recipes it lacks, in its own form (merged into ns.Recipes when loaded),
  ns.ClientMeta     with their meta, English names and the names of their items, and trainers
  ns.ClientNames    where known.
  ns.ClientLearn    recipe -> learn skill: for a recipe only an item teaches (no trainer row), the
                    item's RequiredSkillRank (ItemSparse), where Data/Recipes.lua's orange differs
  ns.ClientCooldowns recipe -> seconds between crafts, from the client's SpellCooldowns /
                    SpellCategory, set as RecipeMeta's cooldown for every recipe that has one
  ns.RecipeTools    recipe -> { tool... }: what the game asks to be carried to craft it (SpellTotems:
                    RequiredTotemCategoryID, a tool kind; Totem, one item, written as its negative id)
  ns.ToolItems      tool -> { item... }: the items that count for it (ItemSparse.TotemCategoryID of the
                    same TotemCategoryType whose TotemCategoryMask holds the kind's whole mask: a
                    Runed Arcanite Rod counts for a Runed Copper Rod; for an item tool, that item)
  ns.RecipeFocus    recipe -> station: what the game asks to stand by to craft it (an anvil, a forge,
                    a loom: SpellCastingRequirements.RequiresSpellFocus)
  ns.FocusNames     station -> its English name (SpellFocusObject; the game's own is shown in game)

Run from the DaylightRecipes_Data folder:

	python Tools/client.py --db2 <folder> --foreverdb <folder> [--fetch] [--report FILE]
	python Tools/polestar.py "<AddOns folder>"      (afterwards: sources for the new recipe items)

Where each field comes from:
  yellow, gray      the client's SkillLineAbility table (TrivialSkillLineRankLow / High); green is
                    halfway, as the game has it and as every row of Data/Recipes.lua does.
  materials         the client's SpellReagents.
  what it makes     the client's SpellEffect (effect 24, create item) and how many.
  the recipe item   the client's ItemEffect / ItemXItemEffect (the item that teaches the spell).
  names             the client's SpellName and ItemSparse (English; the game's own are shown).
  learn skill       for a recipe only an item teaches, the item's RequiredSkillRank in the client's
                    ItemSparse (what the game asks to learn it); otherwise ForeverDB.app's profession
                    pages (learnRank), which is where ForeverRecipes' own tables come from.
  cooldown          the client's SpellCooldowns (RecoveryTime, CategoryRecoveryTime) and the
                    SpellCategory of its SpellCategories row (ChargeRecoveryTime), the longest.
  trainers          ForeverDB.app (trainerNpcIds), only NPCs the data already places.
  which belong      a recipe is added when the client has it on one of our profession lines with a
                    gray skill, a name and materials, ForeverDB.app lists it, it can be learned
                    at 300 or below, and everything it takes and makes is an item the client has.
                    The client's other rows (unused and unreleased ones, which
                    ForeverDB.app leaves out too) and recipes learned past 300 are not.

--db2: the client tables as CSV. Preferred: the local export of the installed client,
      E:/daylight/gamedata/<build>/DBFilesClient (game-data skill: tools/gamedata/extract.py).
      Fallback: wago.tools (https://wago.tools/db2/<Table>/csv?build=<build>), which can be incomplete:
SkillLineAbility, SpellName, SpellReagents, SpellEffect, ItemSparse, ItemEffect, ItemXItemEffect,
SpellCooldowns, SpellCategories, SpellCategory, SpellTotems, TotemCategory, SpellCastingRequirements,
SpellFocusObject.
--foreverdb: the saved pages https://www.foreverdb.app/en/forever/professions/<slug> as <slug>.html.
--fetch downloads whatever of either is missing (BUILD below).
"""
import csv, json, os, re, sys, collections, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'Data', 'Client.lua')
BUILD = '1.60.1.71309'
TABLES = ('SkillLineAbility', 'SpellName', 'SpellReagents', 'SpellEffect', 'ItemSparse', 'ItemEffect', 'ItemXItemEffect',
	'SpellCooldowns', 'SpellCategories', 'SpellCategory', 'SpellTotems', 'TotemCategory',
	'SpellCastingRequirements', 'SpellFocusObject')
# (Fetched with them for the other generators: Tools/npcfactions.py reads the faction tables,
# Tools/foreverdb.py the Merchant's Favor costs.)
OTHER_TABLES = ('FactionTemplate', 'Faction', 'ItemExtendedCost', 'CurrencyTypes')
SLUGS = {'alchemy': 171, 'blacksmithing': 164, 'cooking': 185, 'enchanting': 333, 'engineering': 202, 'first-aid': 129,
	'leatherworking': 165, 'mining': 186, 'tailoring': 197}
LINES = {164: 'Blacksmithing', 165: 'Leatherworking', 171: 'Alchemy', 185: 'Cooking', 186: 'Mining', 197: 'Tailoring',
	202: 'Engineering', 333: 'Enchanting', 129: 'First Aid', 40: 'Poisons'}
TOP = 300
CREATE_ITEM = 24

# Taught by a trainer, but nobody has reported which one (ForeverDB.app names none): planned as
# "learn it first" without a place or a price. Only recipes confirmed to be in the game.
TRAINER_UNKNOWN = {
	18629: 'Runecloth Bandage: confirmed in the game by the plugin\'s author, 2026-11-20',
	18630: 'Heavy Runecloth Bandage: confirmed in the game by the plugin\'s author, 2026-11-20',
}


def arg(name):
	return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def fetch(url, path):
	req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
	with urllib.request.urlopen(req, timeout=120) as r:
		data = r.read()
	with open(path, 'wb') as f:
		f.write(data)
	print('fetched', os.path.basename(path), len(data))


def table(folder, name):
	csv.field_size_limit(10 ** 9)
	with open(os.path.join(folder, name + '.csv'), encoding='utf-8') as f:
		rows = list(csv.DictReader(f))
	# The local export (gamedata, DBC2CSV) names array columns X[0]; wago.tools names them X_0.
	if rows and any('[' in k for k in rows[0]):
		key = {k: re.sub(r'\[(\d+)\]$', lambda m: '_' + m.group(1), k) for k in rows[0]}
		rows = [{key[k]: v for k, v in r.items()} for r in rows]
	return rows


# --------------------------------------------------------------------------------------------
# ForeverDB.app's profession pages: the recipe objects in the page's data
# --------------------------------------------------------------------------------------------

def page_recipes(path):
	html = open(path, encoding='utf-8').read()
	bs = chr(92)
	chunks = []
	for m in re.finditer(r'self\.__next_f\.push\(\[1,("(?:[^"' + bs + bs + r']|' + bs + bs + r'.)*")\]\)', html):
		try:
			chunks.append(json.loads(m.group(1)))
		except ValueError:
			pass
	text = ''.join(chunks)
	out, i, dec = {}, 0, json.JSONDecoder()
	while True:
		i = text.find('{"skillLineAbilityId":', i)
		if i < 0:
			break
		try:
			obj, i = dec.raw_decode(text, i)
			out[obj['spellId']] = obj
		except ValueError:
			i += 1
	return out


# --------------------------------------------------------------------------------------------
# This plugin's own tables
# --------------------------------------------------------------------------------------------

def own():
	s = open(os.path.join(ROOT, 'Data', 'Recipes.lua'), encoding='utf-8').read()
	rec = s[s.index('ns.Recipes = {'):s.index('ns.RecipeMeta')]
	recipes, mats, teach = {}, {}, {}
	for m in re.finditer(r'^\[(\d+)\]=\{(\d+),\{(\d+),(\d+),(\d+),(\d+)\},\{([\d,]*)\},(?:\{[\d.,]+\}|false),(\d+|false),', rec, re.M):
		recipes[int(m.group(1))] = (int(m.group(2)),) + tuple(int(m.group(i)) for i in range(3, 7))
		flat = [int(x) for x in m.group(7).split(',') if x]
		mats[int(m.group(1))] = list(zip(flat[0::2], flat[1::2]))
		if m.group(8) != 'false':
			teach[int(m.group(1))] = int(m.group(8))
	names = s[s.index('ns.ItemNames = {'):]
	items = set(int(x) for x in re.findall(r'^\[(\d+)\]=', names, re.M))
	header = re.search(r'-- Build ([\d.]+); snapshot ([\d-]+)', s)
	n = open(os.path.join(ROOT, 'Data', 'Npcs.lua'), encoding='utf-8').read()
	npcs = set(int(x) for x in re.findall(r'^\[(\d+)\]=\{"', n[n.index('ns.Npcs = {'):n.index('ns.Quests')], re.M))
	src = open(os.path.join(ROOT, 'Data', 'Sources.lua'), encoding='utf-8').read()
	trained = set(int(x) for x in re.findall(r'^\[(\d+)\]=\{\{', src[src.index('ns.Trainers = {'):src.index('ns.AutomaticRecipes')], re.M))
	auto = set(int(x) for x in re.findall(r'^\[(\d+)\]=true', src[src.index('ns.AutomaticRecipes = {'):src.index('ns.AutomaticQuests')], re.M))
	return recipes, items, npcs, header, mats, teach, trained | auto


def q(s):
	return '"' + (s or '').replace('\\', '\\\\').replace('"', '\\"') + '"'


def num(v):
	return ('%.1f' % v) if isinstance(v, float) else str(v)


def main():
	db2, pages = arg('--db2'), arg('--foreverdb')
	if not db2 or not pages:
		sys.exit(__doc__)
	if '--fetch' in sys.argv:
		os.makedirs(db2, exist_ok=True)
		os.makedirs(pages, exist_ok=True)
		for t in TABLES + OTHER_TABLES:
			p = os.path.join(db2, t + '.csv')
			if not os.path.exists(p):
				fetch('https://wago.tools/db2/%s/csv?build=%s' % (t, BUILD), p)
		for slug in SLUGS:
			p = os.path.join(pages, slug + '.html')
			if not os.path.exists(p):
				fetch('https://www.foreverdb.app/en/forever/professions/' + slug, p)

	recipes, item_names, npcs, header, own_mats, own_teach, own_trained = own()

	# The client.
	sla = collections.defaultdict(list)
	for r in table(db2, 'SkillLineAbility'):
		line = int(r['SkillLine'])
		if line in LINES:
			sla[int(r['Spell'])].append((line, int(r['TrivialSkillLineRankLow']), int(r['TrivialSkillLineRankHigh'])))
	spell_name = {int(r['ID']): r['Name_lang'] for r in table(db2, 'SpellName')}
	reagents = {}
	for r in table(db2, 'SpellReagents'):
		reagents[int(r['SpellID'])] = [(int(r['Reagent_%d' % i]), int(r['ReagentCount_%d' % i])) for i in range(8)
			if int(r['Reagent_%d' % i]) > 0 and int(r['ReagentCount_%d' % i]) > 0]
	made = {}
	for r in table(db2, 'SpellEffect'):
		if int(r['Effect']) == CREATE_ITEM and int(r['EffectItemType']) > 0:
			made.setdefault(int(r['SpellID']), (int(r['EffectItemType']), float(r['EffectBasePointsF'])))
	item = {}
	for r in table(db2, 'ItemSparse'):
		item[int(r['ID'])] = (r['Display_lang'], int(r['RequiredSkill']), int(r['RequiredSkillRank']))
	# (Trigger 6: the item teaches the spell. An item that only casts it when used is no recipe.)
	effect = {int(r['ID']): int(r['SpellID']) for r in table(db2, 'ItemEffect') if int(r['TriggerType']) == 6}
	teaches = collections.defaultdict(list)
	for r in table(db2, 'ItemXItemEffect'):
		spell = effect.get(int(r['ItemEffectID']))
		if spell and int(r['ItemID']) in item:
			teaches[spell].append(int(r['ItemID']))

	# Cooldowns: the longest of SpellCooldowns' RecoveryTime / CategoryRecoveryTime and the charge
	# recovery of the spell's SpellCategory (the transmutes share category 310: 23 hours).
	cooldown = collections.Counter()
	for r in table(db2, 'SpellCooldowns'):
		s = int(r['SpellID'])
		cooldown[s] = max(cooldown[s], int(r['RecoveryTime']), int(r['CategoryRecoveryTime']))
	charge = {int(r['ID']): int(r['ChargeRecoveryTime']) for r in table(db2, 'SpellCategory')}
	for r in table(db2, 'SpellCategories'):
		s = int(r['SpellID'])
		cooldown[s] = max(cooldown[s], charge.get(int(r['Category']), 0))

	# ForeverDB.app.
	site = {}
	for slug, line in SLUGS.items():
		for spell, rec in page_recipes(os.path.join(pages, slug + '.html')).items():
			site[spell] = dict(rec, line=line)

	# 1. Yellow and gray where Data/Recipes.lua has them otherwise than the client.
	ranges = {}
	for spell, (line, _, yellow, _, gray) in sorted(recipes.items()):
		rows = [x for x in sla.get(spell, []) if x[0] == line]
		if rows and gray > 0 and (rows[0][1], rows[0][2]) != (yellow, gray):
			ranges[spell] = (rows[0][1], rows[0][2])

	# 1b. Materials where Data/Recipes.lua's row differs from the client's SpellReagents (a newer
	# build changed them: Green Woolen Bag 4 -> 5 bolts; SAF-T Tabs: Linen Cloth, not a Linen Shirt).
	# Compared as sets of (item, count): the order of the client's columns is no difference.
	mats_fix = {}
	for spell in sorted(recipes):
		client = reagents.get(spell)
		if client and own_mats.get(spell) is not None and sorted(client) != sorted(own_mats[spell]):
			if all(m[0] in item and item[m[0]][0] for m in client):
				mats_fix[spell] = client

	# 1c. Learn skill where only an item teaches the recipe: the item's RequiredSkillRank is what the
	# game asks (9-60 Battery Pack: 0 in Data/Recipes.lua, its schematic asks 125). A recipe a trainer
	# teaches too keeps its own (the trainer's skill is the server's, set by Data/Fixes.lua).
	learn_fix = {}
	for spell, (line, orange, _, _, _) in sorted(recipes.items()):
		it = own_teach.get(spell)
		if it and it in item and spell not in own_trained and item[it][2] > 0 and item[it][2] != orange:
			learn_fix[spell] = item[it][2]

	# 2. The client's recipes Data/Recipes.lua lacks, sorted into what they are.
	why = collections.defaultdict(list)
	added = {}
	for spell, rows in sorted(sla.items()):
		for line, yellow, gray in rows:
			if spell in recipes or spell in added or gray <= 0:
				continue
			name = spell_name.get(spell)
			mats = reagents.get(spell, [])
			s = site.get(spell)
			if not name:
				why['no name in the client (a placeholder)'].append(spell)
			elif not mats:
				why['no materials in the client (not a craft)'].append(spell)
			elif not s or s['line'] != line:
				why['not listed by ForeverDB.app (unused or unreleased)'].append(spell)
			elif (s.get('learnRank') or 0) > TOP:
				why['learned past 300'].append(spell)
			elif any(m[0] not in item or not item[m[0]][0] for m in mats) or (spell in made and made[spell][0] not in item):
				why['a material or product is no item in the client (unfinished)'].append(spell)
			elif (s['trivialRankLow'], s['trivialRankHigh']) != (yellow, gray):
				why['ForeverDB.app and the client disagree on its range'].append(spell)
			else:
				added[spell] = (line, yellow, gray, s)

	rows_out, meta_out, names_out, items_out, trainers_out = [], [], [], {}, []
	kinds = collections.Counter()
	per_line = collections.Counter()
	notes = []
	for spell, (line, yellow, gray, s) in sorted(added.items()):
		learn = s.get('learnRank') or 0
		mats = reagents[spell]
		out = made.get(spell)
		teach = None
		candidates = sorted(teaches.get(spell, []))
		if s.get('sourceItemId') in candidates:
			teach = s['sourceItemId']
		elif candidates:
			teach = candidates[0]
		usable = [n for n in (s.get('trainerNpcIds') or []) if n in npcs]
		if teach and item[teach][2] and item[teach][2] != learn:
			if usable:
				notes.append('%d %s: ForeverDB.app says learned at %d, its recipe item asks %d (a trainer teaches it: kept)' % (spell, spell_name[spell], learn, item[teach][2]))
			else:
				notes.append('%d %s: ForeverDB.app says learned at %d, its recipe item asks %d (set to the item\'s)' % (spell, spell_name[spell], learn, item[teach][2]))
				learn = item[teach][2]
		count = 1.0
		if out:
			lo, hi = s.get('numMadeMin'), s.get('numMadeMax')
			count = (lo + hi) / 2.0 if lo and hi else max(1.0, out[1])
		green = (yellow + gray) // 2
		rows_out.append('[%d]={%d,{%d,%d,%d,%d},{%s},%s,%s,0},' % (spell, line, learn, yellow, green, gray,
			','.join('%d,%d' % m for m in mats), ('{%d,%s}' % (out[0], num(count))) if out else 'false', teach or 'false'))
		meta = ['["requirementKnown"]=%s' % ('true' if learn > 0 else 'false'), '["thresholdsKnown"]=true']
		if cooldown[spell] > 0:
			meta.append('["cooldown"]=%d' % (cooldown[spell] // 1000))
		if usable:
			kind = 'taught by a trainer the data places'
			cost = s.get('learnCost') or 0
			trainers_out.append('[%d]={%s},' % (spell, ','.join('{%d,%d,%d}' % (n, cost, learn) for n in usable)))
		elif teach:
			kind = 'taught by a recipe item'
		elif spell in TRAINER_UNKNOWN:
			kind = 'taught by a trainer nobody has reported yet (confirmed in the game)'
			meta.append('["trainerUnknown"]=true')
		else:
			kind = 'no way to learn it found (planned only for a character who knows it)'
			meta.append('["knownOnly"]=true')
		kinds[kind] += 1
		per_line[(LINES[line], 'learned below 300' if learn < TOP else 'learned at 300')] += 1
		meta_out.append('[%d]={%s},' % (spell, ','.join(meta)))
		names_out.append('[%d]=%s,' % (spell, q(spell_name[spell])))
		for i in [m[0] for m in mats] + ([out[0]] if out else []) + ([teach] if teach else []):
			if i not in item_names and i in item and item[i][0]:
				items_out[i] = item[i][0]

	L = []
	w = L.append
	w('-- Generated by Tools/client.py; do not edit.')
	w('-- What ForeverRecipes\' tables leave out (recipes whose gray skill is past 300) or have otherwise')
	w('-- than the game (yellow and gray skill). Thresholds, materials, products, recipe items and names')
	w('-- from the game client\'s own tables, build %s (SkillLineAbility, SpellReagents, SpellEffect,' % BUILD)
	w('-- ItemEffect, ItemXItemEffect, SpellName, ItemSparse, SpellCooldowns, SpellCategories, SpellCategory;')
	w('-- read from the installed client\'s export). Learn skill (where a trainer teaches it) and trainers')
	w('-- from ForeverDB.app (https://foreverdb.app/), which ForeverRecipes\' tables are built from.')
	w('-- Game data and assets retain their respective rights.')
	w('local _, ns = ...')
	w('')
	w('-- Recipe -> { yellow, gray } as the client has them, where Data/Recipes.lua differs.')
	w('ns.ClientRanges = {')
	for spell in sorted(ranges):
		w('[%d]={%d,%d},' % (spell, ranges[spell][0], ranges[spell][1]))
	w('}')
	w('-- The recipes Data/Recipes.lua lacks, in its form: { line, { orange, yellow, green, gray },')
	w('-- { item, count, ... }, { made item, count } or false, recipe item or false, 0 }.')
	w('-- Recipe -> { item, count, ... }: the client\'s materials, where Data/Recipes.lua\'s row has others.')
	w('-- Set over that row\'s materials as this file loads (the client is the game\'s own record).')
	w('ns.ClientMats = {')
	for spell in sorted(mats_fix):
		w('[%d]={%s},' % (spell, ','.join('%d,%d' % m for m in mats_fix[spell])))
	w('}')
	w('-- Recipe -> learn skill: the RequiredSkillRank (ItemSparse) of the only item that teaches it, where')
	w('-- Data/Recipes.lua\'s orange differs. Set over that row\'s orange as this file loads.')
	w('ns.ClientLearn = {')
	for spell in sorted(learn_fix):
		w('[%d]=%d,' % (spell, learn_fix[spell]))
	w('}')
	w('-- Recipe -> seconds between crafts (SpellCooldowns, SpellCategory), every recipe that has one.')
	w('ns.ClientCooldowns = {')
	cds = {sp: cooldown[sp] // 1000 for sp in set(recipes) | set(added) if cooldown[sp] >= 1000}
	for spell in sorted(cds):
		w('[%d]=%d,' % (spell, cds[spell]))
	w('}')
	# Tools (SpellTotems, TotemCategory, ItemSparse.TotemCategoryID).
	cats = {int(r['ID']): (int(r['TotemCategoryType']), int(r['TotemCategoryMask'])) for r in table(db2, 'TotemCategory')}
	item_cat = {}
	for r in table(db2, 'ItemSparse'):
		if int(r['TotemCategoryID']) > 0:
			item_cat[int(r['ID'])] = int(r['TotemCategoryID'])
	ours = set(recipes) | set(added)
	tools = {}
	for r in table(db2, 'SpellTotems'):
		sp = int(r['SpellID'])
		if sp not in ours:
			continue
		need = [int(r['RequiredTotemCategoryID_%d' % i]) for i in range(2) if int(r['RequiredTotemCategoryID_%d' % i]) > 0]
		need += [-int(r['Totem_%d' % i]) for i in range(2) if int(r['Totem_%d' % i]) > 0]
		if need:
			tools[sp] = sorted(set(tools.get(sp, []) + need))
	tool_items = {}
	for k in sorted({k for v in tools.values() for k in v}):
		if k < 0:
			tool_items[k] = [-k]
			continue
		kind, mask = cats[k]
		tool_items[k] = sorted(i for i, c in item_cat.items() if c in cats and cats[c][0] == kind and cats[c][1] & mask == mask)
	w('-- Recipe -> { tool... }: what the game asks to be carried to craft it (SpellTotems: a tool kind,')
	w('-- RequiredTotemCategoryID; a negative number is one item, Totem).')
	w('ns.RecipeTools = {')
	for spell in sorted(tools):
		w('[%d]={%s},' % (spell, ','.join(str(k) for k in tools[spell])))
	w('}')
	w('-- Tool -> { item... }: the items that count for it (ItemSparse.TotemCategoryID of the same')
	w('-- TotemCategoryType holding the kind\'s whole TotemCategoryMask).')
	w('ns.ToolItems = {')
	for k in sorted(tool_items):
		w('[%d]={%s},' % (k, ','.join(str(i) for i in tool_items[k])))
	w('}')
	# Stations (SpellCastingRequirements.RequiresSpellFocus, SpellFocusObject).
	focus = {}
	for r in table(db2, 'SpellCastingRequirements'):
		sp, f = int(r['SpellID']), int(r['RequiresSpellFocus'])
		if sp in ours and f > 0:
			focus[sp] = f
	focus_names = {int(r['ID']): r['Name_lang'] for r in table(db2, 'SpellFocusObject')}
	w('-- Recipe -> station: what the game asks to stand by to craft it (SpellCastingRequirements.')
	w('-- RequiresSpellFocus: an anvil, a forge, a loom, a cooking fire).')
	w('ns.RecipeFocus = {')
	for spell in sorted(focus):
		w('[%d]=%d,' % (spell, focus[spell]))
	w('}')
	w('-- Station -> its English name (SpellFocusObject.Name_lang); the game\'s own is shown in game.')
	w('ns.FocusNames = {')
	for f in sorted(set(focus.values())):
		w('[%d]=%s,' % (f, q(focus_names.get(f, ''))))
	w('}')
	w('ns.ClientRecipes = {')
	L.extend(rows_out)
	w('}')
	w('-- Their meta, as ns.RecipeMeta\'s. cooldown: seconds between crafts. trainerUnknown: taught by a')
	w('-- trainer nobody has reported yet. knownOnly: no way to learn it is known (not listed as missing).')
	w('ns.ClientMeta = {')
	L.extend(meta_out)
	w('}')
	w('ns.ClientNames = {')
	L.extend(names_out)
	w('}')
	for spell in mats_fix:
		for i, _ in mats_fix[spell]:
			if i not in item_names and i in item and item[i][0]:
				items_out[i] = item[i][0]
	w('ns.ClientItemNames = {')
	for i in sorted(items_out):
		w('[%d]=%s,' % (i, q(items_out[i])))
	w('}')
	w('-- Recipe -> { { npc, copper, skill }, ... }, as ns.Trainers.')
	w('ns.ClientTrainers = {')
	L.extend(trainers_out)
	w('}')
	w('')
	w('-- Into ForeverRecipes\' own tables (a row of theirs always wins), so everything reads one set.')
	w('for _, pair in ipairs({ { "ClientRecipes", "Recipes" }, { "ClientMeta", "RecipeMeta" }, { "ClientNames", "RecipeNames" },')
	w('\t\t{ "ClientItemNames", "ItemNames" }, { "ClientTrainers", "Trainers" } }) do')
	w('\tlocal from, into = ns[pair[1]], ns[pair[2]]')
	w('\tif type(into) == "table" then')
	w('\t\tfor id, row in pairs(from) do')
	w('\t\t\tif into[id] == nil then into[id] = row end')
	w('\t\tend')
	w('\tend')
	w('\tns[pair[1]] = nil')
	w('end')
	w('-- The client\'s materials over the rows that have others.')
	w('if type(ns.Recipes) == "table" then')
	w('\tfor spell, list in pairs(ns.ClientMats) do')
	w('\t\tlocal row = ns.Recipes[spell]')
	w('\t\tif type(row) == "table" then row[3] = list end')
	w('\tend')
	w('end')
	w('ns.ClientMats = nil')
	w('-- The learn skill the recipe item asks, and the client\'s cooldowns, over the rows and their meta.')
	w('if type(ns.Recipes) == "table" then')
	w('\tfor spell, skill in pairs(ns.ClientLearn) do')
	w('\t\tlocal row = ns.Recipes[spell]')
	w('\t\tif type(row) == "table" and type(row[2]) == "table" then')
	w('\t\t\trow[2][1] = skill')
	w('\t\t\tlocal meta = type(ns.RecipeMeta) == "table" and ns.RecipeMeta[spell]')
	w('\t\t\tif type(meta) == "table" then meta.requirementKnown = true end')
	w('\t\tend')
	w('\tend')
	w('end')
	w('if type(ns.RecipeMeta) == "table" then')
	w('\tfor spell, seconds in pairs(ns.ClientCooldowns) do')
	w('\t\tlocal meta = ns.RecipeMeta[spell]')
	w('\t\tif type(meta) == "table" then meta.cooldown = seconds end')
	w('\tend')
	w('end')
	w('ns.ClientLearn, ns.ClientCooldowns = nil, nil')
	with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
		f.write('\n'.join(L) + '\n')

	R = []
	r = R.append
	r('Data/Recipes.lua: %d recipes (ForeverRecipes, build %s). Client build %s.' % (len(recipes), header.group(1) if header else '?', BUILD))
	r('Yellow/gray set right from the client: %d' % len(ranges))
	r('Materials set right from the client: %d' % len(mats_fix))
	r('Learn skill set to the recipe item\'s: %d' % len(learn_fix))
	r('Cooldowns from the client: %d' % len(cds))
	r('Recipes asking for a tool: %d (tools: %s)' % (len(tools), ', '.join('%d=%s' % (k, tool_items[k]) for k in sorted(tool_items))))
	r('Client recipes on our lines that Data/Recipes.lua lacks: %d' % (len(added) + sum(len(v) for v in why.values())))
	r('  added: %d' % len(added))
	for k, v in sorted(kinds.items()):
		r('    %-75s %d' % (k, v))
	for k, v in sorted(why.items()):
		r('  left out, %-66s %d' % (k, len(v)))
	r('Added, by profession:')
	for k in sorted(per_line):
		r('  %-16s %-20s %d' % (k[0], k[1], per_line[k]))
	r('Item names added: %d' % len(items_out))
	r('Notes: %d' % len(notes))
	R.extend('  ' + n for n in notes)
	r('')
	for k, v in sorted(why.items()):
		r('== left out, ' + k)
		for spell in v:
			rows = sla[spell]
			r('  %d %s (%s, yellow %d, gray %d)' % (spell, spell_name.get(spell) or '?', LINES[rows[0][0]], rows[0][1], rows[0][2]))
	r('== materials set right from the client (ours -> client)')
	for spell in sorted(mats_fix):
		r('  %d %s: %s -> %s' % (spell, spell_name.get(spell) or '?', own_mats[spell], mats_fix[spell]))
	r('== learn skill set to the recipe item\'s (ours -> client)')
	for spell in sorted(learn_fix):
		r('  %d %s: %d -> %d (item %d)' % (spell, spell_name.get(spell) or '?', recipes[spell][1], learn_fix[spell], own_teach[spell]))
	r('== cooldowns (seconds)')
	for spell in sorted(cds):
		r('  %d %s: %d' % (spell, spell_name.get(spell) or '?', cds[spell]))
	r('== added')
	for spell, (line, yellow, gray, s) in sorted(added.items(), key=lambda kv: (kv[1][0], kv[1][3].get('learnRank') or 0, kv[0])):
		r('  %d %s (%s, learned %d, yellow %d, gray %d, %s)' % (spell, spell_name[spell], LINES[line], s.get('learnRank') or 0, yellow, gray, s.get('source')))
	text = '\n'.join(R)
	rep = arg('--report')
	if rep:
		with open(rep, 'w', encoding='utf-8') as f:
			f.write(text + '\n')
	print('\n'.join(R[:R.index('')]))
	print('wrote', OUT, os.path.getsize(OUT), 'bytes')


if __name__ == '__main__':
	main()
