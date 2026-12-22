extends "res://scripts/ui_theme.gd"

const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const MatchGame = preload("res://scripts/match.gd")
const Layout = preload("res://scripts/ui_layout.gd")
const ActorAnimation = preload("res://scripts/actor_animation.gd")
const UiDraw = preload("res://scripts/ui_draw.gd")
# The chosen character on the selection screen turns on the spot: front, front left, left, and on round.
const SPIN_FACINGS = [Vector2.DOWN, Vector2(-1, 1), Vector2.LEFT, Vector2(-1, -1),
	Vector2.UP, Vector2(1, -1), Vector2.RIGHT, Vector2(1, 1)]
const SPIN_STEP_MS = 200
# The settings chosen with a slider: lowest and highest value, and the step between two values.
const SLIDERS = {"depth": [MatchGame.MIN_DEPTH, MatchGame.MAX_DEPTH, 1],
	"cpu_level": [MatchGame.CPU_MIN_LEVEL, MatchGame.CPU_MAX_LEVEL, 1],
	"turn_seconds": [MatchGame.MIN_TURN_SECONDS, MatchGame.MAX_TURN_SECONDS, MatchGame.TURN_STEP_SECONDS]}
# The handle's center stays this far inside the ends of the slider.
const SLIDER_INSET = 9

var art: UiDraw
var lobby: Dictionary
var lineup: Array
var host: bool
var player_count: int
var cpu_level: int
var local_depth: int
var turn_seconds: int
var menu_tab: String
var choosing_character: bool
# The slider being dragged and its value so far: {"key", "bounds", "value"}, or empty.
var sliding = {}
var touch: bool
var game_title: String
var preview: Dictionary
var preview_tiles = []
var preview_from: Vector2


func setup(draw_tools: UiDraw, floor_data: Dictionary, using_touch: bool, title: String) -> void:
	touch = using_touch
	game_title = title
	art = draw_tools
	preview = floor_data
	preview_from = _best_preview()


func draw_menu(mode: String, message: String, monochrome: bool, top: float) -> void:
	if top + Layout.MENU_LEFT.position.y >= 44:
		art.label(Vector2(48, 222), game_title, 22, TEXT)
	art.panel(Layout.MENU_LEFT)
	art.panel(Layout.MENU_RIGHT)
	var online = mode == "online"
	if online or (mode == "menu" and menu_tab == "solo"):
		var slot = lobby.slot if online else 0
		var id = lineup[slot]
		art.button(Rect2(659, 244, 323, 40), "", "characters", choosing_character)
		art.draw_character(art.target, id, Rect2(668, 250, 32, 32), Vector2.DOWN, ActorAnimation.Pose.IDLE)
		art.label(Vector2(702, 271), ("閉じる" if choosing_character else "キャラ選択") + "  /  " + Catalog.CHARACTERS[id][0], 17, BG if choosing_character else TEXT)
		if choosing_character:
			_draw_characters(slot, online)
		elif online:
			_draw_seats()
		else:
			_draw_preview()
	else:
		_draw_preview()
	if mode == "online":
		_draw_lobby(message)
	elif mode == "connecting":
		art.label(Vector2(75, 317), message, 24, CYAN)
		art.button(Rect2(75, 356, 190, BUTTON_HEIGHT), "接続を中止", "leave")
	else:
		art.button(Rect2(75, 264, 120, BUTTON_HEIGHT), "CPU対戦", "solo_tab", menu_tab == "solo")
		art.button(Rect2(203, 264, 126, BUTTON_HEIGHT), "オンライン", "online_tab", menu_tab == "online")
		art.button(Rect2(337, 264, 104, BUTTON_HEIGHT), "RETRO", "monochrome", monochrome)
		art.label(Vector2(75, 405), "プレイヤー名", 18, MUTED)
		if menu_tab == "solo":
			_draw_player_count(player_count, 330, true, MatchGame.MIN_PLAYERS)
			_draw_sliders(local_depth, cpu_level, turn_seconds, SOLO_DEPTH_TOP, true)
			art.button(Rect2(75, 664, 366, 54), "ビルに潜入する", "solo_start", true)
			if message.empty():
				art.label(Vector2(75, 752), "十字キーで移動  タップで攻撃  長押しで情報" if touch else "hjkl yubnで移動  Zで攻撃  WASDで道具  Eで装備", 18, MUTED)
		else:
			art.label(Vector2(75, 366), "プライベートルーム", 25)
			art.label(Vector2(75, 492), "サーバーアドレス", 18, MUTED)
			art.label(Vector2(75, 571), "招待コード", 18, MUTED)
			art.button(Rect2(75, 658, 366, 53), "ルームに参加", "join", true)
	if not message.empty() and mode != "connecting":
		art.label(Vector2(62, 764), message, 16, GOLD)


func draw_results(state: Dictionary, online: bool) -> void:
	art.label(Vector2(273, 204), "試合結果", 22)
	art.panel(Layout.RESULTS_AREA)
	var title = "引き分け" if state.winner < 0 else "%s が機密情報を奪取" % state.names[state.winner]
	var title_size = min(39, int(39 * 584 / art.font(39).get_string_size(title).x))
	art.label(Vector2(308, 283), title, title_size, CYAN)
	art.label(Vector2(309, 323), "最高到達階とレベル", 19, MUTED)
	art.target.draw_line(Vector2(307, 350), Vector2(893, 350), LINE)
	if state.players.size() > FULL_ROWS:
		# Two columns of eight: seat, name, level, highest floor, and a star for the winner.
		for player in state.players:
			var i = player.id
			var x = 308 + int(i / 8) * 296
			var y = 380 + (i % 8) * 27
			art.draw_player_sprite(state.characters, art.target, i, Vector2(x, y - 15), 1)
			art.label(Vector2(x + 20, y), "P%d" % (i + 1), 15, PLAYER_COLORS[i], true)
			var who = "あなた" if i == state.slot else art.nickname(state, i)
			if who.empty() and player.cpu:
				who = "CPU"
			art.label(Vector2(x + 58, y), art.fit_text(who, 13, 104), 13, CYAN if i == state.winner else TEXT)
			art.label(Vector2(x + 168, y), "Lv%d" % player.level, 14, MUTED, true)
			art.label(Vector2(x + 214, y), "%dF" % player.floor, 14, TEXT, true)
			if state.winner == i:
				art.label(Vector2(x + 254, y), "勝者", 14, CYAN)
	for player in state.players if state.players.size() <= FULL_ROWS else []:
		var i = player.id
		var y = 394 + i * 49
		art.draw_player_sprite(state.characters, art.target, i, Vector2(308, y - 22), 2)
		art.label(Vector2(352, y), "P%d" % (i + 1), 21, PLAYER_COLORS[i], true)
		art.label(Vector2(390, y), art.fit_text(art.nickname(state, i), 15, 244), 15, TEXT)
		art.label(Vector2(640, y), "あなた" if i == state.slot else ("CPU" if player.cpu else ""), 19, MUTED)
		art.label(Vector2(708, y), "Lv%d" % player.level, 20, MUTED, true)
		art.label(Vector2(773, y), "%dF" % player.floor, 20, TEXT, true)
		if state.winner == i:
			art.label(Vector2(848, y), "勝者", 21, CYAN)
	art.button(Rect2(308, 610, 325, 52), "ルームへ戻る" if online else "メニューへ戻る", "results_back", true)


func _draw_sliders(depth: int, level: int, seconds: int, top: float, enabled: bool) -> void:
	depth = _shown("depth", depth)
	level = _shown("cpu_level", level)
	seconds = _shown("turn_seconds", seconds)
	# Whoever may change the height types it into a field that main keeps in this place.
	_draw_slider("depth", "ビルの高さ", "%d〜%d階", "" if enabled else "%d階" % depth, depth, top, "depth_down", "depth_up", enabled)
	top += SLIDER_STEP
	_draw_slider("cpu_level", "CPU難易度", "%d〜%d", str(level), level, top,
		"cpu_level_%d" % max(MatchGame.CPU_MIN_LEVEL, level - 1), "cpu_level_%d" % min(MatchGame.CPU_MAX_LEVEL, level + 1), enabled)
	_draw_star(Vector2(428 - art.font(20).get_string_size(str(level)).x, top + 10), 8, true)
	top += SLIDER_STEP
	_draw_slider("turn_seconds", "待ち時間", "%d〜%d秒", "%d秒" % seconds, seconds, top, "turn_down", "turn_up", enabled)


# While a slider is dragged it shows the value under the pointer, which is set on release.
func _shown(key: String, value: int) -> int:
	return sliding.value if sliding.get("key", "") == key else value


# A title with the allowed range and the value, over a slider between − and ＋ for single steps.
func _draw_slider(key: String, title: String, limits: String, text: String, value: int, top: float,
		lower: String, raise: String, enabled: bool) -> void:
	var low = SLIDERS[key][0]
	var high = SLIDERS[key][1]
	art.label(Vector2(75, top + 17), title, 20, MUTED)
	art.label(Vector2(83 + art.font(20).get_string_size(title).x, top + 16), limits % [low, high], 15, MUTED)
	art.label(Vector2(441 - art.font(20).get_string_size(text).x, top + 17), text, 20, CYAN if enabled else TEXT)
	art.button(Rect2(75, top + 26, 46, 40), "−", lower, false, enabled and value > low)
	art.button(Rect2(395, top + 26, 46, 40), "＋", raise, false, enabled and value < high)
	var bounds = Rect2(129, top + 26, 258, 40)
	var left = bounds.position.x + SLIDER_INSET
	var length = bounds.size.x - SLIDER_INSET * 2
	var middle = bounds.position.y + bounds.size.y / 2
	var x = round(left + length * (value - low) / (high - low))
	art.target.draw_rect(Rect2(left, middle - 3, length, 6), LINE)
	art.target.draw_rect(Rect2(left, middle - 3, x - left, 6), CYAN if enabled else MUTED)
	var held = sliding.get("key", "") == key or (enabled and sliding.empty() and bounds.has_point(art.pointer))
	art.target.draw_rect(Rect2(x - 7, middle - 14, 14, 28), TEXT if held else (CYAN if enabled else MUTED))
	if enabled:
		art.actions.append({"bounds": bounds, "intent": "slide_" + key})


# The value a slider has with its handle at this place, the nearest one that is allowed.
static func slider_value(key: String, bounds: Rect2, x: float) -> int:
	var low = SLIDERS[key][0]
	var steps = (SLIDERS[key][1] - low) / SLIDERS[key][2]
	var share = clamp((x - bounds.position.x - SLIDER_INSET) / (bounds.size.x - SLIDER_INSET * 2), 0, 1)
	return low + int(round(share * steps)) * SLIDERS[key][2]


# A row with a title, the allowed range, and − and ＋ around the current value.
func _draw_stepper(title: String, limits: String, value: String, top: float, intent: String,
		enabled: bool, can_lower: bool, can_raise: bool) -> void:
	art.label(Vector2(75, top + 27), title, 20, MUTED)
	art.label(Vector2(80 + art.font(20).get_string_size(title).x, top + 26), limits, 15, MUTED)
	art.button(Rect2(255, top, 46, 40), "−", intent + "_down", false, enabled and can_lower)
	var font = art.font(21)
	art.target.draw_string(font, Vector2(348 - font.get_string_size(value).x * 0.5, top + 28), value, CYAN if enabled else TEXT)
	art.button(Rect2(395, top, 46, 40), "＋", intent + "_up", false, enabled and can_raise)


func _draw_player_count(count: int, top: float, enabled: bool, lowest: int) -> void:
	_draw_stepper("人数", "%d〜%d人" % [MatchGame.MIN_PLAYERS, MatchGame.MAX_PLAYERS], "%d人" % count,
		top, "count", enabled, count > max(MatchGame.MIN_PLAYERS, lowest), count < MatchGame.MAX_PLAYERS)


func _draw_star(center: Vector2, radius: float, lit: bool) -> void:
	var points = PoolVector2Array()
	for i in range(10):
		points.append(center + Vector2.UP.rotated(i * PI / 5) * radius * (1.0 if i % 2 == 0 else 0.48))
	art.target.draw_colored_polygon(points, GOLD if lit else LINE)


func _draw_lobby(message: String) -> void:
	var data = lobby
	art.label(Vector2(75, 276), "プライベートルーム", 24)
	art.label(Vector2(75, 306), "CODE  " + data.code, 19, CYAN, true)
	var is_host = host
	# Seats with a person in them cannot be removed.
	var lowest = MatchGame.MIN_PLAYERS
	for i in range(data.ready.size()):
		if data.ready[i] != null:
			lowest = i + 1
	_draw_player_count(lobby.get("count", MatchGame.DEFAULT_PLAYERS), 326, is_host, lowest)
	_draw_sliders(data.depth, data.cpu_level, data.get("turn_seconds", MatchGame.DEFAULT_TURN_SECONDS), LOBBY_DEPTH_TOP, is_host)
	art.button(Rect2(75, 620, 223, BUTTON_HEIGHT),
		"準備を取り消す" if data.ready[data.slot] else "準備完了", "ready", true)
	art.button(Rect2(310, 620, 131, BUTTON_HEIGHT), "退出", "leave")
	if message.empty():
		art.label(Vector2(75, 700), "CPU以外の全員の準備が揃うと開始します。", 17, MUTED)


# One row per seat of the room, in the right panel.
func _draw_seats() -> void:
	var data = lobby
	var is_host = host
	for i in range(lobby.get("count", MatchGame.DEFAULT_PLAYERS)):
		var y = 298 + i * 29
		art.label(Vector2(506, y + 20), "P%d" % (i + 1), 17, PLAYER_COLORS[i], true)
		if data.ready[i] != null or data.cpu[i]:
			art.draw_player_sprite(lineup, art.target, i, Vector2(550, y), 2)
		var detail = "CPU" if data.cpu[i] else "参加待ち"
		if data.ready[i] != null:
			detail = "準備完了" if data.ready[i] else "参加済み"
			if data.names[i] != "P%d" % (i + 1):
				detail = art.fit_text(data.names[i], 18, 200) + "  " + detail
		if data.slot == i:
			detail += "  /  自分"
		art.label(Vector2(590, y + 20), detail, 18, TEXT if data.slot == i else MUTED)
		# Seats without a person can be switched between waiting for a player and the CPU.
		if is_host and data.ready[i] == null:
			art.button(Rect2(952, y + 1, 118, 27), "プレイヤー", "slot_human_%d" % i, not data.cpu[i])
			art.button(Rect2(1076, y + 1, 66, 27), "CPU", "slot_cpu_%d" % i, data.cpu[i])


func _draw_characters(slot: int, online: bool) -> void:
	var locked = online and lobby.ready[slot]
	art.label(Vector2(510, 274), "準備完了" if locked else "キャラ一覧", 19, CYAN)
	art.label(Vector2(510, 303), "準備を取り消すと変更できます。" if locked else "他の参加者が選んだキャラは使用できません。CPUとは交代できます。", 16, MUTED)
	var count = lobby.get("count", MatchGame.DEFAULT_PLAYERS) if online else player_count
	for id in range(Catalog.CHARACTERS.size()):
		var owner = lineup.find(id)
		# Seats beyond the player count leave their characters free.
		if owner >= count:
			owner = -1
		var mine = owner == slot
		var taken = online and owner >= 0 and not mine and lobby.ready[owner] != null
		var at = Vector2(507 + (id % 4) * 158, 322 + (id / 4) * 109)
		art.button(Rect2(at, Vector2(151, 101)), "", "character_%d" % id, mine, not locked and not taken)
		var facing = Vector2.DOWN
		if mine:
			facing = SPIN_FACINGS[(OS.get_ticks_msec() / SPIN_STEP_MS) % SPIN_FACINGS.size()]
		var origin = at + Vector2(75, 36) - ACTOR_SIZE * 0.5
		art.target.draw_texture(art.player_sprites[id][facing][ActorAnimation.Pose.IDLE], origin)
		if owner >= 0 and (mine or taken or not online or lobby.cpu[owner]):
			art.label(at + Vector2(7, 22), "P%d" % (owner + 1) if mine or taken else "CPU", 15, BG if mine and not locked else PLAYER_COLORS[owner], true)
		var title = Catalog.CHARACTERS[id][0]
		var ink = BG if mine and not locked else (MUTED if taken else TEXT)
		art.label(at + Vector2(round((151 - art.font(18).get_string_size(title).x) / 2), 88), title, 18, ink)


func _draw_preview() -> void:
	art.label(Vector2(506, 271), "フロア例", 18, MUTED)
	art.target.draw_line(Vector2(506, 285), Vector2(982, 285), LINE)
	_draw_legend()
	if preview.empty():
		return
	art.target.draw_rect(Rect2(PREVIEW, PREVIEW_VIEW * PREVIEW_CELL), DEEP)
	for y in range(PREVIEW_VIEW.y):
		for x in range(PREVIEW_VIEW.x):
			var cell = preview_from + Vector2(x, y)
			if preview.cells.has(cell):
				art.target.draw_texture(preview_tiles[1], _preview_at(cell))
			elif _beside_floor(cell):
				art.target.draw_texture(preview_tiles[0], _preview_at(cell))
	for marker in [[preview.entry, ENTRY, "in"], [preview.exit, CYAN, "up"], [preview.shop, GOLD, "shop"]]:
		if marker[0] != null and _in_preview(marker[0]):
			art.draw_marker(art.target, _preview_at(marker[0]), ICON_SIZE * 2, marker[1], marker[2])
	for trap in preview.traps:
		_preview_icon(art.icons[trap.kind], trap.pos, ICON_SIZE * 2)
	for item in preview.loot:
		_preview_icon(art.loot_icon(item), item.pos, ICON_SIZE * 2)
	for enemy in preview.enemies:
		_preview_icon(art.enemy_sprites[enemy.kind][Vector2.DOWN][0], enemy.pos, PREVIEW_CELL)
	# The players gather around the entry, one per tile.
	var slot = 0
	for pos in Dungeon.distances(preview.cells, preview.entry, 4):
		if slot < 4 and _in_preview(pos):
			_preview_icon(art.player_sprites[lineup[slot]][Vector2.DOWN][ActorAnimation.Pose.IDLE], pos, PREVIEW_CELL)
			slot += 1


# Walls deep inside the rock are left out, as they can never be seen in a match.
func _beside_floor(cell: Vector2) -> bool:
	for step in Dungeon.NEIGHBORS:
		if preview.cells.has(cell + step):
			return true
	return false


# The part of the floor with the entry that shows the most: a thing counts as much as eight floor tiles.
func _best_preview() -> Vector2:
	var points = [preview.exit, preview.shop]
	for list in [preview.traps, preview.loot, preview.enemies]:
		for thing in list:
			points.append(thing.pos)
	var best = Vector2.ZERO
	var most = -1
	for y in range(Dungeon.HEIGHT - int(PREVIEW_VIEW.y) + 1):
		for x in range(Dungeon.WIDTH - int(PREVIEW_VIEW.x) + 1):
			var area = Rect2(x, y, PREVIEW_VIEW.x, PREVIEW_VIEW.y)
			if not area.has_point(preview.entry):
				continue
			var count = 0
			for point in points:
				if point != null and area.has_point(point):
					count += 8
			for cell in preview.cells:
				if area.has_point(cell):
					count += 1
			if count > most:
				most = count
				best = area.position
	return best


func _in_preview(pos: Vector2) -> bool:
	return Rect2(preview_from, PREVIEW_VIEW).has_point(pos)


func _preview_at(pos: Vector2) -> Vector2:
	return PREVIEW + (pos - preview_from) * PREVIEW_CELL


func _preview_icon(texture: Texture, pos: Vector2, size: int) -> void:
	if not _in_preview(pos):
		return
	var inset = (Vector2(PREVIEW_CELL - size, PREVIEW_CELL - size) / 2).round()
	art.target.draw_texture_rect(texture, Rect2(_preview_at(pos) + inset, Vector2(size, size)), false)


# Every icon except the enemies: players, map markers, supplies and traps below the map, gear beside it.
func _draw_legend() -> void:
	for slot in range(4):
		var at = Vector2(506 + slot * 119, 660)
		art.draw_player_sprite(lineup, art.target, slot, at, 2)
		art.label(at + Vector2(35, 20), "P%d" % (slot + 1), 16, PLAYER_COLORS[slot], true)
	var markers = [["in", ENTRY, "入口"], ["up", CYAN, "上り階段"],
		["gate", CYAN, "機密保管庫"], ["shop", GOLD, "販売端末"]]
	for i in range(markers.size()):
		var at = Vector2(506 + i * 119, 690)
		art.draw_marker(art.target, at, LEGEND_CELL, markers[i][1], markers[i][0])
		art.label(at + Vector2(35, 20), markers[i][2], 16)
	_legend_icon(Vector2(508, 719), "pack", "回復パック")
	_legend_icon(Vector2(627, 719), "gold", "G（お金）")
	_legend_icon(Vector2(746, 719), "hole", Catalog.TRAPS.hole.name)
	_legend_icon(Vector2(865, 719), "mine", Catalog.TRAPS.mine.name)
	var traps = ["shock","net","warp","pit"]
	for i in range(traps.size()):
		var kind = traps[i]
		_legend_icon(Vector2(508 + i * 119, 746), kind, Catalog.TRAPS[kind].name)
	var y = 271
	for group in [["武器", Catalog.WEAPONS], ["防具", Catalog.ARMORS]]:
		art.label(Vector2(998, y), group[0], 17, MUTED)
		for i in range(group[1].size()):
			_legend_icon(Vector2(998, y + 7 + i * 28), group[1][i], Catalog.gear(group[1][i]).name)
		y += 256


func _legend_icon(at: Vector2, id: String, title: String) -> void:
	art.target.draw_texture_rect(art.icons[id], Rect2(at, Vector2(ICON_SIZE, ICON_SIZE) * 2), false)
	art.label(at + Vector2(33, 18), title, 16)
