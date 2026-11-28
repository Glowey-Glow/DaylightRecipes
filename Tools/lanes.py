"""Builds GatherLanes.lua (in Glowey's Recipes itself, not in the GPL data addon) from two of
Professionally Lost's hand-written fact files, read as text and never run:

	python -I Tools/lanes.py ["<ProfessionallyLost folder>"]

    Data/Lanes.lua      where each faction quests at each level: { from level, to level, { uiMapID, ... } }
    Data/SiteZones.lua  gathering zones by skill band, per profession and faction:
                        { from skill, to skill, { uiMapID, ... } } (its own note: "after wow-professions.com's
                        Classic guides")

Those two files are Professionally Lost's own (by PinnoWasHere) and All Rights Reserved under its
LICENSE.txt: they are not part of its GPL-3.0 data. Glowey's Recipes uses their facts (zone ids,
level and skill bands, which faction) with its author's permission (the owner's note, 2026-11-27:
"totally cool" to integrate). So the file written here is not GPL: it goes into Recipes' own folder,
with a header naming the source and the permission, and never into DaylightRecipes_Data (whose
LICENSE.md is GPL-3.0-only). Only the numbers are taken: no code, comments or text of those files.
The zone names in this script's output comments are the game's English map names, for reading.

Run it again after a Professionally Lost update; never hand-edit GatherLanes.lua.
"""
import os
import re
import sys

sys.dont_write_bytecode = True

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ARGS = [a for a in sys.argv[1:] if not a.startswith('--')]
PL = ARGS[0] if ARGS else r'D:\World of Warcraft\_forever_\Interface\AddOns\ProfessionallyLost'
OUT = os.path.join(ROOT, 'GatherLanes.lua')

# The game's English map names, only for the comments of the file written (Recipes shows the
# client's own names, C_Map.GetMapInfo).
NAMES = {
	1411: 'Durotar', 1412: 'Mulgore', 1413: 'The Barrens', 1416: 'Alterac Mountains', 1417: 'Arathi Highlands',
	1418: 'Badlands', 1419: 'Blasted Lands', 1420: 'Tirisfal Glades', 1421: 'Silverpine Forest',
	1422: 'Western Plaguelands', 1423: 'Eastern Plaguelands', 1424: 'Hillsbrad Foothills', 1425: 'The Hinterlands',
	1426: 'Dun Morogh', 1427: 'Searing Gorge', 1428: 'Burning Steppes', 1429: 'Elwynn Forest', 1431: 'Duskwood',
	1432: 'Loch Modan', 1433: 'Redridge Mountains', 1434: 'Stranglethorn Vale', 1435: 'Swamp of Sorrows',
	1436: 'Westfall', 1437: 'Wetlands', 1438: 'Teldrassil', 1439: 'Darkshore', 1440: 'Ashenvale',
	1441: 'Thousand Needles', 1442: 'Stonetalon Mountains', 1443: 'Desolace', 1444: 'Feralas', 1445: 'Dustwallow Marsh',
	1446: 'Tanaris', 1447: 'Azshara', 1448: 'Felwood', 1449: "Un'Goro Crater", 1451: 'Silithus', 1452: 'Winterspring',
	2548: 'Riverglades',
}

TOKEN = re.compile(r'--[^\n]*|\[(\d+)\]\s*=|([A-Za-z_][A-Za-z_0-9]*)\s*=(?!=)|([A-Za-z_][A-Za-z_0-9]*)\s*\(|(-?\d+)|([A-Za-z_][A-Za-z_0-9]*)|([{}(),])')


def read(name):
	with open(os.path.join(PL, 'Data', name), encoding='utf-8') as fh:
		return fh.read()


class Parser:
	"""A Lua table literal reader: numbers, { ... } lists and keyed tables, names bound by
	`local A, B = 1, 2` (consts) or to a table built earlier (tables), and calls of `both(...)`,
	which SiteZones.lua's own note describes: each faction keeps its own home-zone bands first, then the
	shared ones."""

	def __init__(self, text, consts=None, tables=None):
		self.toks = []
		for m in TOKEN.finditer(text):
			if m.group(0).startswith('--'):
				continue
			if m.group(1):
				self.toks.append(('key', int(m.group(1))))
			elif m.group(2):
				self.toks.append(('key', m.group(2)))
			elif m.group(3):
				self.toks.append(('call', m.group(3)))
			elif m.group(4):
				self.toks.append(('num', int(m.group(4))))
			elif m.group(5):
				self.toks.append(('name', m.group(5)))
			else:
				self.toks.append(('p', m.group(6)))
		self.i = 0
		self.consts = consts or {}
		self.tables = tables or {}

	def peek(self):
		return self.toks[self.i] if self.i < len(self.toks) else (None, None)

	def take(self, want=None):
		tok = self.peek()
		if want and tok[1] != want:
			raise ValueError('expected %r, got %r' % (want, tok))
		self.i += 1
		return tok

	def value(self):
		kind, v = self.peek()
		if kind == 'num':
			self.take()
			return v
		if kind == 'name':
			self.take()
			if v in self.consts:
				return self.consts[v]
			if v in self.tables:
				return self.tables[v]
			raise ValueError('unknown name %s' % v)
		if kind == 'call':
			self.take()
			if v != 'both':
				raise ValueError('unknown call %s' % v)
			horde = self.value()
			self.take(',')
			alliance = self.value()
			self.take(',')
			shared = self.value()
			self.take(')')
			return {'Horde': list(horde) + list(shared), 'Alliance': list(alliance) + list(shared)}
		if v == '{':
			return self.table()
		raise ValueError('unexpected %r' % ((kind, v),))

	def table(self):
		self.take('{')
		items, keyed = [], {}
		while self.peek()[1] != '}':
			kind, v = self.peek()
			if kind == 'key':
				self.take()
				keyed[v] = self.value()
			else:
				items.append(self.value())
			if self.peek()[1] == ',':
				self.take()
		self.take('}')
		if keyed and items:
			raise ValueError('mixed table')
		return keyed if keyed else items


def after(text, marker):
	at = text.index(marker)
	return text[at + len(marker):]


def bands(rows, what):
	out = []
	for row in rows:
		lo, hi, zones = row
		if not (isinstance(lo, int) and isinstance(hi, int) and lo <= hi and zones and all(isinstance(z, int) for z in zones)):
			raise ValueError('a bad %s band: %r' % (what, row))
		out.append((lo, hi, list(zones)))
	return out


def lanes():
	text = read('Lanes.lua')
	p = Parser(after(text, 'CP.Lanes ='))
	t = p.value()
	return {side: bands(t[side], 'lane') for side in ('Alliance', 'Horde')}


def site_zones():
	text = read('SiteZones.lua')
	consts = {}
	for names, values in re.findall(r'^local\s+([A-Z_][A-Z_0-9, ]*?)\s*=\s*([\d, ]+)$', text, re.M):
		ns_, vs = [n.strip() for n in names.split(',')], [int(v) for v in values.split(',')]
		if len(ns_) != len(vs):
			raise ValueError('constants: %s' % names)
		consts.update(zip(ns_, vs))
	tables = {}
	for name in ('HERB', 'MINE'):
		m = re.search(r'^local\s+' + name + r'\s*=\s*', text, re.M)
		p = Parser(text[m.end():], consts, tables)
		tables[name] = p.value()
	p = Parser(after(text, 'CP.SiteZones ='), consts, tables)
	t = p.value()
	out = {}
	for line in (182, 186, 393):
		out[line] = {side: bands(t[line][side], 'skill') for side in ('Alliance', 'Horde')}
	return out


def lua_bands(rows, indent):
	out = []
	for lo, hi, zones in rows:
		names = ', '.join(NAMES.get(z, str(z)) for z in zones)
		out.append('%s{ %d, %d, { %s } },   -- %s' % (indent, lo, hi, ', '.join(str(z) for z in zones), names))
	return '\n'.join(out)


HEADER = '''-- GatherLanes.lua: written by Tools/lanes.py; do not edit by hand (run the script again).
--
-- Facts from Professionally Lost by PinnoWasHere: its Data/Lanes.lua (where each faction quests at
-- each level) and Data/SiteZones.lua (gathering zones by skill band, which it notes it made after
-- wow-professions.com's Classic gathering guides). Those files are Professionally Lost's own, All
-- Rights Reserved under its LICENSE.txt; their facts (zone ids, level and skill bands, faction) are
-- used here with its author's permission (2026-11-27: "totally cool" to integrate). This file is
-- not GPL and not part of Glowey's Recipes: Data: it is not covered by that folder's GPL-3.0, and it
-- holds only the numbers, no code or text of Professionally Lost's. Gathering.lua reads it.
--
--   ns.GatherLanes[side] = { { from level, to level, { uiMapID, ... } }, ... }
--   ns.GatherBands[skill line][side] = { { from skill, to skill, { uiMapID, ... } }, ... }
--   side: "A" Alliance, "H" Horde. Skill lines: 182 Herbalism, 186 Mining, 393 Skinning.
'''


def main():
	ln = lanes()
	sz = site_zones()
	parts = [HEADER, 'local _, ns = ...', 'if not ns.ok then return end', '', 'ns.GatherLanes = {']
	for side, key in (('Alliance', 'A'), ('Horde', 'H')):
		parts.append('\t%s = {' % key)
		parts.append(lua_bands(ln[side], '\t\t'))
		parts.append('\t},')
	parts.append('}')
	parts.append('')
	parts.append('ns.GatherBands = {')
	for line in (182, 186, 393):
		parts.append('\t[%d] = {' % line)
		for side, key in (('Alliance', 'A'), ('Horde', 'H')):
			parts.append('\t\t%s = {' % key)
			parts.append(lua_bands(sz[line][side], '\t\t\t'))
			parts.append('\t\t},')
		parts.append('\t},')
	parts.append('}')
	text = '\n'.join(parts) + '\n'
	with open(OUT, 'w', encoding='utf-8', newline='\n') as fh:
		fh.write(text)
	print('wrote %s: %d + %d lanes, %s bands' % (OUT, len(ln['Alliance']), len(ln['Horde']),
		', '.join('%d: %d/%d' % (k, len(v['Alliance']), len(v['Horde'])) for k, v in sz.items())))


if __name__ == '__main__':
	main()
