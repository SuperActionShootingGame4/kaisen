extends "res://scripts/ui_theme.gd"

const UiDraw = preload("res://scripts/ui_draw.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
# The equipment screen is laid out in these coordinates: its top left corner sits here, and draw_equipment
# moves the whole screen from this point to the origin it is given.
const EQUIPMENT_ORIGIN = Vector2(47, 173)
const SP_COLOR = Color("#b48cff")
# The status chart's spokes, clockwise from the top, and the value that fills a spoke.
const STAT_CHART = [["str", "STR"], ["dex", "DEX"], ["agi", "AGI"], ["con", "CON"],
	["wil", "WIL"], ["luck", "LUK"], ["int", "INT"], ["per", "PER"]]
const STAT_CHART_FULL = 10.0
const BAG_ROW = Vector2(64, 340)
const BAG_ROW_STEP = 66
# Text on a button that would do nothing now.
const DISABLED_TEXT = Color("#4d6379")
# The timer's seven segments, A through F clockwise from the top and G the middle bar, lit for each digit.
const DIGIT_MASKS = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
const TIMER_WIDTH = 92

var art: UiDraw
var state: Dictionary
var touch: bool
var timer_segments = _make_timer_segments()


func setup(draw_tools: UiDraw, using_touch: bool) -> void:
	art = draw_tools
	touch = using_touch


static func _make_timer_segments() -> Array:
	var segments = []
	var centers = [Vector2(9, 2), Vector2(16, 9), Vector2(16, 23), Vector2(9, 30),
		Vector2(2, 23), Vector2(2, 9), Vector2(9, 16)]
	for i in range(7):
		var shape = PoolVector2Array()
		for point in [Vector2(-6, 0), Vector2(-4, -2), Vector2(4, -2),
				Vector2(6, 0), Vector2(4, 2), Vector2(-4, 2)]:
			var horizontal = i == 0 or i == 3 or i == 6
			shape.append(centers[i] + (point if horizontal else Vector2(point.y, point.x)))
		segments.append(shape)
	return segments


# Four digits: SS.CC below 100 seconds and SSS.S from there on, so long turns fit the same width.
static func _timer_digits(milliseconds: int) -> String:
	# Keep the last digit lit until the actual deadline.
	milliseconds = int(max(0, milliseconds))
	if milliseconds > 99990:
		return "%04d" % int((milliseconds + 99) / 100)
	return "%04d" % int((milliseconds + 9) / 10)


func _draw_timer(top_right: Vector2, scale: float, milliseconds: int, tint: Color) -> void:
	var digits = _timer_digits(milliseconds)
	# The decimal point follows this digit.
	var point = 2 if milliseconds > 99990 else 1
	var origin = (top_right - Vector2(TIMER_WIDTH * scale, 0)).round()
	for i in range(4):
		var x = i * 22 + (8 if i > point else 0)
		art.target.draw_set_transform(origin + Vector2(x * scale, 0), 0, Vector2.ONE * scale)
		var mask = DIGIT_MASKS[int(digits[i])]
		for segment in range(7):
			# Unlit segments are left out entirely.
			if mask & (1 << segment):
				art.target.draw_colored_polygon(timer_segments[segment], tint)
		if i == point:
			art.target.draw_rect(Rect2(23, 28, 4, 4), tint)
	art.target.draw_set_transform(art.draw_shift, 0, Vector2.ONE)


func draw_status(area: Rect2, remaining: int, target_info: Array, equip_open: bool, has_adjacent_trap: bool) -> void:
	var x = area.position.x
	var y = area.position.y
	var right = area.end.x
	var fraction = min(1.0, float(remaining) / state.turn_ms)
	var timer_color = GOLD if fraction < 0.25 else CYAN
	art.label(Vector2(x, y + 30), "%dF" % state.floor, 29, TEXT, true)
	art.label(Vector2(x + 72, y + 30), "/%dF" % state.depth, 14, MUTED, true)
	_draw_timer(Vector2(right, y + 7), clamp((area.size.x - 125) / TIMER_WIDTH, 0.5, 0.75), remaining, timer_color)
	art.target.draw_rect(Rect2(x, y + 39, area.size.x, 5), LINE)
	art.target.draw_rect(Rect2(x, y + 39, area.size.x * fraction, 5), timer_color)
	art.label(Vector2(x, y + 63), _floor_rule(), 14, RED if state.floor == state.depth else MUTED)
	art.label(Vector2(x + 116, y + 63), "T%d/%d" % [state.turn, state.turn_limit], 13, MUTED, true)
	art.draw_player_sprite(state.characters, art.target, state.slot, Vector2(x, y + 74), 2)
	art.label(Vector2(x + 36, y + 97), "P%d" % (state.slot + 1), 19, PLAYER_COLORS[state.slot], true)
	art.label(Vector2(x + 72, y + 97), "Lv%d" % state.level, 18, GOLD, true)
	art.label(Vector2(x + 126, y + 97), _xp_text(), 15, MUTED, true)
	art.label(Vector2(x, y + 127), "HP", 17, MUTED, true)
	art.label(Vector2(x + 34, y + 127), "%d / %d" % [state.hp, state.max_hp], 19, TEXT if state.hp * 3 > state.max_hp else RED, true)
	art.target.draw_rect(Rect2(x, y + 135, area.size.x, 9), LINE)
	art.target.draw_rect(Rect2(x, y + 135, round(area.size.x * state.hp / state.max_hp), 9), CYAN)
	art.target.draw_rect(Rect2(x, y + 147, area.size.x, 3), LINE)
	var growth = 1.0 if state.xp_next == 0 else float(state.xp) / state.xp_next
	art.target.draw_rect(Rect2(x, y + 147, round(area.size.x * growth), 3), GOLD)
	# Skill points: the number at the right of the HP line, the bar under the experience bar.
	var sp_text = "SP %d" % state.sp
	art.label(Vector2(right - art.font(15, true).get_string_size(sp_text).x, y + 127), sp_text, 15, SP_COLOR, true)
	art.target.draw_rect(Rect2(x, y + 152, area.size.x, 3), LINE)
	art.target.draw_rect(Rect2(x, y + 152, round(area.size.x * state.sp / state.max_sp), 3), SP_COLOR)
	# Belongings and gear in a column on the left, the eight stats as a chart on the right.
	for part in [["gold", 160, "%d" % state.gold], ["pack", 185, "×%d" % state.packs],
			[state.weapon, 210, "攻%d 射%d" % [state.atk, state.range]],
			[state.armor, 235, "防%d%s" % [state.def, " 隠密" if state.stealth else ""]]]:
		var at = Vector2(x, y + part[1])
		art.target.draw_texture_rect(art.icons[part[0]], Rect2(at, Vector2(22, 22)), false)
		art.label(at + Vector2(26, 17), part[2], 15)
	_draw_stat_chart(Vector2(right - 52, y + 212))
	if not target_info.empty() and not equip_open:
		var lines = _paragraph(Vector2(x, y + 278), target_info[0], area.size.x, 16, target_info[2], 3)
		_paragraph(Vector2(x, y + 284 + lines * 21), target_info[1], area.size.x, 15, MUTED, 3)
		_draw_dpad(area)
		return
	var note = _floor_hint(has_adjacent_trap) if state.note.empty() else state.note
	if state.hurt > 0:
		note = "被ダメージ %d  %s" % [state.hurt, state.note]
	_paragraph(Vector2(x, y + 278), note, area.size.x, 14, RED if state.hurt > 0 else MUTED, 1)
	art.target.draw_line(Vector2(x, y + 286), Vector2(right, y + 286), LINE)
	if state.order.size() > FULL_ROWS:
		var column = floor(area.size.x / 2)
		for i in range(state.order.size()):
			var slot = state.order[i]
			var player = state.players[slot]
			var color = PLAYER_COLORS[slot] if player.alive else MUTED
			var at = Vector2(x + int(i / 8) * column, y + 299 + (i % 8) * 11)
			art.label(at, "P%d" % (slot + 1), 11, color, true)
			art.label(at + Vector2(26, 0), "%dF" % player.floor if player.alive else "脱落", 11, color if player.alive else RED, true)
			if player.alive:
				art.target.draw_circle(at + Vector2(column - 10, -4), 3, CYAN if state.decided[slot] else LINE)
	for i in range(state.order.size() if state.order.size() <= FULL_ROWS else 0):
		var slot = state.order[i]
		var player = state.players[slot]
		var color = PLAYER_COLORS[slot] if player.alive else MUTED
		var row = y + 306 + i * 22
		art.draw_player_sprite(state.characters, art.target, slot, Vector2(x, row - 13), 1)
		art.label(Vector2(x + 19, row), "P%d" % (slot + 1), 15, color, true)
		art.label(Vector2(x + 42, row), art.fit_text(_standings_name(slot), 12, 70), 12, color)
		art.label(Vector2(x + 115, row), "%dF" % player.floor, 12, color, true)
		art.label(Vector2(x + 154, row), "Lv%d" % player.level if player.alive else "脱落", 12, color if player.alive else RED)
		if player.alive:
			art.target.draw_circle(Vector2(right - 8, row - 5), 5, CYAN if state.decided[slot] else LINE)
	art.target.draw_line(Vector2(x, y + 388), Vector2(right, y + 388), LINE)
	if not equip_open:
		_draw_dpad(area)


# The eight stats as a radar chart: each spoke reaches its edge at STAT_CHART_FULL, a well-grown stat.
func _draw_stat_chart(center: Vector2) -> void:
	var radius = 23.0
	var points = PoolVector2Array()
	# Plain arrays: a PoolVector2Array inside an Array is copied on every read.
	var rings = [[], [], []]
	for i in range(STAT_CHART.size()):
		var key = STAT_CHART[i][0]
		var spoke = Vector2(0, -1).rotated(TAU * i / STAT_CHART.size())
		for ring in range(rings.size()):
			rings[ring].append(center + spoke * radius * (ring + 1) / rings.size())
		art.target.draw_line(center, center + spoke * radius, LINE)
		var share = clamp(float(state[key]) / STAT_CHART_FULL, 0.06, 1.0)
		points.append(center + spoke * radius * share)
		# The name over the value, in a block pushed out along the spoke.
		var title = STAT_CHART[i][1]
		var value = "%d" % state[key]
		var font = art.font(10, true)
		var block = Vector2(max(font.get_string_size(title).x, font.get_string_size(value).x), 20)
		var middle = center + spoke * (radius + 3) + spoke * block * 0.5
		var top = middle.y - block.y * 0.5
		art.label(Vector2(middle.x - font.get_string_size(title).x / 2, top + 8).round(), title, 10,
			GOLD if state[key] >= STAT_CHART_FULL else MUTED, true)
		art.label(Vector2(middle.x - font.get_string_size(value).x / 2, top + 18).round(), value, 10, TEXT, true)
	for ring in rings:
		ring.append(ring[0])
		art.target.draw_polyline(PoolVector2Array(ring), LINE)
	var fill = CYAN
	fill.a = 0.35
	art.target.draw_colored_polygon(points, fill)
	points.append(points[0])
	art.target.draw_polyline(points, CYAN, 1.5)


func _draw_dpad(area: Rect2) -> void:
	var pitch = floor(min(58, area.size.x / 3))
	var center = Vector2(area.position.x + area.size.x / 2, area.end.y - pitch * 1.5 - 5).round()
	var size = Vector2.ONE * (pitch - 3)
	# Eight buttons in a 3 by 3 grid; the corner ones step diagonally.
	for i in range(Dungeon.NEIGHBORS.size()):
		var direction = Dungeon.NEIGHBORS[i]
		var diagonal = direction.x != 0 and direction.y != 0
		var at = center + direction * pitch
		var bounds = Rect2(at - size / 2, size)
		_touch_button(bounds, "", "", "step_%d" % i, state.hp > 0, false)
		var color = CYAN if state.hp > 0 else LINE
		if diagonal:
			# A right triangle with its corner toward the direction, as ◤ ◥ ◣ ◢.
			var corner = at + direction * 7
			art.target.draw_colored_polygon(PoolVector2Array([corner, corner - Vector2(direction.x * 16, 0),
				corner - Vector2(0, direction.y * 16)]), color)
			continue
		var side = Vector2(-direction.y, direction.x)
		var base = at - direction * 7
		art.target.draw_colored_polygon(PoolVector2Array([at + direction * 11, base + side * 11, base - side * 11]), color)


# Large buttons for the thumb; they light up only while the command would do something.
func draw_buttons(area: Rect2, selection_text: String, leave_until: int, target_count: int,
		can_open_equipment: bool, has_adjacent_trap: bool) -> void:
	var alive = state.hp > 0
	var loot_here = false
	for item in state.loot:
		loot_here = loot_here or item.pos == state.pos
	var status = "行動を選んでください" if selection_text.empty() else selection_text
	if state.decided[state.slot] and state.decided.has(false):
		status += "\n他のプレイヤー待ち"
	var gap = 10
	var size = Vector2((area.size.x - gap) * 0.5, 101)
	var top = area.end.y - size.y * 4 - gap * 3
	var skill = Catalog.SKILLS[state.skill]
	# Pointing at the skill button explains the skill in the status lines.
	if Rect2(Vector2(area.end.x - size.x, top), size).has_point(art.pointer):
		status = "%s  SP%d\n%s" % [skill.name, skill.sp, skill.desc]
	_paragraph(area.position + Vector2(0, 66), status if alive else "試合終了まで待機", area.size.x, 17, CYAN, 3)
	var asking = OS.get_ticks_msec() < leave_until
	var half = (area.size.x - 8) * 0.5
	_touch_button(Rect2(area.position, Vector2(half, 36)), "チャット", "", "chat", true, false)
	_touch_button(Rect2(area.end.x - half, area.position.y, half, 36), "本当に終了" if asking else "終了", "", "ask_leave", true, asking)
	_touch_button(Rect2(Vector2(area.position.x, top), size), "攻撃",
		"射程内 %d体" % target_count if target_count > 0 else "相手なし", "attack",
		alive and target_count > 0, target_count > 0, "Z")
	var skill_detail = "SP%d / %d" % [skill.sp, state.sp]
	if skill.get("passive", false):
		skill_detail = "幽霊 残り%dT" % state.ghost if state.get("ghost", 0) > 0 else "脱落時に自動"
	_touch_button(Rect2(Vector2(area.end.x - size.x, top), size), skill.name, skill_detail, "skill",
		alive and state.sp >= skill.sp and not skill.get("passive", false), false, "X")
	top += size.y + gap
	var specs = [
		["回収" if not has_adjacent_trap else "回収・解除", "足元の物資" if not has_adjacent_trap else "隣の罠", "command_W", alive and (loot_here or has_adjacent_trap), "W"],
		["階段", "上る", "command_D", alive and state.exit == state.pos and state.floor < state.depth, "D"],
		["回復", "パック×%d" % state.packs, "command_S", alive and state.packs > 0 and state.hp < state.max_hp, "S"],
		["端末", "パック %dG" % state.price, "command_A", alive and state.shop == state.pos, "A"],
		["装備", "持ち物%d" % state.bag.size(), "equipment", alive and can_open_equipment, "E"],
		["待機", "1ターン", "command_SPACE", alive, "Space"]]
	for i in range(specs.size()):
		var at = Vector2(area.position.x + (i % 2) * (size.x + gap), top + int(i / 2) * (size.y + gap))
		_touch_button(Rect2(at, size), specs[i][0], specs[i][1], specs[i][2], specs[i][3], i < 2 and specs[i][3], specs[i][4])


# hotkey names the keyboard key for the same command; it is shown in the corner, but not on touch screens.
func _touch_button(bounds: Rect2, title: String, detail: String, intent: String, enabled: bool, strong: bool,
		hotkey: String = "") -> void:
	var held = enabled and bounds.has_point(art.pointer)
	art.target.draw_rect(bounds, Color("#2b5063") if held else (Color("#1a3042") if enabled else DEEP))
	art.target.draw_rect(bounds, CYAN if strong or held else LINE, false, 2)
	if not hotkey.empty() and not touch:
		art.label(bounds.position + Vector2(8, 20), hotkey, 14, CYAN if enabled else DISABLED_TEXT)
	var center = bounds.position + bounds.size * 0.5
	var size = 18 if detail.empty() else 25
	var width = art.font(size).get_string_size(title).x
	# A long title takes a smaller size rather than touch the border.
	while size > 16 and width > bounds.size.x - 16:
		size -= 2
		width = art.font(size).get_string_size(title).x
	art.label(center + Vector2(-width * 0.5, 7 if detail.empty() else 2).round(), title, size, TEXT if enabled else DISABLED_TEXT)
	width = art.font(14).get_string_size(detail).x
	art.label(center + Vector2(-width * 0.5, 28).round(), detail, 14, MUTED if enabled else DISABLED_TEXT)
	if enabled:
		art.actions.append({"bounds": bounds, "intent": intent})


# Wraps text to the width and returns the number of lines drawn.
func _paragraph(at: Vector2, text: String, width: float, size: int, color: Color, max_lines: int) -> int:
	var font = art.font(size)
	var lines = [""]
	for letter in text:
		if letter == "\n":
			lines.append("")
		elif font.get_string_size(lines[-1] + letter).x > width:
			lines.append(letter.strip_edges())
		else:
			lines[-1] += letter
	for i in range(min(max_lines, lines.size())):
		art.label(at + Vector2(0, i * (size + 5)), lines[i], size, color)
	return lines.size()


func _floor_rule() -> String:
	if state.boss or state.floor == state.depth:
		return "ボス階・対人可能"
	return "隔離区画" if state.floor <= Dungeon.PRIVATE_FLOORS else "対人攻撃可能"


func _xp_text() -> String:
	return "MAX" if state.xp_next == 0 else "%d/%d" % [state.xp, state.xp_next]


func _key(letter: String) -> String:
	return "足元  " if touch else letter + "  "


func _floor_hint(has_adjacent_trap: bool) -> String:
	if state.hp <= 0:
		return ""
	if state.shop == state.pos:
		return _key("A") + "売買 パック%d G / 残り%d" % [state.price, state.stock]
	if state.exit == state.pos:
		return _key("D") + "上り階段"
	for item in state.loot:
		if item.pos == state.pos:
			return _key("W") + loot_name(item)
	if has_adjacent_trap:
		return _key("W") + "隣の罠を解除  成功率%d%%" % (Catalog.disarm_roll(state.dex) / 2)
	if state.boss:
		return "★の敵を倒すと出口が開く"
	return ""


# Draws everything that follows, and its buttons, moved by this offset.
func _shift(offset: Vector2) -> void:
	art.draw_shift = offset
	art.target.draw_set_transform(offset, 0, Vector2.ONE)


func draw_equipment(origin: Vector2) -> void:
	_shift(origin - EQUIPMENT_ORIGIN)
	art.panel(Rect2(EQUIPMENT_ORIGIN, Vector2(750, 574)))
	art.label(Vector2(64, 204), "装備", 22, CYAN)
	art.label(Vector2(126, 204), "Lv%d  EXP %s   HP %d/%d" % [state.level, _xp_text(), state.hp, state.max_hp], 17, GOLD)
	art.label(Vector2(393, 204), "所持品 %d/%d   重量 %d/%d" % [state.bag.size(), Catalog.BAG_LIMIT, state.weight, state.capacity], 17, MUTED)
	art.label(Vector2(574, 204), "視%d SP%d/%d" % [state.sight, state.sp, state.max_sp], 15, CYAN)
	art.button(Rect2(672, 176, 120, 46), "閉じる", "equipment")
	_draw_equipped(Rect2(64, 224, 352, 52), "武器", state.weapon)
	_draw_equipped(Rect2(428, 224, 352, 52), "防具", state.armor)
	var stats = [
		["STR", state.str, "近接+%d" % state.melee], ["DEX", state.dex, "射撃%d%%" % state.accuracy],
		["AGI", state.agi, "回避%.1f%%" % (Catalog.dodge_roll(state.agi) * 0.5)], ["INT", state.int, "ハック%d%%" % state.hack],
		["CON", state.con, "回復+%d" % Catalog.regen(state.con)], ["WIL", state.wil, "会心%.1f%%" % (state.critical * 0.5)],
		["LUCK", state.luck, "罠回避%.1f%%" % (Catalog.luck_roll(state.luck) * 0.5)],
		["PER", state.per, "罠発見%.1f%%" % (Catalog.notice_roll(state.per) * 0.5)]]
	for index in range(stats.size()):
		var stat = stats[index]
		var x = 64 + (index % 4) * 182
		var y = 301 + int(index / 4) * 26
		art.label(Vector2(x, y), "%s %d" % [stat[0], stat[1]], 16, CYAN, true)
		art.label(Vector2(x + 72, y), stat[2], 16)
	for i in range(Catalog.BAG_LIMIT):
		var bounds = Rect2(BAG_ROW + Vector2(0, i * BAG_ROW_STEP), Vector2(716, 60))
		art.target.draw_rect(bounds, DEEP)
		art.target.draw_rect(bounds, LINE, false)
		var at = bounds.position
		if i >= state.bag.size():
			art.label(at + Vector2(62, 36), "空き", 17, LINE)
			continue
		var id = state.bag[i]
		var item = Catalog.gear(id)
		art.target.draw_texture_rect(art.icons[id], Rect2(at + Vector2(12, 12), Vector2(36, 36)), false)
		art.label(at + Vector2(62, 25), item.name, 18)
		var allowed = state.str >= Catalog.required_str(id)
		art.label(at + Vector2(62, 49), art.fit_text(item.desc, 15, 321), 15, MUTED)
		art.label(at + Vector2(390, 49), _weight_text(id), 15, MUTED if allowed else RED)
		var x = at.x + 246
		for part in _gear_comparison(id):
			art.label(Vector2(x, at.y + 25), part[0], 16, part[1])
			x += art.font(16).get_string_size(part[0]).x + 10
		var grow = 10
		art.button(Rect2(at + Vector2(528, 11), Vector2(78, 38)).grow_individual(6, grow, 0, grow), "装備", "equip_%d" % i, false, state.hp > 0 and allowed)
		art.button(Rect2(at + Vector2(614, 11), Vector2(90, 38)).grow_individual(0, grow, 6, grow), "捨てる", "drop_%d" % i, false, state.hp > 0)
	_shift(Vector2.ZERO)


func _draw_equipped(bounds: Rect2, title: String, id: String) -> void:
	art.target.draw_rect(bounds, DEEP)
	art.target.draw_rect(bounds, CYAN, false)
	var at = bounds.position
	art.target.draw_texture_rect(art.icons[id], Rect2(at + Vector2(8, 6), Vector2(40, 40)), false)
	art.label(at + Vector2(56, 21), title, 15, MUTED)
	art.label(at + Vector2(98, 21), Catalog.gear(id).name, 17)
	var stats = "攻撃%d  射程%d" % [state.atk, state.range] if id == state.weapon else _gear_stats(id)
	art.label(at + Vector2(56, 43), stats + "   重量%d" % Catalog.weight(id), 15, MUTED)


func _weight_text(id: String) -> String:
	var required = Catalog.required_str(id)
	return "重量%d" % Catalog.weight(id) + (" 要STR%d" % required if required else "")


func _gear_stats(id: String) -> String:
	var item = Catalog.gear(id)
	if item.slot == "weapon":
		return "攻撃%d  射程%d" % [item.atk, item.range]
	var text = "防御%d" % item.def
	if item.hp > 0:
		text += "  最大HP+%d" % item.hp
	if item.stealth:
		text += "  隠密"
	return text


# Stat labels for a bag item, colored by how they compare with the equipped gear.
func _gear_comparison(id: String) -> Array:
	var item = Catalog.gear(id)
	var current = Catalog.gear(state[item.slot])
	var stats = [["攻撃", "atk"], ["射程", "range"]] if item.slot == "weapon" else [["防御", "def"], ["HP", "hp"]]
	var parts = []
	for stat in stats:
		var value = item[stat[1]]
		var equipped = current[stat[1]]
		if stat[1] == "atk":
			value += Catalog.weapon_bonus(item, state.level, state.melee)
			equipped = state.atk
		var change = value - equipped
		var text = "%s%d" % [stat[0], value]
		if stat[1] == "hp":
			if item.hp == 0 and change == 0:
				continue
			text = "HP+%d" % item.hp
		if change != 0:
			text += "(%+d)" % change
		parts.append([text, CYAN if change > 0 else (RED if change < 0 else MUTED)])
	if item.slot == "armor" and (item.stealth or current.stealth):
		parts.append(["隠密" if item.stealth else "隠密なし",
			MUTED if item.stealth == current.stealth else (CYAN if item.stealth else RED)])
	return parts


static func loot_name(item: Dictionary) -> String:
	if item.kind == "pack":
		return "回復パック ×%d" % item.amount
	if item.kind == "gear":
		return Catalog.gear(item.gear).name
	return "%d G" % item.amount


# Title, description, and color for whatever is under the pointer on the map.
# It takes the snapshot rather than reading state: main calls it from _process, before _draw_game
# has handed the newest snapshot to this renderer.
func hover_info(snapshot: Dictionary, tile: Vector2) -> Array:
	for actor in snapshot.actors:
		if actor.pos != tile or actor.get("dead", false):
			continue
		if actor.npc:
			var info = Catalog.Book.info(actor.kind)
			var text = "%03d [%s] %s%s HP%d/%d 攻%d 防%d AGI%d EXP%d" % [
				actor.kind, info.type, "★" if actor.gate else "", info.name, actor.hp, actor.max_hp,
				actor.power, actor.def, actor.agi, actor.xp]
			return [text, info.skill + "  " + info.desc, RED]
		if actor.id != snapshot.slot:
			return ["P%d %s   Lv%d   HP %d" % [actor.id + 1, art.nickname(snapshot, actor.id), actor.level, actor.hp], "%s（%s）   %s（%s）" % [
				Catalog.gear(actor.weapon).name, _gear_stats(actor.weapon),
				Catalog.gear(actor.armor).name, _gear_stats(actor.armor)], PLAYER_COLORS[actor.id]]
	for item in snapshot.loot:
		if item.pos == tile:
			if item.kind == "gear":
				return ["%s   %s" % [loot_name(item), _gear_stats(item.gear) + "  " + _weight_text(item.gear)], Catalog.gear(item.gear).desc, GOLD]
			return [loot_name(item), "HPを%d回復する。" % Catalog.pack_heal(snapshot.max_hp) if item.kind == "pack" else "販売端末で使えるお金。", GOLD]
	for trap in snapshot.traps:
		if trap.pos == tile:
			return [Catalog.TRAPS[trap.kind].name, Catalog.TRAPS[trap.kind].desc, RED]
	return []


# Truncate only the rendered label. The profile and match keep the full name.
func _standings_name(slot: int) -> String:
	if state.players[slot].cpu:
		return "CPU"
	var nickname = art.nickname(state, slot)
	return "自分" if nickname.empty() and slot == state.slot else nickname
