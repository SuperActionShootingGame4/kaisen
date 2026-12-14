extends Reference

# Shared equipment and enemy definitions used by the server and the client.

# Stable IDs shared by lobby selections and match snapshots.
const CHARACTERS = [
	["スカウト", "p1_scout"],
	["ガード", "p2_guard"],
	["メカニック", "p3_mechanic"],
	["ランナー", "p4_runner"],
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
# Enemies gain one point of a stat every this many floors, without an upper limit.
const FLOORS_PER_HP = 4
const FLOORS_PER_POWER = 30
const FLOORS_PER_DEF = 100
const FLOORS_PER_XP = 4
# The boss guards the gate on the last floor, so the match depth sets its strength.
const BOSS = "boss"
const BOSS_FLOORS_PER_HP = 2
const BOSS_FLOORS_PER_POWER = 25
# Player growth: defeating enemies grants XP, and each level raises max HP and sometimes attack.
const MAX_LEVEL = 50
const XP_STEP = 5
const LEVEL_HP = 2
const LEVELS_PER_ATK = 3
# Healing packs restore this much HP, or a quarter of max HP if that is more.
const PACK_HEAL = 4
const START_WEAPON = "knife"
const START_ARMOR = "suit"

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

# move: steps per turn (0 = stationary). range: straight-line attack reach.
const ENEMIES = {
	"drone": {"name": "監視ドローン", "xp": 2, "hp": 2, "power": 1, "def": 0, "move": 1, "range": 1, "slow": false,
		"steal": 0, "gold": 0, "gear": 0, "desc": "近づいて体当たりする基本の敵。"},
	"spider": {"name": "クモ型機", "xp": 3, "hp": 2, "power": 1, "def": 0, "move": 2, "range": 1, "slow": false,
		"steal": 0, "gold": 0, "gear": 0, "desc": "1ターンに2マス動く素早い敵。"},
	"sentry": {"name": "警備機", "xp": 5, "hp": 4, "power": 2, "def": 0, "move": 1, "range": 1, "slow": false,
		"steal": 0, "gold": 3, "gear": 25, "desc": "短い通路を守る主力機。"},
	"turret": {"name": "自動砲台", "xp": 4, "hp": 3, "power": 1, "def": 1, "move": 0, "range": 4, "slow": false,
		"steal": 0, "gold": 2, "gear": 20, "desc": "動かずに直線4マスを撃つ。"},
	"thief": {"name": "回収ボット", "xp": 4, "hp": 3, "power": 1, "def": 0, "move": 1, "range": 1, "slow": false,
		"steal": 3, "gold": 2, "gear": 0, "desc": "攻撃と同時にGを盗む。倒すと取り返せる。"},
	"heavy": {"name": "重装機", "xp": 12, "hp": 8, "power": 3, "def": 1, "move": 1, "range": 1, "slow": true,
		"steal": 0, "gold": 5, "gear": 100, "desc": "2ターンに1回だけ動く大型機。"},
	"boss": {"name": "門番ガーディアン", "xp": 20, "hp": 14, "power": 3, "def": 1, "move": 0, "range": 5, "slow": false,
		"steal": 0, "gold": 10, "gear": 100, "desc": "ゲートをふさぐボス。動かずに直線5マスを撃つ。倒すと道が開く。"}
}

# Traps stay hidden until somebody steps on them. floor: first floor where the trap can appear.
const TRAP_SHOCK = "shock"
const TRAP_NET = "net"
const TRAP_WARP = "warp"
const TRAP_PIT = "pit"
const NET_TURNS = 2
const PIT_DAMAGE = 2
const FLOORS_PER_SHOCK = 20
const TRAPS = {
	"shock": {"name": "電撃床", "floor": 2, "desc": "踏むと感電する。深い階ほど痛い。防御力は効かない。"},
	"net": {"name": "拘束ネット", "floor": 4, "desc": "踏むと2ターン移動できない。攻撃や道具は使える。"},
	"warp": {"name": "転送装置", "floor": 6, "desc": "踏むと同じ階の別の場所へ飛ばされる。"},
	"pit": {"name": "落とし穴", "floor": 11, "desc": "踏むと2ダメージを受けて次の階に落ちる。"}
}


static func gear(id: String) -> Dictionary:
	return GEAR.get(id, GEAR[START_WEAPON])


# XP needed to advance from this level to the next one; 0 at the level cap.
static func xp_to_next(level: int) -> int:
	return level * XP_STEP if level < MAX_LEVEL else 0


static func level_hp(level: int) -> int:
	return (level - 1) * LEVEL_HP


static func pack_heal(max_hp: int) -> int:
	return int(max(PACK_HEAL, max_hp / 4))


static func level_atk(level: int) -> int:
	return int((level - 1) / LEVELS_PER_ATK)


static func reaches(cells: Dictionary, from: Vector2, to: Vector2, reach: int) -> bool:
	if from == to:
		return true
	if from.x != to.x and from.y != to.y:
		return false
	if int(abs(to.x - from.x) + abs(to.y - from.y)) > reach:
		return false
	var step = Vector2(sign(to.x - from.x), sign(to.y - from.y))
	var pos = from + step
	while pos != to:
		if not cells.get(pos, false):
			return false
		pos += step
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


static func score(id: String) -> int:
	var item = gear(id)
	if item.slot == "weapon":
		return item.atk * 3 + item.range - 1
	return item.def * 3 + item.hp + (2 if item.stealth else 0)


static func enemy(kind: String, number: int, id: int, pos: Vector2) -> Dictionary:
	var base = ENEMIES[kind]
	var boss = kind == BOSS
	var hp = base.hp + int(number / (BOSS_FLOORS_PER_HP if boss else FLOORS_PER_HP))
	return {"id": id, "pos": pos, "kind": kind, "hp": hp, "max_hp": hp,
		"power": base.power + int(number / (BOSS_FLOORS_PER_POWER if boss else FLOORS_PER_POWER)),
		"def": base.def + int(number / FLOORS_PER_DEF), "xp": base.xp + int(number / FLOORS_PER_XP),
		"facing": Vector2.DOWN, "motion": 0, "from": pos, "strike": pos, "hurt": 0, "stolen": 0}
