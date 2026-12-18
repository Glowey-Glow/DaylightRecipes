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
  "Wowhead"               the "Requires" line of the recipe's Wowhead Forever page, read by the owner.
                          (wow-professions.com's Forever guides only check: a recipe crafted from
                          skill N is learnable at N or lower.)
  "pattern -25"           Blacksmithing recipes neither site lists, of the tier where every covered
                          row (warcraftdb and the guides) is 25 below ours: ours - 25. Checked against
                          every guide step that covers one.
  "split -25: the lower"  recipes the evidence has no row for, whose trainers disagree by exactly 25
                          (some at N, others at N + 25: the tier Forever lowered by 25, left raised at
                          some trainers): N at every trainer. warcraftdb shows one value at every
                          trainer for each split it covers, and for the 25 split (Bronze Warhammer) it
                          is the lower; checked in game by the owner on 2026-12-02 (Therum Deepforge,
                          Stormwind, listed at 105 for Rough Bronze Leggings, teaches it at 86).
                          Splits of other sizes are left alone: there the evidence points both ways
                          (Copper Chain Pants and Linen Belt are the higher value everywhere).
  "foreverdb"             recipes warcraftdb has no trainer for, whose fee ForeverDB.net saw at a
                          Forever trainer (its addon data's Recipes.lua: recipeInfo tc, with tf=1),
                          where Professionally Lost's fee (the evidence's pl_fee) is the same number:
                          two sources that agree. Ours was the Honored price (0.9 x) for 16 of them.
                          (Pinno, Professionally Lost's author, gave permission to use its data,
                          2026-12-04; its value is only read as the second source, never alone.)
  LEARN_SEEN              a recipe's learn skill the game's own
                          record backs: a character's SavedVariables know it below ours, and
                          ForeverDB.net's spell page (orange at, from the Forever client) agrees.
The evidence files (the owner's research, 2026-11-28; the 2026-12-08 facts check):
  warcraftdb-evidence.csv   per disputed recipe: our learn skill and fees, warcraftdb's (wcdb_*), and
                            the verdict between ours and the other value.
  wowprof-evidence.csv      per recipe a guide covers: the skill it is crafted from (learn_at_most).
  <ForeverDB addon>/Recipes.lua  ForeverDB.net's addon data (GPL-3.0, with its section 7(b) credit:
                            Data/Fixes.lua carries it).
Only the columns named above are read (pl_fee only to agree with ForeverDB's).

Left alone (each waits for an in-game check, design/in-game-check.md): the Forever dyes and Bronze
Warhammer's skill (ours is right), learn skills neither site has outside Blacksmithing, fees neither
site has, and the fees both sources give at what looks like an Honored price.

Run from the DaylightRecipes_Data folder:

	python -I Tools/fixes.py <folder with the evidence CSVs> --foreverdb <ForeverDB addon folder> [--report FILE]

(The ForeverDB addon: https://foreverdb.net/downloads/addon-manifest.json; its Recipes.lua is read as
text, never run.)
"""
import csv, os, re, sys, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'Data', 'Fixes.lua')

# Blacksmithing tier the rule covers: the evidence's pattern column for it.
PATTERN = 'PL lower by 25'
PATTERN_STEP = 25
# A per-trainer split of exactly this size: the lower value, at every trainer ("split -25: the lower").
SPLIT_STEP = 25
# Recipes no site we can read lists and no rule covers: the "Requires" line of the recipe's Wowhead
# Forever page, read by the owner. Mithril Plate Pants: 185, fee 50s (wow-professions crafts it from 195).
WOWHEAD = {9931: 185}
# Una (Thunder Bluff) and Hahrana Ironhide (Feralas): trainers whose warcraftdb price is the Honored
# one in most rows.
UNA_HAHRANA = {3007, 11098}
# Learn skills the game's own record, or every other source, backs (recipe -> (skill, why)). Set at
# every trainer; orange follows the trainers (write()).
# A full trainer fee is a round price: a multiple of this many copper.
ROUND = 50
# NPCs ForeverRecipes lists as trainers that teach nothing (npc -> why): their rows are taken out.
TRAINER_DROP = {
	11557: 'Meilosh (Timbermaw Hold, Felwood): a reputation vendor, not a trainer. ForeverDB.net npc/11557: '
		'vendor and quest giver, teaches nothing; Polestar Codex: a vendor, no profession it trains; the '
		'game client (ItemSparse) asks Timbermaw Hold standing for the patterns he sells',
}
LEARN_SEEN = {
	7428: (1, 'Enchant Bracer - Minor Deflect: learned with the profession (SkillLineAbility AcquireMethod 1)'),
	12052: (200, 'Shadoweave Pants: Requires Tailoring (200) on its Wowhead Forever page (the owner, 2026-12-11)'),
	12055: (200, 'Shadoweave Robe: Requires Tailoring (200) on its Wowhead Forever page (the owner, 2026-12-11)'),
	12071: (200, 'Shadoweave Gloves: Requires Tailoring (200) on its Wowhead Forever page (the owner, 2026-12-11)'),
	12076: (200, 'Shadoweave Shoulders: Requires Tailoring (200) on its Wowhead Forever page (the owner, 2026-12-11)'),
	10621: (200, 'Wolfshead Helm: Requires Leatherworking (200), Training cost 1g on its Wowhead Forever page (the owner, 2026-12-11)', 10000),
	10647: (225, 'Feathered Breastplate: Requires Leatherworking (225), Training cost 1g on its Wowhead Forever page (the owner, 2026-12-11)', 10000),
}
# Calculated, not read anywhere: Classic's trainer skill + how far Forever moved the recipe's yellow
# (SkillLineAbility of both games). Right for 129 of the 134 proven non-specialist recipes, and for
# Wolfshead Helm, a specialist's; E:/daylight/skillups-2026-12-11/model/FINDINGS.md. Shadoweave Boots:
# the same 200 its trainers ask for the other four.
# Re-checked 2026-12-17 (CurseForge audit FACT-A-1): Cured Thick Hide and Rugged Leather are now read from
# trainer windows (eglink-trainers.csv, build 71139: 175 and 225, as calculated; the EG Link rows go over
# these). The other six, and the two "pattern -25" rows (Truesilver Gauntlets 9954, Truesilver Breastplate
# 9974), are in no trainer window of EG Link's 25 Forever builds (70205-71427) nor in the client (trainer
# skills are server-side): their notes in Data/Fixes.lua say "unconfirmed". Whether they ship is the
# owner's decision (fact-check skill, 3b).
CALCULATED = {
	10482: (175, 'Cured Thick Hide'), 22331: (225, 'Rugged Leather'),
	10619: (200, 'Dragonscale Gauntlets'), 10630: (205, 'Gauntlets of the Sea'), 10632: (225, 'Helm of Fire'),
	10650: (230, 'Dragonscale Breastplate'), 24655: (255, 'Green Dragonscale Gauntlets'),
	12082: (200, 'Shadoweave Boots'),
}
# eglink-trainers.csv in the learn-levels folder: the skill and full fee (Neutral / Friendly; an Honored
# price / 0.9) in trainer windows players opened on Forever, from EG Link's open data (Efficient Games, CC BY
# 4.0; made by skillups-2026-12-11/model/egtrainers.py). It has 143 of the 143 proven skills it covers right
# and one value per recipe over 19 builds, so it goes over every other source here.
# (Until 2026-12-17 Basic Campfire was skipped here and set to 1 at its trainers, which left the trainers
# EG Link's own rows add (Data/EGLink.lua, loaded later) at 20: 9 rows at 1, 9 at 20 (CurseForge audit
# FACT-A-2). Every trainer window on record asks 20 (EG Link: 49 windows, 17 trainers, through build
# 71427), so its trainers now say 20, and WITH_PROFESSION has its learn skill.)
EGLINK_SKIP = set()
# Recipes the game teaches with the profession (the client's SkillLineAbility AcquireMethod 1) that
# trainers list as well, at a higher skill: orange starts at this skill, the trainers keep theirs.
WITH_PROFESSION = {
	1229737: (1, 'Basic Campfire: learned with Cooking (SkillLineAbility 52640, AcquireMethod 1, yellow 1, gray 5, '
		'client 1.60.1.71542); SavedVariables know it at Cooking 4 and 16. Its trainers ask 20 (EG Link)'),
}


def foreverdb_fees(folder):
	"""ForeverDB.net's recipeInfo: spell -> trainer cost (copper), only those seen at a Forever trainer (tf=1)."""
	text = open(os.path.join(folder, 'Recipes.lua'), encoding='utf-8').read()
	if 'Data: ForeverDB.net' not in text.split('\n', 1)[0]:
		raise SystemExit('%s: no ForeverDB.net credit line: not its addon data' % folder)
	i = text.index('ns.recipeInfo')
	out = {}
	for m in re.finditer(r'\[(\d+)\]=\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}', text[i:]):
		body = m.group(2)
		tc = re.search(r'\btc=(\d+)', body)
		if tc and re.search(r'\btf=1\b', body):
			out[int(m.group(1))] = int(tc.group(1))
	return out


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


def build(folder, fdb_folder):
	ours = trainers()
	fdb = foreverdb_fees(fdb_folder)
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
				learn, lnote = skills[0] - PATTERN_STEP, 'learn pattern -25, unconfirmed'
				counts['learn: pattern -25'] += 1
			elif sid in WOWHEAD:
				learn, lnote = WOWHEAD[sid], 'learn Wowhead Forever page (the owner, 2026-12-11)'
				counts['learn: Wowhead'] += 1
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
			elif seen <= UNA_HAHRANA and fdb.get(sid) == v * 10 // 9 and (v * 10) % 9 == 0:
				# Only Una and Hahrana Ironhide list it, and ForeverDB.net saw the fee at a Forever
				# trainer at exactly that / 0.9: warcraftdb's is their Honored price (the game takes 10%
				# off at Honored), ForeverDB.net's the full one.
				v, fnote, kind = fdb[sid], 'fee warcraftdb Una/Hahrana Honored price / 0.9 = ForeverDB.net', 'fee: Una/Hahrana / 0.9 = foreverdb'
			elif seen <= UNA_HAHRANA and fdb.get(sid) == v:
				# Only Una and Hahrana Ironhide list it, and ForeverDB.net saw the same fee: the full price.
				fnote, kind = 'fee warcraftdb (Una/Hahrana) = ForeverDB.net', 'fee: Una/Hahrana = foreverdb'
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
		elif r['fee_disputed'] == '1' and r['fee_verdict'] == 'no wcdb trainers' and sid in fdb:
			# warcraftdb has no trainer for it: ForeverDB.net's fee, seen at a Forever trainer, where
			# Professionally Lost's is the same number.
			v = fdb[sid]
			pl = (r['pl_fee'] or '').strip()
			if len(fees) == 1 and pl and num(pl) == v and fees != [v]:
				fee, fnote = v, 'fee ForeverDB.net (seen at a Forever trainer) = Professionally Lost'
				counts['fee: foreverdb = PL'] += 1
		if learn is not None or fee is not None:
			fixes[sid] = (learn, fee)
			notes[sid] = '%s: %s' % (r['name'], '; '.join(n for n in (lnote, fnote) if n))
	# Recipes the evidence has no row for, whose trainers disagree by exactly 25: the lower.
	covered, wcdb_max = set(), {}
	for r in csv.DictReader(open(os.path.join(folder, 'warcraftdb-evidence.csv'), encoding='utf-8')):
		covered.add(int(r['spell']))
		if re.fullmatch(r'\d+', (r['wcdb_max'] or '').strip()):
			wcdb_max[int(r['spell'])] = int(r['wcdb_max'])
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
	# Fees ForeverDB.net saw at a Forever trainer at exactly ours / 0.9, a round price: ours is the
	# Honored price (ceil(0.9 x the full one): Calc.lua's DISCOUNT), ForeverDB.net's the full one.
	# Where ForeverDB.net's is ours / 0.9 but no round price (2667 for 2400), it worked its number
	# out from an Honored one it took ours to be: ours stays (CMaNGOS classic-db's sniffed trainer
	# lists have 0.9 x ours, 2160 for 2400: ours is the full price).
	for sid, rows in sorted(ours.items()):
		if sid not in fdb or (sid in fixes and fixes[sid][1] is not None):
			continue
		fees = sorted({c for n, c, _ in rows if n not in TRAINER_DROP})
		if len(fees) != 1 or fees[0] <= 0:
			continue
		v = fdb[sid]
		if v != fees[0] and v % ROUND == 0 and -(-v * 9 // 10) == fees[0]:
			learn = fixes[sid][0] if sid in fixes else None
			fixes[sid] = (learn, v)
			why = 'fee ForeverDB.net (seen at a Forever trainer)%s, ours its Honored price' % (
				' = warcraftdb highest' if wcdb_max.get(sid) == v else '')
			notes[sid] = (notes[sid] + '; ' + why) if sid in notes else 'spell %d: %s' % (sid, why)
			counts['fee: foreverdb, ours Honored'] += 1
	# Learn skills the game's own record backs.
	seen = {sid: (v[0], v[1] + ' (learn seen)', v[2] if len(v) > 2 else None) for sid, v in LEARN_SEEN.items()}
	for sid, (learn, name) in CALCULATED.items():
		if sid in seen:
			raise SystemExit('spell %d: calculated and seen' % sid)
		seen[sid] = (learn, '%s: learn calculated (Classic + the shift of yellow), unconfirmed' % name, None)
	for sid, (learn, why, fee) in sorted(seen.items()):
		if sid not in ours:
			raise SystemExit('spell %d: no trainer rows of ours' % sid)
		if sid in fixes:
			raise SystemExit('spell %d: fixed twice' % sid)
		fixes[sid] = (learn, fee)
		notes[sid] = why
		counts['learn: calculated' if sid in CALCULATED else 'learn: seen in the game'] += 1
	with open(os.path.join(folder, 'eglink-trainers.csv'), encoding='utf-8') as fh:
		for r in csv.DictReader(fh):
			sid = int(r['spell'])
			if sid not in ours or sid in EGLINK_SKIP:
				continue
			old = fixes.pop(sid, (None, None))
			notes.pop(sid, None)
			learn, fee = int(r['skill']), int(r['fee']) if r['fee'] else old[1]
			rows = ours[sid]
			learn = learn if {k for _, _, k in rows} != {learn} else None
			fee = fee if fee is not None and {c for _, c, _ in rows} != {fee} else None
			if learn is not None or fee is not None:
				fixes[sid] = (learn, fee)
				notes[sid] = "%s: trainer windows (EG Link)" % r['name']
				counts['trainer windows (EG Link)'] += 1
	return fixes, notes, counts, ours


def lua(v):
	return 'false' if v is None else str(v)


def write(fixes, notes, ours):
	out = [
		'-- Generated by Tools/fixes.py; do not edit.',
		'-- Learn skills and trainer fees put right for WoW Forever, over ForeverRecipes\' trainer rows',
		'-- (Data/Sources.lua) and Data/Client.lua\'s. Facts from forever.warcraftdb.com ("warcraftdb": its',
		'-- trainers\' required skill, and its highest price, the full one, before reputation discounts)',
		'-- and wow-professions.com\'s Forever leveling guides; "Wowhead": its page, read by hand; "pattern -25":',
		'-- Blacksmithing recipes neither site lists, of the tier where every one they cover is 25 below',
		'-- ForeverRecipes\' skill; "split -25, the lower": recipes whose trainers disagree by exactly 25,',
		'-- set to the lower at every trainer (warcraftdb\'s value for the one it covers; checked in game).',
		'-- "foreverdb": fees ForeverDB.net saw at a Forever trainer, where Professionally Lost has the same;',
		'-- "learn seen": learn skills a character\'s SavedVariables know the recipe below, ForeverDB.net agreeing.',
		'-- "unconfirmed": a learn skill no source on record states ("pattern -25", "learn calculated": see',
		'-- Tools/fixes.py, CALCULATED); kept until a trainer window shows the real one.',
		'-- Fees are full prices: what a trainer asks at Neutral.',
		'-- "trainer windows (EG Link)": what Forever trainers asked in players\' own windows. Data from Efficient Games',
		'-- (https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/); changed:',
		'-- one skill and one full fee per recipe, only where the rows differ.',
		'-- Data: ForeverDB.net (https://foreverdb.net). Reuse requires this credit (GPL-3.0 section 7(b)).',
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
		'-- NPCs listed as trainers that teach nothing: their rows are taken out of every recipe list.',
		'ns.TrainerDrop = {',
	]
	for npc, why in sorted(TRAINER_DROP.items()):
		out.append('[%d]=true, -- %s' % (npc, why))
	out += [
		'}',
		'if type(ns.Trainers) == "table" then',
		'	for spell, list in pairs(ns.Trainers) do',
		'		if type(list) == "table" then',
		'			for i = #list, 1, -1 do',
		'				local rec = list[i]',
		'				if type(rec) == "table" and ns.TrainerDrop[rec[1]] then table.remove(list, i) end',
		'			end',
		'			if #list == 0 then ns.Trainers[spell] = nil end',
		'		end',
		'	end',
		'end',
		'ns.TrainerDrop = nil',
		'',
		'-- Orange starts at the skill a trainer teaches the recipe at. The data capped it at yellow from',
		"-- trainer skills that were too high for Forever (Runecloth Belt: 225, trainers 210), so it is set",
		'-- from the trainer rows as they now are: the lowest, where that is below it.',
		'if type(ns.Recipes) == "table" and type(ns.Trainers) == "table" then',
		'\tfor spell, list in pairs(ns.Trainers) do',
		'\t\tlocal row = ns.Recipes[spell]',
		'\t\tlocal t = type(row) == "table" and row[2]',
		'\t\tif type(t) == "table" and type(t[1]) == "number" and type(list) == "table" then',
		'\t\t\tfor _, rec in ipairs(list) do',
		'\t\t\t\tlocal learn = type(rec) == "table" and rec[3]',
		'\t\t\t\tif type(learn) == "number" and learn > 0 and learn < t[1] then t[1] = learn end',
		'\t\t\tend',
		'\t\tend',
		'\tend',
		'end',
		'',
		'-- Learned with the profession (the client\'s SkillLineAbility AcquireMethod 1), though trainers list it',
		'-- too, at a higher skill: orange starts at the profession\'s skill; the trainer rows keep theirs.',
		'ns.LearnWithProfession = {',
	]
	for sid, (at, why) in sorted(WITH_PROFESSION.items()):
		out.append('[%d]=%d, -- %s' % (sid, at, why))
	out += [
		'}',
		'if type(ns.Recipes) == "table" then',
		'\tfor spell, at in pairs(ns.LearnWithProfession) do',
		'\t\tlocal row = ns.Recipes[spell]',
		'\t\tlocal t = type(row) == "table" and row[2]',
		'\t\tif type(t) == "table" and type(t[1]) == "number" and at < t[1] then t[1] = at end',
		'\tend',
		'end',
		'ns.LearnWithProfession = nil',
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
	if '--foreverdb' not in argv:
		raise SystemExit(__doc__)
	i = argv.index('--foreverdb')
	fdb_folder = argv[i + 1]
	del argv[i:i + 2]
	fixes, notes, counts, ours = build(argv[0], fdb_folder)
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
