extends Reference

const MOTION_IDLE = 0
const MOTION_WALK = 1
const MOTION_ATTACK = 2

# Shared equipment and enemy definitions used by the server and the client.

# Stable IDs shared by lobby selections and match snapshots.
const CHARACTERS = [
	["ネットランナー", "netrunner"],
	["警備員", "security"],
	["メカニック", "p3_mechanic"],
	["コンカフェ嬢", "concafe"],
	["女子高生", "schoolgirl"],
	["忍者", "ninja"],
	["オタク", "otaku"],
	["ハッカー", "hacker"],
	["清掃員", "cleaner"],
	["坊主", "monk"],
	["パンクロッカー", "punk"],
	["学ランの学生", "gakuran"],
	["サラリーマン", "businessman"],
	["警察", "police"],
	["ヤクザ", "yakuza"],
	["老人", "elder"]
]

const BAG_LIMIT = 6
const BASE_HP = 10
const Book = preload("res://scripts/bestiary.gd")
# Player growth: defeating enemies grants XP, and each level raises max HP and sometimes attack.
const MAX_LEVEL = 50
const XP_STEP = 5
# Each level-up raises the maximum HP by 2 + CON / HP_PER_CON and the maximum SP by
# 1 + (INT + WIL) / SP_PER_MIND, from the stats at that moment.
const HP_PER_CON = 4
const SP_PER_MIND = 8
const LEVELS_PER_ATK = 3
# Healing packs restore this much HP, or a quarter of max HP if that is more.
const PACK_HEAL = 4
const START_WEAPON = "knife"
const START_ARMOR = "suit"

# Skill points: every player starts full and regains one every SP_INTERVAL turns.
const MAX_SP = 10
const SP_INTERVAL = 2
# Each player is given one of these at random when the match begins, and uses it with X.
# A skill that would do nothing, for want of a target or of room, costs no SP.
const SKILL_IDS = ["whirl", "aid", "dash", "snipe", "scan", "guard", "hack", "ghost", "bomb", "mine"]
const SKILLS = {
	"whirl": {"name": "回転斬り", "sp": 6, "attack": true,
		"desc": "周囲8マスの相手すべてに通常攻撃"},
	"aid": {"name": "応急処置", "sp": 6, "attack": false,
		"desc": "最大HPの30%（最低3）を回復"},
	"dash": {"name": "ダッシュ", "sp": 3, "attack": false,
		"desc": "向いている方向へ最大3マス進む"},
	"snipe": {"name": "狙撃", "sp": 5, "attack": true,
		"desc": "向いている方向の6マス先まで攻撃"},
	"scan": {"name": "罠探知", "sp": 3, "attack": false,
		"desc": "周囲5マスの隠れた罠を見つける"},
	"guard": {"name": "鉄壁", "sp": 4, "attack": false,
		"desc": "3ターンのあいだ被ダメージ半減"},
	"hack": {"name": "ハック", "sp": 4, "attack": true,
		"desc": "正面の機械・電脳の敵にハック攻撃"},
	# Passive: it cannot be used with X, and works by itself when the player is eliminated.
	"ghost": {"name": "ゴースト化", "sp": 0, "attack": false, "passive": true,
		"desc": "脱落すると幽霊になり50ターン行動できる"},
	"bomb": {"name": "自爆", "sp": 0, "attack": false, "passive": true,
		"desc": "脱落すると半径5マスのプレイヤーに999ダメージ"},
	"mine": {"name": "地雷設置", "sp": 4, "attack": false,
		"desc": "向いている隣のマスに自分にだけ見える地雷を置く"}}
# The bomb skill's blast reaches players within BLAST_RADIUS steps (across plus down) whom no wall hides.
const BLAST_RADIUS = 5
const BLAST_DAMAGE = 999
# A ghost has GHOST_HP, every stat at GHOST_STAT and no damage from normal attacks, and vanishes after GHOST_TURNS.
const GHOST_TURNS = 50
const GHOST_HP = 666
const GHOST_STAT = 255
const STAT_KEYS = ["str", "int", "con", "wil", "agi", "dex", "luck", "per"]
# Every player starts with BONUS_POINTS spread at random over the eight stats, and each level-up gives
# LEVEL_POINTS to a stat the player picks (at random when the turn runs out first).
const BONUS_POINTS = 10
const LEVEL_POINTS = 1
const SNIPE_RANGE = 6
const DASH_STEPS = 3
const SCAN_RADIUS = 5
const GUARD_TURNS = 3
const AID_PERCENT = 30
# Hacking is the hack skill's attack: it succeeds at HACK_BASE + INT × HACK_PER_INT percent and adds
# 1 + INT / HACK_DIVISOR damage.
const HACK_BASE = 50
const HACK_PER_INT = 5
const HACK_DIVISOR = 2
# The encrypted guardian (No.189) stays invincible until hacked twice, or struck this many times.
const GUARDIAN_HITS = 8

const WEAPONS = ["knife", "baton", "spear", "pistol", "hfblade", "plasma", "railgun", "hammer"]
const ARMORS = ["suit", "jacket", "exo", "camo", "riot", "plate", "nano", "ghost"]

const GEAR = {
	"knife": {"name": "ショックナイフ", "slot": "weapon", "atk": 2, "range": 1, "fx": "slash", "tier": 0,
		"desc": "支給品の電撃ナイフ。隣接する相手を斬る。"},
	"baton": {"name": "スタンバトン", "slot": "weapon", "atk": 3, "range": 1, "fx": "smash", "tier": 1,
		"desc": "警備員の電撃警棒。重い一撃で殴る。"},
	"spear": {"name": "レールスピア", "slot": "weapon", "atk": 2, "range": 2, "fx": "thrust", "tier": 1,
		"desc": "伸縮する槍。2マス先まで突ける。"},
	"pistol": {"name": "パルスガン", "slot": "weapon", "atk": 2, "range": 4, "fx": "shot", "tier": 2,
		"desc": "小型の光線銃。直線4マス先まで撃てる。"},
	"hfblade": {"name": "高周波ブレード", "slot": "weapon", "atk": 4, "range": 1, "fx": "slash", "tier": 2,
		"desc": "振動する刃。装甲ごと斬り裂く。"},
	"plasma": {"name": "プラズマランス", "slot": "weapon", "atk": 4, "range": 2, "fx": "thrust", "tier": 3,
		"desc": "高熱の槍。2マス先まで強く突ける。"},
	"railgun": {"name": "レールガン", "slot": "weapon", "atk": 3, "range": 5, "fx": "shot", "tier": 3,
		"desc": "電磁加速の狙撃銃。直線5マス先まで届く。"},
	"hammer": {"name": "ヒートハンマー", "slot": "weapon", "atk": 6, "range": 1, "fx": "smash", "tier": 3,
		"desc": "赤熱する大槌。隣接する相手を叩き潰す。"},
	"suit": {"name": "作業服", "slot": "armor", "def": 0, "hp": 0, "stealth": false, "tier": 0,
		"desc": "支給品の作業服。防御効果はない。"},
	"jacket": {"name": "防刃ジャケット", "slot": "armor", "def": 1, "hp": 0, "stealth": false, "tier": 1,
		"desc": "繊維を編み込んだ上着。被ダメージ-1。"},
	"exo": {"name": "強化外骨格", "slot": "armor", "def": 1, "hp": 4, "stealth": false, "tier": 2,
		"desc": "体を支える骨格。被ダメージ-1、最大HP+4。"},
	"camo": {"name": "光学迷彩", "slot": "armor", "def": 0, "hp": 0, "stealth": true, "tier": 2,
		"desc": "姿を背景に溶かす。敵は2マス以内でしか気付かない。"},
	"riot": {"name": "機動装甲", "slot": "armor", "def": 2, "hp": 0, "stealth": false, "tier": 2,
		"desc": "鎮圧部隊の装甲服。被ダメージ-2。"},
	"plate": {"name": "重装アーマー", "slot": "armor", "def": 2, "hp": 4, "stealth": false, "tier": 3,
		"desc": "全身を覆う装甲。被ダメージ-2、最大HP+4。"},
	"nano": {"name": "ナノスキン", "slot": "armor", "def": 3, "hp": 0, "stealth": false, "tier": 3,
		"desc": "皮膚に沿う極薄装甲。被ダメージ-3。"},
	"ghost": {"name": "ゴーストスーツ", "slot": "armor", "def": 1, "hp": 0, "stealth": true, "tier": 3,
		"desc": "迷彩付きの防護服。被ダメージ-1、隠密。"}
}

# Traps stay hidden until somebody steps on them. floor: first floor where the trap can appear.
const TRAP_SHOCK = "shock"
const TRAP_NET = "net"
const TRAP_WARP = "warp"
const TRAP_PIT = "pit"
const TRAP_HOLE = "hole"
const NET_TURNS = 2
const PIT_DAMAGE = 2
const HOLE_DAMAGE = 2
const FLOORS_PER_SHOCK = 20
const TRAPS = {
	"snare":{"name":"トラバサミ","floor":256,"desc":"1ダメージと1ターン拘束。"},
	"mine":{"name":"地雷","floor":8,"desc":"踏むと爆発し、HPが1/4（切り捨て）になる。"},
	"seeker":{"name":"追尾地雷","floor":256,"desc":"近づくと追尾し8ダメージ。"},
	"shock": {"name": "電撃床", "floor": 2, "desc": "踏むと感電する。上の階ほど痛い。防御力は効かない。"},
	"net": {"name": "拘束ネット", "floor": 4, "desc": "踏むと2ターン移動できない。攻撃や道具は使える。"},
	"warp": {"name": "転送装置", "floor": 6, "desc": "踏むと同じ階の別の場所へ飛ばされる。"},
	"pit": {"name": "暴走リフト", "floor": 11, "desc": "踏むと床ごと突き上げられ、2ダメージを受けて次の階へ上がる。"},
	"hole": {"name": "落とし穴", "floor": 3, "desc": "踏むと下の階へ落ち、2ダメージを受ける。"}
}


# Unlisted gear weighs one unit and has no strength requirement.
const WEIGHTS = {"baton": 2, "spear": 2, "hfblade": 2, "plasma": 3, "railgun": 4,
	"hammer": 5, "jacket": 2, "exo": 3, "riot": 3, "plate": 5}
const REQUIRED_STR = {"hammer": 6, "plate": 6, "railgun": 5, "riot": 4}


static func weight(id: String) -> int:
	return WEIGHTS.get(id, 1)


static func required_str(id: String) -> int:
	return REQUIRED_STR.get(id, 0)


static func pack_price(will: int) -> int:
	return int(max(4, 8 - int(will / 4)))


static func sell_price(id: String, will: int) -> int:
	return gear(id).tier * 2 + int(will / 4)


# Every stat starts at 1 and grows a point at a time. These turn stats into rolls out of 200 (half a
# percent each, as match.gd's _roll) and into the other numbers they drive.
static func dodge_roll(agi: int) -> int:
	return agi * 5


static func luck_roll(luck: int) -> int:
	return luck * 10


static func notice_roll(per: int) -> int:
	return per * 10


# STR against pushes; CON against binding and confusion.
static func resist_roll(value: int) -> int:
	return value * 10


static func fear_roll(will: int) -> int:
	return 20 + will * 10


static func disarm_roll(dex: int) -> int:
	return 60 + dex * 10


static func craft_roll(intellect: int) -> int:
	return 20 + intellect * 10


static func critical_roll(dex: int, will: int) -> int:
	return 10 + (dex + will) * 5


static func accuracy(dex: int) -> int:
	return int(min(100, 80 + dex * 2))


static func melee_bonus(strength: int) -> int:
	return int(strength / 4)


static func capacity(strength: int) -> int:
	return 14 + strength


static func hp_bonus(con: int) -> int:
	return int(con / 2)


static func regen(con: int) -> int:
	return 1 + int(con / 5)


static func hack_chance(intellect: int) -> int:
	return HACK_BASE + intellect * HACK_PER_INT


static func hack_bonus(intellect: int) -> int:
	return 1 + int(intellect / HACK_DIVISOR)


static func gear(id: String) -> Dictionary:
	return GEAR.get(id, GEAR[START_WEAPON])


# XP needed to advance from this level to the next one; 0 at the level cap.
static func xp_to_next(level: int) -> int:
	return level * XP_STEP if level < MAX_LEVEL else 0


static func level_hp_gain(con: int) -> int:
	return 2 + int(con / HP_PER_CON)


static func level_sp_gain(intellect: int, will: int) -> int:
	return 1 + int((intellect + will) / SP_PER_MIND)


static func pack_heal(max_hp: int) -> int:
	return int(max(PACK_HEAL, max_hp / 4))


static func level_atk(level: int) -> int:
	return int((level - 1) / LEVELS_PER_ATK)


static func weapon_bonus(weapon: Dictionary, level: int, melee: int) -> int:
	return level_atk(level) + (0 if weapon.fx == "shot" else melee)


static func reaches(cells: Dictionary, from: Vector2, to: Vector2, reach: int) -> bool:
	if from == to:
		return true
	var dx = int(abs(to.x - from.x))
	var dy = int(abs(to.y - from.y))
	# Straight lines and true diagonals only; a diagonal step counts as one tile of reach.
	if dx != 0 and dy != 0 and dx != dy:
		return false
	if max(dx, dy) > reach:
		return false
	var step = Vector2(sign(to.x - from.x), sign(to.y - from.y))
	var pos = from
	while pos != to:
		var next = pos + step
		# A diagonal line is blocked where it would pass a wall corner, as for walking.
		if step.x != 0 and step.y != 0 and not (cells.get(Vector2(next.x, pos.y), false) and cells.get(Vector2(pos.x, next.y), false)):
			return false
		if next != to and not cells.get(next, false):
			return false
		pos = next
	return true


static func tier_for_floor(number: int) -> int:
	if number <= 5:
		return 1
	if number <= 9:
		return 2
	return 3


static func pick_gear(rng: RandomNumberGenerator, tier: int, slot: String = "") -> String:
	var pool = []
	for id in GEAR:
		var item = GEAR[id]
		if item.tier >= max(1, tier - 1) and item.tier <= tier and (slot.empty() or item.slot == slot):
			pool.append(id)
	return pool[rng.randi_range(0, pool.size() - 1)]


static func pick_trap(rng: RandomNumberGenerator, number: int, last: bool) -> String:
	var pool = []
	for kind in TRAPS:
		# There is nothing below the last floor to fall into.
		if number >= TRAPS[kind].floor and not (last and kind == TRAP_PIT):
			pool.append(kind)
	return pool[rng.randi_range(0, pool.size() - 1)]


static func shock_damage(number: int) -> int:
	return 2 + int(number / FLOORS_PER_SHOCK)


static func score(id: String, melee_bonus: int = 0) -> int:
	var item = gear(id)
	if item.slot == "weapon":
		return (item.atk + (0 if item.fx == "shot" else melee_bonus)) * 3 + item.range - 1
	return item.def * 3 + item.hp + (2 if item.stealth else 0)


static func enemy(kind: int, number: int, id: int, pos: Vector2) -> Dictionary:
	var base = Book.info(kind)
	return {"id":id, "floor_no":number, "pos":pos, "kind":kind, "hp":base.hp, "max_hp":base.hp,
		"power":base.power, "def":base.def, "agi":base.agi, "xp":base.xp, "gate":false,
		"facing":Vector2.DOWN, "motion":0, "from":pos, "strike":pos, "hurt":0, "stolen":0,
		"age":0,"owner":-1,"revives":0,"charge":0,"buff":0,"alert":0,"hits":0,"attacks":0,
		"hidden":kind in [23,32,36,47,59,88,111,115,135,147,190,230],"revealed":{}}
