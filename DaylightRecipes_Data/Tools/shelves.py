"""Builds Data/Shelves.lua: how Glowey's Recipes groups a profession's recipes in its list, from the
game client's own tables (no third-party data in the output; the recipe set it looks at is this
folder's Data/Recipes.lua and Data/Client.lua, read as text).

  ns.ShelfOrder   category -> TradeSkillCategory.OrderIndex (the game's uiOrder), every category a
                  Forever recipe sits in: the list's order when the client gives none at run time
  ns.ShelfCats    category -> "a:<armor subclass>:<slot>" (an armor leaf, in its armor type's group,
                  named by its slot) or "w" (a weapon leaf, in the Weapons group). Only in a
                  profession with 2 or more such leaves (armor: spanning 2 or more slots)
  ns.ShelfSpellCats  recipe spell -> its game category, where the recipe table's row says otherwise
                  (Data/Client.lua's rows have 0): for lists of recipes the game isn't asked about
                  (an alt's recipes)
  ns.ShelfSpells  recipe spell -> the category it is listed under instead of its own (a number), or
                  "d:<category>:<kind>" (a leaf of its own under that category, now a group:
                  First Aid's curatives by what they cure)

How (all from the client, build given by --db2):
  * a recipe's category: SkillLineAbility.TradeSkillCategoryID (first row of its spell)
  * a category's kind: its dominant output, (Item.ClassID, SubclassID, InventoryType) shared by at
    least 80% of its Forever recipes (robes count as chest, main/off hand one-handers as one-hand)
  * a recipe whose output isn't its category's dominant one moves to the one category of the same
    profession whose dominant output it is (none or two: it stays)
  * food: each item's Well Fed stat, walked item -> ItemXItemEffect -> ItemEffect.SpellID ->
    SpellEffect (following EffectTriggerSpell): aura 29 with MiscValue 0-4 (Strength, Agility,
    Stamina, Intellect, Spirit), aura 13 (spell damage), aura 99 (attack power). A category's stat is
    the one at least 80% of its recipes give; a recipe in a category with no stat moves to the one
    category whose stat it gives
  * curatives: a category whose items' use spells cure 2 or more kinds (SpellEffect.Effect 38
    Dispel with MiscValue 4 poison / 3 disease, Effect 108 DispelMechanic with MiscValue 15 bleed),
    every recipe in it curing one, is split by kind

Run from the DaylightRecipes_Data folder:

	python -I Tools/shelves.py --db2 <client CSV folder> [--report FILE] [--fixture FILE]

--fixture writes Glowey's Recipes' test fixture (../Tools/tests/shelves_fixture.lua): every recipe's
skill line and game category, as GetRecipeInfo().categoryID gives them in game.
"""
import collections
import csv
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, 'Data', 'Shelves.lua')

DOMINANT = 0.8
ARMOR_SUBS = {'1', '2', '3', '4'}           # Cloth, Leather, Mail, Plate (ItemSubClass of class 4)
SLOTS = {'1', '3', '5', '9', '10', '6', '7', '8'}  # Head Shoulder Chest Wrist Hands Waist Legs Feet
INV_SAME = {'20': '5', '21': '13', '22': '13'}     # robe -> chest; main/off hand -> one-hand
STATS = {'0': 'str', '1': 'agi', '2': 'sta', '3': 'int', '4': 'spi'}
CURES = {('38', '4'): 'poison', ('38', '3'): 'disease', ('108', '15'): 'bleed'}
# The recipe table rows (ForeverRecipes' format, data README): [spell]={skill,{..},{..},{item,..}|false,..
ROW = re.compile(r'^\[(\d+)\]=\{(\d+),\{[^}]*\},\{[^}]*\},(\{(\d+),[^}]*\}|false),')
LAST = re.compile(r',(-?\d+)\},?\s*$')     # the row's last field: its category


def arg(argv, name):
	if name in argv:
		i = argv.index(name)
		if i + 1 < len(argv):
			return argv[i + 1]
	return None


def table(folder, name):
	csv.field_size_limit(10 ** 9)
	with open(os.path.join(folder, name.lower() + '.csv'), encoding='utf-8') as f:
		return list(csv.DictReader(f))


def recipes():
	"""spell -> (skill line, output item or None, the row's category): Data/Recipes.lua's ns.Recipes,
	then Data/Client.lua's (a row of ForeverRecipes' wins, as Client.lua merges them)."""
	out = {}
	for fn, start in (('Recipes.lua', 'ns.Recipes ='), ('Client.lua', 'ns.ClientRecipes =')):
		on = False
		with open(os.path.join(ROOT, 'Data', fn), encoding='utf-8') as f:
			for line in f:
				if line.startswith(start):
					on = True
					continue
				if on and line.startswith('}'):
					on = False
				if on:
					m = ROW.match(line)
					if m and m.group(1) not in out:
						last = LAST.search(line)
						out[m.group(1)] = (m.group(2), m.group(4), last.group(1) if last else '0')
	return out


def build(db2):
	rec = recipes()
	cat_of = {}
	for r in table(db2, 'SkillLineAbility'):
		cat_of.setdefault(r['Spell'], r['TradeSkillCategoryID'])
	cats = {r['ID']: r for r in table(db2, 'TradeSkillCategory')}
	items = {r['ID']: r for r in table(db2, 'Item')}
	names = {r['ID']: r['Display_lang'] for r in table(db2, 'ItemSparse')}
	effect_spell = {r['ID']: r['SpellID'] for r in table(db2, 'ItemEffect')}
	item_spells = collections.defaultdict(list)
	for r in table(db2, 'ItemXItemEffect'):
		sp = effect_spell.get(r['ItemEffectID'])
		if sp:
			item_spells[r['ItemID']].append(sp)
	effects = collections.defaultdict(list)
	for r in table(db2, 'SpellEffect'):
		effects[r['SpellID']].append(r)

	def kind(item):
		i = items.get(item or '')
		if not i or i['ClassID'] not in ('2', '4'):
			return None
		inv = INV_SAME.get(i['InventoryType'], i['InventoryType'])
		return (i['ClassID'], i['SubclassID'], inv)

	def walk(spell, seen):
		if not spell or spell == '0' or spell in seen or len(seen) > 6:
			return
		seen.add(spell)
		for e in effects.get(spell, []):
			yield e
			yield from walk(e['EffectTriggerSpell'], seen)

	def stat(item):
		got = set()
		for sp in item_spells.get(item or '', []):
			for e in walk(sp, set()):
				a = e['EffectAura']
				if a == '29' and e['EffectMiscValue[0]'] in STATS:
					got.add(STATS[e['EffectMiscValue[0]']])
				elif a == '13':
					got.add('spelldmg')
				elif a == '99':
					got.add('ap')
		return '+'.join(sorted(got)) if got else None

	def cure(item):
		got = set()
		for sp in item_spells.get(item or '', []):
			for e in walk(sp, set()):
				k = CURES.get((e['Effect'], e['EffectMiscValue[0]']))
				if k:
					got.add(k)
		return got.pop() if len(got) == 1 else None

	members = collections.defaultdict(list)       # (skill, category) -> [(spell, item)]
	for spell, (skill, item, _) in rec.items():
		members[(skill, cat_of.get(spell, '0'))].append((spell, item))

	def dominant(fn):
		dom = {}
		for key, rows in members.items():
			c = collections.Counter(fn(item) for _, item in rows)
			top, n = c.most_common(1)[0]
			if top and n / len(rows) >= DOMINANT:
				dom[key] = top
		return dom

	report = []
	spells = {}
	# Output kind: re-files.
	dom = dominant(kind)
	home = collections.defaultdict(list)
	for (skill, c), k in dom.items():
		home[(skill, k)].append(c)
	for (skill, c), rows in members.items():
		if (skill, c) not in dom:
			continue
		for spell, item in rows:
			k = kind(item)
			if k and k != dom[(skill, c)]:
				to = home.get((skill, k), [])
				if len(to) == 1:
					spells[spell] = to[0]
					report.append('move %s %s: %s -> %s' % (spell, names.get(item or '', '?'), cats[c]['Name_lang'], cats[to[0]]['Name_lang']))
				else:
					report.append('stay %s %s in %s (%d homes)' % (spell, names.get(item or '', '?'), cats[c]['Name_lang'], len(to)))
	# Food: Well Fed stat re-files (only out of a category with no stat of its own).
	sdom = dominant(stat)
	shome = collections.defaultdict(list)
	for (skill, c), s in sdom.items():
		shome[(skill, s)].append(c)
	for (skill, c), rows in members.items():
		if (skill, c) in sdom:
			continue
		for spell, item in rows:
			s = stat(item)
			to = shome.get((skill, s), []) if s else []
			if len(to) == 1 and spell not in spells:
				spells[spell] = to[0]
				report.append('stat %s %s: %s -> %s (%s)' % (spell, names.get(item or '', '?'), cats.get(c, {}).get('Name_lang', c), cats[to[0]]['Name_lang'], s))
	# Curatives split by what they cure.
	for (skill, c), rows in members.items():
		kinds = [cure(item) for _, item in rows]
		if None in kinds or len(set(kinds)) < 2:
			continue
		for (spell, item), k in zip(rows, kinds):
			spells[spell] = 'd:%s:%s' % (c, k)
			report.append('cure %s %s: %s -> %s' % (spell, names.get(item or '', '?'), cats[c]['Name_lang'], k))
	# Groups: armor leaves (2+ leaves, 2+ slots) and weapon leaves (2+), per profession.
	shelf_cats = {}
	by_skill = collections.defaultdict(list)
	for (skill, c), k in dom.items():
		by_skill[skill].append((c, k))
	for skill, lst in sorted(by_skill.items(), key=lambda x: int(x[0])):
		armor = [(c, k) for c, k in lst if k[0] == '4' and k[1] in ARMOR_SUBS and k[2] in SLOTS]
		if len(armor) >= 2 and len({k[2] for _, k in armor}) >= 2:
			for c, k in armor:
				shelf_cats[c] = 'a:%s:%s' % (k[1], k[2])
		weapons = [c for c, k in lst if k[0] == '2']
		if len(weapons) >= 2:
			for c in weapons:
				shelf_cats[c] = 'w'
	order = {}
	for (_, c) in members:
		if c in cats:
			order[c] = int(cats[c]['OrderIndex'])
	fixture = {s: (skill, cat_of.get(s, '0')) for s, (skill, _, _) in rec.items()}
	spell_cats = {s: cat_of[s] for s, (_, _, c) in rec.items() if s in cat_of and cat_of[s] != c and cat_of[s] != '0'}
	return order, shelf_cats, spells, report, fixture, spell_cats


def lua_value(v):
	return str(v) if isinstance(v, int) or (isinstance(v, str) and v.isdigit()) else '"%s"' % v


def main(argv):
	db2 = arg(argv, '--db2')
	if not db2:
		print(__doc__)
		return 2
	order, shelf_cats, spells, report, fixture, spell_cats = build(db2)
	build_name = os.path.basename(os.path.dirname(os.path.normpath(db2)))
	lines = [
		'-- Generated by Tools/shelves.py; do not edit.',
		'-- How Glowey\'s Recipes groups a profession\'s recipes, from the game client\'s own tables (build %s):' % build_name,
		'-- TradeSkillCategory, SkillLineAbility, Item, ItemXItemEffect, ItemEffect, SpellEffect. The format: the script\'s header.',
		'-- Game data and assets retain their respective rights.',
		'local _, ns = ...',
		'',
		'ns.ShelfOrder = {',
	]
	for c in sorted(order, key=int):
		lines.append('[%s]=%d,' % (c, order[c]))
	lines += ['}', '', 'ns.ShelfCats = {']
	for c in sorted(shelf_cats, key=int):
		lines.append('[%s]=%s,' % (c, lua_value(shelf_cats[c])))
	lines += ['}', '', 'ns.ShelfSpellCats = {']
	for s in sorted(spell_cats, key=int):
		lines.append('[%s]=%s,' % (s, spell_cats[s]))
	lines += ['}', '', 'ns.ShelfSpells = {']
	for s in sorted(spells, key=int):
		lines.append('[%s]=%s,' % (s, lua_value(spells[s])))
	lines += ['}', '']
	with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
		f.write('\n'.join(lines))
	fx = arg(argv, '--fixture')
	if fx:
		with open(fx, 'w', encoding='utf-8', newline='\n') as f:
			f.write('-- Generated by DaylightRecipes_Data/Tools/shelves.py --fixture (build %s); do not edit.\n' % build_name)
			f.write('-- Every recipe of the data: spell -> { skill line, game category (SkillLineAbility) }.\n')
			f.write('return {\n')
			for sp in sorted(fixture, key=int):
				f.write('[%s]={%s,%s},\n' % (sp, fixture[sp][0], fixture[sp][1]))
			f.write('}\n')
	rep = arg(argv, '--report')
	text = '\n'.join(report) + '\n'
	if rep:
		with open(rep, 'w', encoding='utf-8') as f:
			f.write(text)
	print('wrote %s: %d categories, %d grouped, %d recipes moved' % (OUT, len(order), len(shelf_cats), len(spells)))
	return 0


if __name__ == '__main__':
	sys.exit(main(sys.argv[1:]))
