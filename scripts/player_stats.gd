extends Reference

const Catalog = preload("res://scripts/catalog.gd")
const Rules = preload("res://scripts/enemy_rules.gd")


static func is_ghost(player: Dictionary) -> bool:
	return player.has("ghost_until") and player.hp > 0


static func weight(player: Dictionary, turn: int) -> int:
	var total = Catalog.weight(player.weapon) + Catalog.weight(player.armor)
	for id in player.bag:
		total += Catalog.weight(id)
	return total * (2 if Rules.has(player,"heavy",turn) else 1)


static func can_carry(player: Dictionary, id: String, turn: int) -> bool:
	return player.bag.size() < Catalog.BAG_LIMIT and weight(player, turn) + Catalog.weight(id) <= Catalog.capacity(player.str)


static func max_hp(player: Dictionary, turn: int) -> int:
	if is_ghost(player):
		return Catalog.GHOST_HP
	return Catalog.BASE_HP + Catalog.hp_bonus(player.con) + (0 if Rules.has(player,"emp",turn) else Catalog.gear(player.armor).hp) + player.hp_growth


static func attack_power(player: Dictionary, turn: int) -> int:
	var weapon = Catalog.gear(player.weapon)
	var base = 0 if Rules.has(player,"weapon",turn) or Rules.has(player,"emp",turn) else weapon.atk
	var power = base + Catalog.weapon_bonus(weapon, player.level, Catalog.melee_bonus(player.str))
	return int(max(1,power-player.wear-(2 if Rules.has(player,"weak_atk",turn) else 0)))


static func defense(player: Dictionary, turn: int) -> int:
	return 0 if Rules.has(player,"emp",turn) else int(max(0,Catalog.gear(player.armor).def-player.rust))


static func upgrade(player: Dictionary, id: String) -> bool:
	var bonus = Catalog.melee_bonus(player.str)
	var current = player[Catalog.gear(id).slot]
	return player.str >= Catalog.required_str(id) and Catalog.score(id, bonus) > Catalog.score(current, bonus)
