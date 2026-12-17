extends Reference

const Book = preload("res://scripts/bestiary.gd")
const C = preload("res://scripts/catalog.gd")
const D = preload("res://scripts/dungeon.gd")
const MAX_LIVING = 24
# Every stat starts at 1 before the bonus points; the reset status returns a player to these.
const BASE = {"str":1,"dex":1,"agi":1,"int":1,"con":1,"wil":1,"luck":1,"per":1}
# Effects run in order. A special may require a specific range or a pulse.
# Keep effects with additional side effects (movement, damage, rolls) in the phase handler.
const HIT_STATUS = {
	5: {"spam": 2},
	37: {"weapon": 1},
	62: {"confuse": 2},
	81: {"cold": 2},
	84: {"熱": 3},
	103: {"毒": 3, "confuse": 2},
	116: {"毒": 3},
	121: {"weak": 2},
	136: {"noheal": 2},
	139: {"ignite": 3},
}
const SPECIAL_STATUS = {
	17: {"noise": 2},
	27: {"paper": 1},
	169: {"heavy": 1},
	213: {"no_shot": 3},
	232: {"curse": 2},
	233: {"heavy": 1, "gravity": 1},
}
const ADJACENT_STATUS = {28: {"blind": 1}, 118: {"cold": 1}}
const SPECIAL_AREAS = {
	39: {"kind": "wet", "radius": 3, "turns": 3, "pulse": false},
	60: {"kind": "毒", "radius": 3, "turns": 3, "pulse": true},
	137: {"kind": "sleep", "radius": 3, "turns": 1, "pulse": true},
	154: {"kind": "lava", "radius": 2, "turns": 2, "pulse": false},
}

var g
var d
var party = []


func _init(game, zone):
	g = game
	d = zone
	for slot in g.order:
		var p = g.players[slot]
		if p.hp > 0 and g._zone(p) == d:
			party.append(p)


static func has(p, key, turn):
	return p.effects.get(key, -1) >= turn


static func stat(p, key, turn):
	var value = p[key]
	if has(p,"reset",turn):
		value = BASE[key]
	if has(p,"weak",turn):
		value = int(value * 0.7)
	if key == "agi":
		if has(p,"gravity",turn):
			return 0
		if has(p,"cold",turn):
			value = int(value / 2)
	return value


const STATUS_NAMES = {"stun":"行動不能","blind":"暗闇","spam":"広告妨害","weak":"能力低下",
	"confuse":"混乱","peace":"攻撃禁止","noheal":"回復禁止","nohack":"ハック禁止","drain":"SP回復停止",
	"emp":"装備停止","cold":"冷却","charm":"魅了","infection":"感染","gravity":"重力場",
	"curse":"呪い","reset":"能力初期化","no_shot":"射撃禁止","weapon":"武器停止"}


func effect(p, key, length = 1):
	if not has(p,key,g.turn) and STATUS_NAMES.has(key):
		g.log_event(p,"%s %dターン" % [STATUS_NAMES[key],length])
	p.effects[key] = max(p.effects.get(key,0),g.turn + length)


func chance(percent):
	return g.rng.randi_range(1,100) <= percent


func fear(p):
	if g._roll(C.fear_roll(g._stat(p,"wil"))):
		g.log_event(p,"WIL！恐怖に抵抗")
		return false
	p.fear_turn = g.turn + 1
	g.log_event(p,"恐怖  次ターン会心なし")
	return true


func bind_player(p, turns):
	if not g._roll(C.resist_roll(g._stat(p,"con"))):
		p.net = max(p.net,turns)
		g.say(p,"拘束 %dターン" % turns)


func wound(p, amount, label):
	if p.hp > 0 and amount > 0:
		g.log_event(p,"%s  %dダメージ" % [label,amount])
		g._damage(p,int(amount))


func live(p):
	return p.hp > 0 and g._zone(p) == d


func start_turn(p):
	for key in p.effects.keys():
		if p.effects[key] < g.turn:
			p.effects.erase(key)
	if p.effects.get("infection",-1) == g.turn:
		wound(p, int(g._max_hp(p)/3),"感染")
	for key in ["毒","出血","熱","猛毒","消化"]:
		if has(p,key,g.turn):
			wound(p,{"毒":p.get("venom",1),"出血":2,"熱":3,"猛毒":5,"消化":4}[key],key)
	if not has(p,"毒",g.turn):
		p.venom = 0


func intercept(p, action):
	if has(p,"stun",g.turn):
		g.say(p,"行動不能")
		return true
	if has(p,"retreat",g.turn):
		push(p,p.away,1,false)
		g.say(p,"恐怖で後退")
		return true
	if action.kind == "move":
		if has(p,"confuse",g.turn):
			action.pos = p.pos + D.NEIGHBORS[g.rng.randi_range(0,7)]
		if has(p,"heavy",g.turn) and g.turn % 2 == 0:
			g.say(p,"重力で移動できない")
			return true
	if action.kind == "heal" and has(p,"noheal",g.turn):
		g.say(p,"回復禁止")
		return true
	if action.kind == "attack":
		if has(p,"peace",g.turn) or (has(p,"no_shot",g.turn) and C.gear(p.weapon).fx == "shot"):
			g.say(p,"攻撃を封じられた")
			return true
		if has(p,"charm",g.turn) and action.id >= g.players.size():
			g.say(p,"魅了で敵を攻撃できない")
			return true
	return false


func push(p, direction, steps, resist = true, hazards = false):
	if resist and g._roll(C.resist_roll(g._stat(p,"str"))):
		g.log_event(p,"STR！押し戻しに抵抗")
		return
	for _i in range(steps):
		var dest = p.pos + direction
		if not d.cells.has(dest) or dest == d.exit or not D.enemy_at(d,dest).empty() or not g.player_at(p.floor,dest,p.id).empty():
			break
		p.pos = dest
		for trap in d.traps:
			if trap.pos == dest:
				if hazards:
					g._spring(p,d,trap)
				return


func is_open(pos, ignore = null):
	if not d.cells.has(pos) or pos in [d.entry,d.exit]:
		return false
	for p in party:
		if live(p) and p.pos == pos:
			return false
	for e in d.enemies:
		if e != ignore and e.hp > 0 and e.pos == pos:
			return false
	return true


func nearby(pos):
	for cell in D.distances(d.cells,pos,8):
		if is_open(cell):
			return cell
	return null


# Living enemies, or only those with one special ability. Rules look at e.ability, the number of the enemy whose
# special effect is used; e.kind is the enemy itself, for its name, species, range and steps.
func living(ability = -1):
	var result = []
	for e in d.enemies:
		if e.hp > 0 and (ability == -1 or e.ability == ability):
			result.append(e)
	return result


func spawn(parent, kind, count, clone = false):
	for _i in range(count):
		if living().size() >= MAX_LIVING:
			return
		var pos = nearby(parent.pos)
		if pos == null:
			return
		var minion = C.enemy(kind,parent.floor_no,d.get("next_spawn",300),pos)
		d.next_spawn = minion.id + 1
		minion.owner = parent.id
		minion.xp = 0
		if clone:
			minion.decoy = true
			minion.hp = 1
			minion.max_hp = 1
		d.enemies.append(minion)


func guards(e):
	var total = 0
	for ally in d.enemies:
		if ally.owner == e.id and ally.hp > 0:
			total += 1
	return total


func reveal(p, e):
	if not e.hidden or e.revealed.has(p.id):
		return true
	var gap = D.distance(p.pos,e.pos)
	if gap <= 1 and not e.ability in [32,36,111,115,135,147,190]:
		return true
	if e.ability in [32,190]:
		return false
	if e.ability == 135:
		return not d.get("grass",[]).has(e.pos)
	if e.ability == 36 and e.pos != e.from:
		return true
	if e.get("checks",{}).get(p.id,-1) != g.turn:
		if not e.has("checks"):
			e.checks = {}
		e.checks[p.id] = g.turn
		if g._roll(C.notice_roll(g._stat(p,"per"))):
			e.revealed[p.id] = true
	return e.revealed.has(p.id)


func contact(e,p):
	e.hidden = false
	g.say(p,"%sを発見" % Book.info(e.kind).name)
	if e.ability in [32,115,147,190] and not e.has("triggered"):
		e.triggered = true
		if e.ability == 190:
			spawn(e,181,3)
		else:
			strike(e,p,2.0 if e.ability == 147 else 1.0)
		if e.ability == 147:
			e.hp = 0


func blast(e,radius,power):
	for p in party:
		if live(p) and max(abs(p.pos.x-e.pos.x),abs(p.pos.y-e.pos.y)) <= radius:
			wound(p,power,Book.info(e.kind).skill)


func death(e):
	if e.hp > 0 or e.has("fallen"):
		return
	var k = e.ability
	if (k in [164,191] and e.revives == 0) or (k == 235 and e.revives < 2):
		e.revives += 1
		e.hp = 30 if k == 164 else int(e.max_hp/2)
		if k == 191:
			var state = e.get("history",[[e.pos,e.max_hp]])[0]
			if is_open(state[0],e):
				e.pos = state[0]
			e.hp = state[1]
		if k == 235:
			blast(e,2,12)
		return
	e.fallen = g.turn
	for item in e.get("taken",[]):
		g._drop_loot(d,e.pos,"gear",1,item)
	e.taken = []
	if k in [24,101,159,211,43,170,195]:
		blast(e, 4 if k == 211 else (1 if k in [24,101,43,170] else 2),5 if k == 24 else e.power)
	if k == 252:
		e.return_at = g.turn + 5
	if k == 254 and not living(254).empty():
		e.return_at = g.turn + 3
	for other in d.enemies:
		if other != e and other.has("return_at") and (other.ability == 252 or (k == 254 and other.ability == 254)):
			other.erase("return_at")


func revive(e, fraction):
	var cell = nearby(e.pos)
	if cell != null:
		e.pos = cell
		e.hp = max(1,int(e.max_hp*fraction))
		e.erase("fallen")
		e.erase("return_at")
		e.xp = 0


func enemy_agi(e):
	var value = e.agi
	if e.ability in [11,124] and e.hp*2 <= e.max_hp:
		value = int(value*1.5)
	if e.buff >= g.turn:
		value += 10
	if Book.info(e.kind).type == "機" and not living(159).empty() and e.ability != 159:
		value += 10
	return value


func defense(e):
	var value = e.def
	if e.ability == 180 and e.age % 4 < 2:
		value *= 2
	if Book.info(e.kind).type == "機" and e.ability != 155 and not living(155).empty():
		value += 5
	return value


# hacking: the attack comes from the hack skill, which may hack a machine or a program.
func attack(p,e,hacking = false):
	if not reveal(p,e):
		contact(e,p)
		return
	for ally in living(93):
		if D.distance(ally.pos,e.pos) == 1:
			e = ally
			break
	var k = e.ability
	var info = Book.info(e.kind)
	var shot = C.gear(p.weapon).fx == "shot"
	var element = "electric" if p.weapon in ["knife","baton"] else ("fire" if p.weapon in ["hammer","plasma"] else "physical")
	if k in [50,184] and not e.has("engaged") and not e.has("decoy"):
		e.engaged = true
		spawn(e,26 if k==50 else e.kind,2 if k==50 else 1,k==184)
	if k in [50,184] and guards(e)>0:
		g.say(p,"部下・分身が盾になった")
		return
	if g._missed(p,e.pos):
		return
	var dodge = enemy_agi(e)
	if k in [126,217]:
		dodge += 60
	if k in [140,183] or (k == 71 and shot):
		dodge = 100
	if k == 247:
		dodge = 160
	if g._roll(dodge):
		g.say(p,"%sに回避された" % info.name)
		return
	var hit = g._hit(p,defense(e))
	if k in [133,209] and hit.prefix != "":
		hit.amount = int(hit.amount/2)
		hit.prefix = ""
	var amount = hit.amount
	var side = (p.pos-e.pos).dot(e.facing)
	if k == 145 and shot:
		wound(p,amount,info.skill)
		return
	if k == 241 and not chance(C.hack_chance(g._stat(p,"int")) - C.HACK_BASE):
		p.pos = g._landing(d,p.floor,p.id)
		g.say(p,"転移させられた")
		return
	if k == 243 and shot:
		g.say(p,"射撃を吸収された")
		return
	if k == 35 and not shot and element == "physical":
		amount -= 2
	if k == 106 or (k == 45 and side > 0 and shot) or (k == 74 and e.get("weapon","") == p.weapon):
		amount *= 0.5
	if k == 77 and side > 0:
		amount *= 0.3
	if k == 167 and side >= 0:
		amount *= 0.2
	if k == 117 and e.get("element","") == element:
		amount *= 0.5
	if k == 226:
		amount *= max(0.5,1-e.hits*0.1)
	if k == 178:
		amount = 1
	if k == 203 and element != "physical":
		e.seared = true
	if k == 231 and element == ["physical","electric","fire"][g.turn%3]:
		amount *= 2
	if element == "electric" and area_at(e.pos,"wet"):
		amount *= 2
	e.hits += 1
	e.weapon = p.weapon
	e.element = element
	amount = max(1,int(amount))
	var hack = hacking and info.type != "生" and chance(g.hack_chance(p))
	if hacking and not hack:
		hit.prefix += "ハック失敗  "
	if hack:
		amount += C.hack_bonus(g._stat(p,"int"))
		hit.prefix += "ハック！"
		e.hacks = e.get("hacks",0)+1
		if k in [140,182]:
			amount = e.hp
		if k == 98:
			wound(p,amount,info.skill)
	if k == 189 and e.get("hacks",0) < 2 and e.hits < C.GUARDIAN_HITS:
		g.say(p,"プロテクト解除までハック残り%d回／攻撃残り%d回" % [2-e.get("hacks",0), C.GUARDIAN_HITS-e.hits])
		return
	if k == 222 and living(k).size() >= 3:
		amount = max(1,int(amount*0.2))
	e.hp = max(0,e.hp-amount)
	e.hurt += amount
	if k == 157:
		effect(p,"blind")
	if k == 207 or (k == 70 and not shot):
		wound(p,max(1,int(amount*0.3)),info.skill)
	if k == 132 and not shot:
		effect(p,"猛毒",3)
	if e.hp == 0:
		if k == 30 and live(p):
			strike(e,p)
		death(e)
	if e.hp <= 0:
		if live(p):
			g.say(p,hit.prefix+"%sを撃破" % info.name)
			if info.boss:
				p.kills.append(e.kind)
			if e.xp > 0:
				g._gain_xp(p,e.xp)
		g._enemy_drops(d,e,p.floor+1)
	else:
		g.say(p,hit.prefix+"%sに %d ダメージ" % [info.name,amount])
		if live(p) and (k == 209 or (not shot and k in [53,126] and chance(30))):
			strike(e,p)


func strike(e,p,mult = 1.0, guaranteed = false):
	if not live(p):
		return
	var k = e.ability
	var info = Book.info(e.kind)
	e.motion = C.MOTION_ATTACK
	e.facing = g._unit(p.pos-e.pos)
	e.strike = p.pos
	e.hidden = false
	e.attacks += 1
	if k == 15:
		e.hp = max(0,e.hp-1)
		death(e)
	# Normal attacks pass through ghosts; special skills still hurt them.
	if g._is_ghost(p):
		g.log_event(p,"%sの攻撃がすり抜けた" % info.name)
		return
	var sure = guaranteed or k in [54,173,202,216,242,253] or (k == 179 and living(k).size()>=3)
	if not sure and ((k == 3 and chance(35)) or g._roll(C.dodge_roll(g._stat(p,"agi")))):
		g.log_event(p,"%sの攻撃を回避" % info.name)
		return
	if k == 66 and p.gold >= 10:
		p.gold -= 10
		g.say(p,"賄賂で10Gを失った")
		return
	var power = e.power
	if e.buff >= g.turn or (k == 76 and not allies(e,3).empty()):
		power += 4
	if k == 224:
		power += p.gold
	if k == 124 and e.hp*2<=e.max_hp:
		power = int(power*1.5)
	if k == 61:
		var roll = g.rng.randi_range(1,6)
		if roll <= 2:
			e.hp = min(e.max_hp,e.hp + roll*5)
			return
		mult *= roll / 4.0
	if k == 73:
		fear(p)
	if (k == 59 and e.attacks == 1) or (k == 73 and p.fear_turn >= g.turn) or (k == 110 and (p.net>0 or not p.effects.empty())):
		mult *= 1.5
	if k in [122,144,153,214]:
		mult *= 2
	var critical = k in [86,138,230] or (k == 47 and p.facing == e.facing and chance(65))
	critical = critical or (k in [58,160] and chance(60)) or (k in [3,57] and chance(10)) or (k != 236 and not living(236).empty() and chance(25))
	var armor = g._defense(p)
	if k in [29,95,151]:
		armor = int(armor/2)
	if k in [18,160,196,230,249]:
		armor = 0
	if k == 251:
		armor *= -2
	var amount = max(1,int(power*mult)-armor)*(2 if critical else 1)
	if k in [88,214] and fear(p):
		amount = max(amount,int(g._max_hp(p)*0.9))
	if k == 221 and p.hp*10 <= g._max_hp(p)*3:
		amount = p.hp
	if k in [18,29,67,151,163,211,238,239,249] or (k == 215 and e.age%4 == 1):
		if has(p,"ignite",g.turn):
			amount *= 3
		if k == 163 and has(p,"熱",g.turn):
			amount *= 2
		effect(p,"熱",2)
	if k in [91,108,177,253] or (k == 215 and e.age%4 == 3):
		if has(p,"wet",g.turn) or area_at(p.pos,"wet"):
			amount *= 2
	if k == 99:
		e.hp = min(e.max_hp,e.hp + int(min(p.hp,amount)*0.3))
	wound(p,amount,("会心！" if critical else "") + info.name)
	if not live(p):
		return
	_apply_hit_effect(e, p, critical, info)


func _apply_statuses(player: Dictionary, statuses: Dictionary) -> void:
	for key in statuses:
		effect(player, key, statuses[key])


func _apply_hit_effect(e, p, critical, info):
	var k = e.ability
	if HIT_STATUS.has(k):
		_apply_statuses(p, HIT_STATUS[k])
		return
	match k:
		1,26:
			if chance(20):
				effect(p,"stun")
		6,13,33,65,115,206:
			bind_player(p,2 if k in [13,65,206] else 1)
		9:
			var gold = min(p.gold,g.rng.randi_range(1,3))
			e.stolen += gold
			p.gold -= gold
			e.flee = 3
			g.say(p,"%dG盗まれた" % gold)
		10:
			if D.distance(e.pos,e.from) == 2 and e.pos-e.from == e.facing*2:
				push(p,e.facing,1,false)
		20,25,38,55,97,114,120,142,146,161,229:
			var steps = {20:2,25:4,55:3,97:2,114:8,142:8,229:3}.get(k,1)
			push(p,e.facing,steps,not k in [25,97,120,142,146],k == 142)
			if k == 146:
				effect(p,"wet",3)
			if k == 229:
				fear(p)
		31,51,130,148,171,204:
			if fear(p):
				if k in [130,204]:
					effect(p,"stun",2 if k == 204 else 1)
					if k == 204:
						effect(p,"熱",2)
				else:
					effect(p,"charm" if k == 51 else "peace")
		44:
			p.gold -= int(p.gold/10)
		46:
			bind_player(p,1)
			effect(p,"毒",3)
		48,158:
			push(p,-e.facing,6,false)
			if k == 158:
				effect(p,"stun")
		49:
			if fear(p):
				effect(p,"weak",3)
		57,106,123,168:
			if k != 57 or critical:
				p.rust += 2 if k == 168 else 1
		107:
			if not g._roll(C.resist_roll(g._stat(p,"con"))):
				effect(p,"confuse",2)
		63:
			if fear(p):
				effect(p,"paper",2)
		75:
			bind_player(p,2)
			effect(p,"猛毒",3)
			e.hp = min(e.max_hp,e.hp+5)
		80,220:
			effect(p,"emp",2)
			p.hp = min(p.hp,g._max_hp(p))
		92:
			if fear(p) and not p.bag.empty():
				g._drop_loot(d,p.pos,"gear",1,p.bag.pop_back())
		108:
			bind_player(p,2)
			effect(p,"stun")
		113:
			if not p.effects.has("infection"):
				effect(p,"infection",3)
		119,143:
			effect(p,"毒",3)
			if k == 143:
				p.venom = p.get("venom",0)+1
			if k == 119:
				fear(p)
		127:
			bind_player(p,2)
			effect(p,"消化",3)
		141:
			if not p.bag.empty():
				e.taken = e.get("taken",[]) + [p.bag.pop_back()]
				warp(e)
		150:
			fear(p)
		176:
			warp(e)
		181:
			p.sp = 0
			effect(p,"drain",2)
			effect(p,"nohack",2)
		188:
			for cell in p.seen.get(p.floor,{}).keys():
				if chance(40):
					p.seen[p.floor].erase(cell)
		192:
			if fear(p):
				wound(p,g._attack_power(p),info.skill)
		197:
			p.pos = g._landing(d,p.floor,p.id)
		199:
			effect(p,"emp")
			p.hp = min(p.hp,g._max_hp(p))
		215:
			match e.age%4:
				2: effect(p,"cold",2)
				0: effect(p,"毒",3)
		223:
			if chance(25):
				p.floor = max(0,p.floor-g.rng.randi_range(1,2))
				p.pos = g._arrival(g._zone(p),p.floor,p.id)
		227:
			if fear(p) and p.packs>0:
				g.use_pack(p)
		239:
			bind_player(p,1)
			fear(p)
		246:
			for key in ["毒","出血","stun"]:
				effect(p,key)
			fear(p)


func warp(e):
	var best = e.pos
	for pos in d.cells:
		if D.distance(pos,e.pos) > D.distance(best,e.pos) and is_open(pos):
			best = pos
	e.pos = best


func allies(e,radius):
	var result = []
	for other in living():
		if other != e and D.distance(other.pos,e.pos)<=radius:
			result.append(other)
	return result


func area_at(pos,kind):
	for patch in d.get("areas",[]):
		if patch.kind == kind and patch.until >= g.turn and D.distance(patch.pos,pos)<=patch.radius:
			return true
	return false


func area(pos,kind,radius,length):
	if not d.has("areas"):
		d.areas = []
	d.areas.append({"pos":pos,"kind":kind,"radius":radius,"until":g.turn+length-1})


func trap_at(pos,kind):
	if not d.cells.has(pos) or pos in [d.entry,d.exit,d.shop] or d.traps.size()>=30:
		return
	for t in d.traps:
		if t.pos == pos:
			return
	d.traps.append({"pos":pos,"kind":kind,"revealed":false})


func alert(e,p,ability = 0):
	for other in living():
		if other != e and (not ability or (other.ability == ability and (ability == 109 or D.distance(e.pos,other.pos)<=6))):
			other.alert = 12
			other.target = p.id
			if not ability:
				break


func special(e,p,dist):
	var k = e.ability
	var pulse = e.age%3 == 1
	var first = not e.has("engaged")
	e.engaged = true
	if SPECIAL_STATUS.has(k):
		_apply_statuses(p, SPECIAL_STATUS[k])
		return false
	if ADJACENT_STATUS.has(k):
		if dist == 1:
			_apply_statuses(p, ADJACENT_STATUS[k])
		return false
	if SPECIAL_AREAS.has(k):
		var field = SPECIAL_AREAS[k]
		if not field.pulse or pulse:
			area(e.pos, field.kind, field.radius, field.turns)
		return false
	match k:
		2,109:
			alert(e,p,k)
		7:
			if dist == 1 and pulse and fear(p):
				p.away = g._unit(p.pos-e.pos)
				effect(p,"retreat")
		8:
			if first:
				alert(e,p)
		16:
			if first and fear(p):
				effect(p,"weak_atk",3)
		40,184:
			if first and not e.has("decoy"):
				spawn(e,e.kind,1,true)
		41:
			if e.hp*2<=e.max_hp and not e.has("called"):
				e.called = true
				spawn(e,26,1)
		42:
			if pulse:
				_trigger_traps(e)
		50,150:
			if first or (k == 150 and pulse):
				spawn(e,26 if k==50 else 133,2-guards(e))
		52,121:
			for ally in allies(e,4):
				ally.buff = g.turn+3
		64,104,185:
			_recycle(e)
		68:
			if dist == 1:
				effect(p,"drain")
				effect(p,"noise")
				p.sp = max(0,p.sp-1)
		69:
			if dist == 1:
				fear(p)
		72,94:
			if pulse:
				for direction in D.DIRECTIONS:
					trap_at(p.pos+direction,"mine" if k==72 else "seeker")
		79:
			for ally in allies(e,4):
				if ally.hp < ally.max_hp:
					ally.hp = min(ally.max_hp,ally.hp+20)
					break
		85,208:
			_gravity(e)
		89:
			if dist<=3:
				effect(p,"smoke")
		90,186:
			if e.age%3 == 0 or (not living(166).empty() and e.age%3 == 2):
				spawn(e,4 if k==90 else e.kind,2 if k==90 else 1)
		102:
			if first:
				spawn(e,101,1)
		125:
			spawn(e,101,1)
			fear(p)
		129:
			if first:
				e.gold = 20
			if pulse and e.gold>=10:
				e.gold -= 10
				spawn(e,78,1)
		131:
			for cell in d.get("grass",[]).duplicate():
				if D.distance(cell,e.pos)<=2:
					d.grass.erase(cell)
		138,153:
			if not e.has("primed"):
				bind_player(p,2)
				e.primed = true
				return true
			e.erase("primed")
		149:
			if not d.traps.empty():
				g._spring(p,d,d.traps.pop_back())
		152:
			if dist == 1 and not d.traps.empty():
				var trap = d.traps[0]
				if is_open(trap.pos):
					p.pos = trap.pos
					g._spring(p,d,trap)
		175:
			spawn(e,164,1)
		194:
			for ally in allies(e,4):
				if not ally.has("possessed"):
					ally.possessed = true
					for attr in ["power","def","agi","hp","max_hp"]:
						ally[attr] = int(ally[attr]*1.5)
					e.hp = 0
					return true
		200:
			for trap in d.traps:
				trap.pos = g._landing(d,p.floor,p.id)
				trap.revealed = false
			if pulse:
				spawn(e,181,1)
		210:
			p.erosion = min(100,p.get("erosion",0)+1)
		219:
			if pulse:
				reshape(e)
		228:
			if e.age%4 == 0:
				effect(p,"stun")
		234:
			if dist == 1:
				p.wear += 1
				p.rust += 1
		237:
			if first:
				e.hp = p.hp
				e.max_hp = g._max_hp(p)
				e.power = g._attack_power(p)
				e.def = g._defense(p)
				e.agi = p.agi
				e.reach = C.gear(p.weapon).range
		240:
			for victim in party:
				effect(victim,"noheal" if e.age%2 else "nohack")
		245:
			if first and not p.kills.empty():
				spawn(e,p.kills.back(),1)
		250:
			if pulse:
				spawn(e,236,4)
				effect(p,"reset",3)
	return false


func _recycle(e):
	var k = e.ability
	for dead in d.enemies:
		if dead.hp>0 or dead.gate or dead.has("recycled"):
			continue
		if k != 185 and Book.info(dead.kind).type != ("機" if k==64 else "生"):
			continue
		dead.recycled = true
		if k == 64:
			e.hp = min(e.max_hp,e.hp+20)
		else:
			revive(dead,1.0 if k==185 else 0.5)
		if k != 185:
			break


func _gravity(e):
	var k = e.ability
	if k == 208:
		for ally in allies(e,6):
			var dest = nearby(e.pos)
			if dest != null:
				ally.pos = dest
	for victim in party:
		if live(victim) and D.distance(victim.pos,e.pos)<=(2 if k==85 else 6):
			push(victim,g._unit(e.pos-victim.pos),5,false)
			effect(victim,"gravity")


func _trigger_traps(e):
	for t in d.traps.duplicate():
		if D.distance(t.pos,e.pos)<=6:
			t.revealed = true
			for victim in party:
				if live(victim) and D.distance(t.pos,victim.pos)<=1:
					g._spring(victim,d,t)


func interior(pos):
	return pos.x>0 and pos.y>0 and pos.x<D.WIDTH-1 and pos.y<D.HEIGHT-1


func reshape(e):
	var cells = d.cells.keys()
	D.rng_shuffle(cells,g.rng)
	for cell in cells:
		if not is_open(cell) or cell == d.shop or D.distance(cell,e.pos)>6:
			continue
		var busy = false
		for obj in d.traps + d.loot:
			busy = busy or obj.pos == cell
		if busy:
			continue
		for dir in D.DIRECTIONS:
			var wall = cell+dir
			if d.cells.has(wall) or not interior(wall):
				continue
			var copy = d.cells.duplicate()
			copy.erase(cell)
			copy[wall] = true
			if D.distances(copy,d.entry).size() == copy.size():
				d.cells = copy
				return


func move_enemy(e,pos):
	if e.hp <= 0 or e.get("bound_until",-1) >= g.turn or not is_open(pos):
		return false
	if e.ability == 19:
		trap_at(e.pos,"snare")
	if e.ability == 165:
		area(e.pos,"acid",0,5)
	e.facing = g._unit(pos-e.pos)
	e.pos = pos
	e.motion = C.MOTION_WALK
	if e.ability == 4:
		return true
	for trap in d.traps:
		if trap.pos != pos:
			continue
		if e.ability == 243:
			d.traps.erase(trap)
			return true
		# Enemy-laid traps target players. Lifts and holes never move a resident to another floor.
		match trap.kind:
			C.TRAP_SHOCK:
				trap.revealed = true
				e.hp = max(0,e.hp-C.shock_damage(e.floor_no))
				if e.hp == 0:
					death(e)
					return false
			C.TRAP_NET:
				trap.revealed = true
				e.bound_until = g.turn + C.NET_TURNS
				return false
			C.TRAP_WARP:
				trap.revealed = true
				var cell = nearby(d.entry)
				if cell != null:
					e.pos = cell
				return false
		break
	return true


func follow(e,p,limit):
	var walk = d.cells.duplicate()
	walk.erase(d.exit)
	walk.erase(d.entry)
	for other in living():
		if other != e:
			walk.erase(other.pos)
	for target in party:
		if live(target) and target != p:
			walk.erase(target.pos)
	var route = D.walk_distances(walk,p.pos,limit)
	var cost = route.get(e.pos,limit+1)
	for dir in D.NEIGHBORS:
		var dest = e.pos+dir
		if route.get(dest,limit+1)<cost and D.can_step(d.cells,e.pos,dest) and move_enemy(e,dest):
			return true
	return false


func flee(e,p):
	var dirs = D.NEIGHBORS.duplicate()
	D.rng_shuffle(dirs,g.rng)
	for dir in dirs:
		if D.distance(e.pos+dir,p.pos)>D.distance(e.pos,p.pos) and D.can_step(d.cells,e.pos,e.pos+dir) and move_enemy(e,e.pos+dir):
			break


func rush(e,p):
	var dir = g._unit(p.pos-e.pos)
	if dir.x*dir.y != 0:
		return false
	for _i in range(8):
		var pos = e.pos+dir
		if pos == p.pos:
			if e.ability in [43,170]:
				e.hp = 0
				death(e)
			else:
				strike(e,p)
				if e.ability==161 and live(p):
					strike(e,p)
			break
		if e.ability in [25,218] and interior(pos):
			d.cells[pos] = true
		if not move_enemy(e,pos):
			break
	return true


func area_attack(e,p,dist):
	var k = e.ability
	var delta = p.pos-e.pos
	var line = delta.x*delta.y == 0
	if k in [25,43,161,212,218] and (k != 43 or e.hp*4<=e.max_hp) and line:
		return rush(e,p)
	if k in [170,43] and dist == 1 and (k==170 or e.hp*4<=e.max_hp):
		e.hp = 0
		death(e)
		return true
	if k == 214 and (not line or p.facing != g._unit(-delta)):
		return false
	if k in [54,87,205,225]:
		if k in [54,87] and not line:
			return false
		if e.charge==0:
			e.aim = p.pos
			g.say(p,"%s  攻撃予告" % Book.info(e.kind).skill)
		e.charge += 1
		if e.charge <= (2 if k==87 else 1):
			return true
		e.charge = 0
		if k==87:
			for victim in party:
				if victim.pos.x == e.pos.x or victim.pos.y == e.pos.y:
					strike(e,victim)
			return true
	if k in [56,105,131,46,49,80,96,103,134,156,196,205,216,225,229,249]:
		var dir = g._unit(delta)
		for victim in party:
			var v = victim.pos-e.pos
			var gap = D.distance(e.pos,victim.pos)
			var radius = {56:1,105:1,131:1,46:2,49:3,103:2,229:5}.get(k,6)
			var inside = max(abs(v.x),abs(v.y))<=radius
			if k in [80,156,205]:
				var around = victim.pos-(e.aim if k==205 else p.pos)
				inside = max(abs(around.x),abs(around.y))<=(4 if k==205 else 1)
			if k == 134:
				inside = abs(v.x)==abs(v.y) and gap<=12
			if k == 196:
				inside = v.dot(dir)>0 and abs(v.cross(dir))<=v.dot(dir) and gap<=5
			if k in [216,225]:
				inside = D.visible(d.cells,e.pos,victim.pos,6)
			if inside:
				strike(e,victim)
		if k==96:
			flee(e,p)
		return true
	if k in [67,95] and line:
		for victim in party:
			if g._unit(victim.pos-e.pos)==g._unit(delta) and C.reaches(d.cells,e.pos,victim.pos,Book.info(e.kind).range):
				strike(e,victim)
		return true
	if k in [173,187,202,242] and (k in [173,187] or line):
		if k==187 and not line:
			var corner = Vector2(p.pos.x,e.pos.y)
			if not C.reaches(d.cells,e.pos,corner,6) or not C.reaches(d.cells,corner,p.pos,6):
				return false
		strike(e,p)
		return true
	return false


func act(e):
	var k = e.ability
	var info = Book.info(e.kind)
	e.age += 1
	if e.has("decoy"):
		return
	if k == 191:
		e.history = e.get("history",[])
		e.history.append([e.pos,e.hp])
		if e.history.size()>3:
			e.history.pop_front()
	if k==248:
		e.power += 2
		e.def += 2
	var regen = {14:1,112:8,203:25}.get(k,0)
	if not living(236).empty() and k != 236:
		regen += 3
	if not e.has("seared"):
		e.hp = min(e.max_hp,e.hp+regen)
	var closest = 999
	var target = {}
	for p in party:
		if not live(p):
			continue
		var gap = D.distance(e.pos,p.pos)
		if k in [91,174,211] and gap<=(1 if k==91 else 2):
			wound(p,max(1,int(g._max_hp(p)*0.05)) if k==174 else int(e.power/3),info.skill)
		if k==193 and gap<=3:
			effect(p,"gravity")
		if k==162:
			push(p,D.DIRECTIONS[int(e.age/3)%4],2,false)
		if k == 253:
			# A persistent floor hazard uses chip damage outside melee range.
			strike(e,p,1.0 if gap <= 1 else 0.01)
		if (k == 177 and e.age%3==0) or (k == 238 and gap<=info.range and e.age%3==0) or (k==180 and e.age%4<2):
			strike(e,p)
			if k==177:
				effect(p,"nohack",2)
		if gap < closest and (not g._stealthy(p) or gap<=2 or k==83 or e.alert>0 or k==242):
			closest = gap
			target = p
		if e.alert>0 and e.get("target",-1)==p.id:
			closest = gap
			target = p
			break
	if k in [162,177,238,253] or (k==180 and e.age%4<2):
		return
	var limit = 100 if e.alert>0 else max(4,info.range)
	e.alert = max(0,e.alert-1)
	if target.empty() or closest>limit:
		return
	if k in [32,115,147,190] and e.hidden:
		return
	if e.get("flee",0)>0:
		flee(e,target)
		e.flee -= 1
		return
	if k==58 and chance(35):
		move_enemy(e,e.pos+D.DIRECTIONS[g.rng.randi_range(0,3)])
		return
	if special(e,target,closest) or not live(target):
		return
	if k==195 or (k==182 and closest>1):
		return
	var reach = e.get("reach",info.range)
	if (closest<=reach or k in [25,43,56,105,131,161,170,218,214]) and area_attack(e,target,closest):
		return
	if k in [172,201] and closest>1:
		var step = g._unit(target.pos-e.pos)
		var dest = e.pos+step
		if not d.cells.has(dest) and interior(dest):
			if k==201 and not e.gate:
				e.pos = dest
				return
			dest += step
		move_enemy(e,dest)
		return
	if k in [86,122] and closest>1 and closest<=reach:
		var dir = g._unit(target.pos-e.pos)
		move_enemy(e,target.pos-dir)
	for action in range(info.move+1):
		if not live(target):
			break
		var can_hit = C.reaches(d.cells,e.pos,target.pos,reach)
		if k==201 and D.distance(e.pos,target.pos)<=1:
			can_hit = true
		if can_hit:
			if action == info.move and action>0 and not k in [10,100,198]:
				break
			var hits = {34:2,78:3,100:2,143:3,198:2,206:2,217:4,239:3,244:6}.get(k,1)
			if k==22 and chance(40):
				hits = 2
			for _i in range(hits):
				if live(target) and e.hp>0:
					strike(e,target,{78:0.4,143:0.4,244:0.24}.get(k,1.0))
			if k in [9,21]:
				flee(e,target)
			break
		if action == info.move or not follow(e,target,limit+2):
			break


func phase():
	for patch in d.get("areas",[]).duplicate():
		if patch.until < g.turn:
			d.areas.erase(patch)
	for enemy in d.enemies.duplicate():
		if enemy.hp>0:
			act(enemy)
		elif enemy.has("return_at") and enemy.return_at<=g.turn:
			revive(enemy,1.0)
	for p in party:
		if not live(p):
			continue
		for t in d.traps.duplicate():
			if t.kind == "seeker" and D.distance(t.pos,p.pos)<=4:
				var path = D.distances(d.cells,p.pos,6)
				for dir in D.DIRECTIONS:
					if path.get(t.pos+dir,99)<path.get(t.pos,99):
						t.pos += dir
						break
				if t.pos == p.pos:
					g._spring(p,d,t)
		if area_at(p.pos,"毒"):
			effect(p,"毒",3)
		if area_at(p.pos,"sleep"):
			effect(p,"stun",2)
		if area_at(p.pos,"lava") or area_at(p.pos,"acid"):
			wound(p,10,"危険な床")
		var posts = living(82)
		for a in posts:
			for b in posts:
				if a.id<b.id and C.reaches(d.cells,a.pos,b.pos,20) and D.distance(a.pos,p.pos)+D.distance(b.pos,p.pos)==D.distance(a.pos,b.pos):
					wound(p,a.power,"光線網")
