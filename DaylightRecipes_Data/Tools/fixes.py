"""Builds Data/Fixes.lua: learn skills and trainer fees put right for WoW Forever.

ForeverRecipes' trainer rows (ns.Trainers in Data/Sources.lua, and ns.ClientTrainers merged into it
by Data/Client.lua) are { npc, copper, skill }. For some recipes their skill is Classic Era's (Forever
lowered whole tiers) and their fee a reputation-discounted price someone paid (an Honored 0.9 x the
full price). This script writes an overlay that sets them at load, without touching the files
ForeverRecipes ships:

  ns.TrainerFixes   recipe -> { learn skill or false, fee in copper or false }, set at every trainer
                    of the recipe; applied as Data/Fixes.lua loads (after Data/Client.lua), then removed.

Every value is a fact one of these sources states, or follows from the stated rule:
  "warcraftdb"            forever.warcraftdb.com's "Trained by" tab: the trainer's required skill (the
                          same at every trainer it lists), and its highest price for the recipe (it
                          records what its collector paid, discounts in; a discount only lowers a
                          price, so the highest is the full price). Where every price it has is a
                          trainer's Honored one (exactly 0.9 x the full price, the owner's verdict
                          for 11 Leatherworking rows): that / 0.9. Where only Una and Hahrana
                          Ironhide list it (11 more), their price, which may be an Honored one
                          too: in-game check pending.
  "wow-professions guide" a step of wow-professions.com's Forever leveling guide that crafts the
                          recipe from skill N: it is learnable at N or lower.
  "pattern -25"           Blacksmithing recipes neither site lists, of the tier where every covered
                          row (warcraftdb and the guides) is 25 below ours: ours - 25. Checked against
                          every guide step that covers one.
  "split -25: the lower"  recipes the evidence has no row for, whose trainers disagree by exactly 25
                          (some at N, others at N + 25: the tier Forever lowered by 25, left raised at
                          some trainers): N at every trainer. warcraftdb shows one value at every
                          trainer for each split it covers, and for the 25 split (Bronze Warhammer) it
                          is the lower; checked in game by the owner on 2026-12-02 (Therum Deepforge,
                          Stormwind, listed at 105 for Runed Copper Breastplate, teaches it at 86).
                          Splits of other sizes are left alone: there the evidence points both ways
                          (Copper Chain Pants and Linen Belt are the higher value everywhere).
Nothing comes from another addon's data. The evidence files (the owner's research, 2026-11-28):
  warcraftdb-evidence.csv   per disputed recipe: our learn skill and fees, warcraftdb's (wcdb_*), and
                            the verdict between ours and the other value.
  wowprof-evidence.csv      per recipe a guide covers: the skill it is crafted from (learn_at_most).
Only the columns named above are read (never pl_*).

Left alone (each waits for an in-game check, design/in-game-check.md): the Forever dyes and Bronze
Warhammer's skill (ours is right), learn skills neither site has outside Blacksmithing, fees neither
site has, and the fees both sources give at what looks like an Honored price.

Run from the DaylightRecipes_Data folder:

	python -I Tools/fixes.py <folder with the evidence CSVs> [--report FILE]
"""
import csv, os, re, sys, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'Data', 'Fixes.lua')

# Blacksmithing tier the rule covers: the evidence's pattern column for it.
PATTERN = 'PL lower by 25'
PATTERN_STEP = 25
# A per-trainer split of exactly this size: the lower value, at every trainer ("split -25: the lower").
SPLIT_STEP = 25
# Recipes whose only fact is a guide step's skill (no site lists them, no rule covers them): set to
# that skill, the highest it can be learned at. Mithril Plate Pants: crafted from 195; ours, 205, is
# ruled out, and its exact skill (185 or 195) waits for the trainer's "Requires" line. A skill
# known not to be too low is what Where.Required wants: it never names a recipe as learnable
# before it is.
GUIDE_CAP = {9931}
# Una (Thunder Bluff) and Hahrana Ironhide (Feralas): trainers whose warcraftdb price is the Honored
# one in most rows.
UNA_HAHRANA = {3007, 11098}


def trainers():
	"""Our trainer rows, as the game reads them: Sources.lua's, then Client.lua's for recipes it lacks."""
	out = {}
	for name, table in (('Sources.lua', 'Trainers'), ('Client.lua', 'ClientTrainers')):
		text = open(os.path.join(ROOT, 'Data', name), encoding='utf-8').read()
		i = text.index('ns.%s = {' % table)
		body = text[i:text.index('\n}', i)]
		for m in re.finditer(r'^\[(\d+)\]=\{(.*)\},?$', body, re.M):
			sid = int(m.group(1))
			if sid not in out:
				out[sid] = [tuple(map(int, t)) for t in re.findall(r'\{(\d+),(\d+),(\d+)\}', m.group(2))]
	return out


def num(s):
	s = (s or '').strip()
	if not re.fullmatch(r'\d+', s):
		raise ValueError('not one number: %r' % s)
	return int(s)


def build(folder):
	ours = trainers()
	guide = {}
	for r in csv.DictReader(open(os.path.join(folder, 'wowprof-evidence.csv'), encoding='utf-8')):
		if r['learn_at_most'].strip():
			guide[int(r['spell'])] = num(r['learn_at_most'])
	fixes, notes, counts = {}, {}, collections.Counter()
	for r in csv.DictReader(open(os.path.join(folder, 'warcraftdb-evidence.csv'), encoding='utf-8')):
		sid = int(r['spell'])
		rows = ours.get(sid)
		if not rows:
			raise SystemExit('%s (%d): no trainer rows of ours' % (r['name'], sid))
		skills = sorted({s for _, _, s in rows})
		fees = sorted({c for _, c, _ in rows})
		learn = fee = None
		lnote = fnote = None
		verdict = r['learn_verdict']
		if r['learn_disputed'] == '1' and verdict in ('PL', 'ours'):
			# warcraftdb's skill, the same at every trainer it lists ("ours": it is one of our values,
			# but not at every trainer of ours: Bronze Warhammer).
			v = num(r['wcdb_req'])
			if skills != [v]:
				learn, lnote = v, 'learn warcraftdb'
				counts['learn: warcraftdb'] += 1
		elif r['learn_disputed'] == '1' and verdict == 'no wcdb data' and r['prof'] == 'Blacksmithing':
			if r['learn_pattern'] == PATTERN:
				if len(skills) != 1:
					raise SystemExit('%s: our skill differs between trainers (%s), no one value to lower' % (r['name'], skills))
				learn, lnote = skills[0] - PATTERN_STEP, 'learn pattern -25'
				counts['learn: pattern -25'] += 1
			elif sid in GUIDE_CAP:
				learn, lnote = guide[sid], 'learn wow-professions guide (crafted from %d)' % guide[sid]
				counts['learn: wow-professions guide'] += 1
		if learn is not None:
			# (No value above what a guide step crafts the recipe from.)
			if sid in guide and learn > guide[sid]:
				raise SystemExit('%s: %d is past the guide step at %d' % (r['name'], learn, guide[sid]))
			if learn > max(skills):
				raise SystemExit('%s: %d is above every trainer of ours (%s)' % (r['name'], learn, skills))
		if r['fee_disputed'] == '1' and r['fee_verdict'].startswith('PL'):
			v = num(r['wcdb_max'])
			seen = {int(n) for n, _ in (p.split(':') for p in r['wcdb_cost_by_npc'].split())}
			if r['fee_verdict'] == 'PL (wcdb=0.9x)':
				# Every price warcraftdb has is a trainer's Honored one (0.9 x the full price; Una and
				# Hahrana Ironhide show it in most rows): the full price is that / 0.9.
				if (v * 10) % 9:
					raise SystemExit('%s: %d is no 0.9 x a whole price' % (r['name'], v))
				v, fnote, kind = v * 10 // 9, 'fee warcraftdb Honored price / 0.9', 'fee: warcraftdb / 0.9'
			elif seen <= UNA_HAHRANA:
				# Only Una and Hahrana Ironhide list it: their price, though it may be an Honored one too.
				fnote, kind = 'fee warcraftdb (Una/Hahrana only: may be Honored)', 'fee: warcraftdb, Una/Hahrana only'
			else:
				fnote, kind = 'fee warcraftdb (full price)', 'fee: warcraftdb'
				if 'ours = 0.9' in r['fee_verdict']:
					kind = 'fee: warcraftdb (ours was 0.9x)'
			if len(fees) != 1:
				raise SystemExit('%s: our fee differs between trainers (%s)' % (r['name'], fees))
			if fees != [v]:
				fee = v
				counts[kind] += 1
		if learn is not None or fee is not None:
			fixes[sid] = (learn, fee)
			notes[sid] = '%s: %s' % (r['name'], '; '.join(n for n in (lnote, fnote) if n))
	# Recipes the evidence has no row for, whose trainers disagree by exactly 25: the lower.
	covered = {int(r['spell']) for r in csv.DictReader(open(os.path.join(folder, 'warcraftdb-evidence.csv'), encoding='utf-8'))}
	for sid, rows in sorted(ours.items()):
		if sid in covered or sid in fixes:
			continue
		skills = sorted({s for _, _, s in rows})
		if len(skills) == 2 and skills[1] - skills[0] == SPLIT_STEP:
			learn = skills[0]
			if sid in guide and learn > guide[sid]:
				raise SystemExit('spell %d: %d is past the guide step at %d' % (sid, learn, guide[sid]))
			fixes[sid] = (learn, None)
			notes[sid] = 'spell %d: learn split -25, the lower (%d / %d)' % (sid, skills[0], skills[1])
			counts['learn: split -25, the lower'] += 1
	return fixes, notes, counts, ours


def lua(v):
	return 'false' if v is None else str(v)


def write(fixes, notes, ours):
	out = [
		'-- Generated by Tools/fixes.py; do not edit.',
		'-- Learn skills and trainer fees put right for WoW Forever, over ForeverRecipes\' trainer rows',
		'-- (Data/Sources.lua) and Data/Client.lua\'s. Facts from forever.warcraftdb.com ("warcraftdb": its',
		'-- trainers\' required skill, and its highest price, the full one, before reputation discounts)',
		'-- and wow-professions.com\'s Forever leveling guides ("wow-professions guide"); "pattern -25":',
		'-- Blacksmithing recipes neither site lists, of the tier where every one they cover is 25 below',
		'-- ForeverRecipes\' skill; "split -25, the lower": recipes whose trainers disagree by exactly 25,',
		'-- set to the lower at every trainer (warcraftdb\'s value for the one it covers; checked in game).',
		'-- Fees are full prices: what a trainer asks at Neutral.',
		'local _, ns = ...',
		'',
		'-- Recipe -> { learn skill or false, fee in copper or false }: set at every trainer of the recipe.',
		'ns.TrainerFixes = {',
	]
	for sid in sorted(fixes):
		learn, fee = fixes[sid]
		out.append('[%d]={%s,%s}, -- %s' % (sid, lua(learn), lua(fee), notes[sid]))
	out += [
		'}',
		'',
		'-- Into the trainer rows, as the data loads (after Data/Client.lua has merged its own in).',
		'if type(ns.Trainers) == "table" then',
		'\tfor spell, fix in pairs(ns.TrainerFixes) do',
		'\t\tlocal list = ns.Trainers[spell]',
		'\t\tif type(list) == "table" then',
		'\t\t\tfor _, rec in ipairs(list) do',
		'\t\t\t\tif type(rec) == "table" then',
		'\t\t\t\t\tif fix[1] then rec[3] = fix[1] end',
		'\t\t\t\t\tif fix[2] then rec[2] = fix[2] end',
		'\t\t\t\tend',
		'\t\t\tend',
		'\t\tend',
		'\tend',
		'end',
		'ns.TrainerFixes = nil',
		'',
	]
	with open(OUT, 'w', encoding='utf-8', newline='\n') as fh:
		fh.write('\n'.join(out))


def main(argv):
	if not argv or argv[0].startswith('-'):
		raise SystemExit(__doc__)
	report = None
	if '--report' in argv:
		i = argv.index('--report')
		report = argv[i + 1]
		del argv[i:i + 2]
	fixes, notes, counts, ours = build(argv[0])
	write(fixes, notes, ours)
	lines = ['%d recipes fixed (%s)' % (len(fixes), os.path.relpath(OUT, ROOT))]
	lines += ['  %-36s %d' % (k, v) for k, v in sorted(counts.items())]
	if report:
		with open(report, 'w', encoding='utf-8') as fh:
			fh.write('\n'.join(lines) + '\n')
			for sid in sorted(fixes):
				learn, fee = fixes[sid]
				was = ours[sid]
				fh.write('%d\t%s\tlearn %s -> %s\tfee %s -> %s\n' % (sid, notes[sid],
					'/'.join(map(str, sorted({s for _, _, s in was}))), lua(learn),
					'/'.join(map(str, sorted({c for _, c, _ in was}))), lua(fee)))
	print('\n'.join(lines))


if __name__ == '__main__':
	main(sys.argv[1:])
