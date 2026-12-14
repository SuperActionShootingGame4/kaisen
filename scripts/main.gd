extends Control

const Dungeon = preload("res://scripts/dungeon.gd")
const MatchGame = preload("res://scripts/match.gd")
const Session = preload("res://scripts/session.gd")
const Catalog = preload("res://scripts/catalog.gd")
const PixelArt = preload("res://scripts/pixel_art.gd")
const JP_FONT = preload("res://assets/NotoSansCJKjp-UI.otf")
const JP_FALLBACK = preload("res://assets/MisakiGothic.ttf")
const MONO_FONT = preload("res://assets/DejaVuSansMono.ttf")

const BG = Color("#091220")
const PANEL = Color("#111e30")
const DEEP = Color("#0c1727")
const LINE = Color("#294057")
const TEXT = Color("#e4eef8")
const MUTED = Color("#a9bed2")
const CYAN = Color("#60e8d6")
const GOLD = Color("#ffc978")
const RED = Color("#ff7588")
const WALL_VISIBLE = Color("#c7cdd4")
const WALL_EXPLORED = Color("#77818e")
const ENTRY = Color("#568a9e")
# Base and detail colors for each tile: visible wall and floor, then explored wall and floor.
const TILE_COLORS = [
	[WALL_VISIBLE, Color("#969faa")],
	[Color("#163145"), Color("#244b5d")],
	[WALL_EXPLORED, Color("#54606d")],
	[Color("#102232"), Color("#173145")]
]
const PLAYER_COLORS = [Color("#ff6161"), Color("#8eaaff"), Color("#6fdc6f"), Color("#ffe45c")]
const PLAYER_SPRITE_SIZE = 14
const PLAYER_FACINGS = [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT]
# Sprite sheet rows, shared by all four facing columns.
enum Pose { IDLE, STEP_A, STEP_B, WINDUP, STRIKE, FOLLOW_THROUGH, BREATHE, TIRED, PANT, HIT }
const PLAYER_ATTACK_SECONDS = 0.34
const WALK_MOTION_SECONDS = 0.28
const ATTACK_MOTION_SECONDS = 0.24
const ICON_SIZE = 12
const FLASH_SECONDS = 0.16
const BLAST_SECONDS = 0.45
const DAMAGE_SECONDS = 0.7
const LEVEL_UP_SECONDS = 0.9

const BOARD = Vector2(48, 174)
const CELL = 44
# The board shows this many tiles at once and scrolls with the player across the larger floor.
const VIEW = Vector2(17, 13)
const PREVIEW = Vector2(506, 296)
const PREVIEW_CELL = 14
# The example shows this part of the floor, chosen to include the entry and as much else as possible.
const PREVIEW_VIEW = Vector2(33, 25)
const LEGEND_CELL = 28
const CARD_X = 824
const CARD_W = 328
const BUTTON_HEIGHT = 46
const SOLO_DEPTH_TOP = 428
const LOBBY_DEPTH_TOP = 474
const MAX_CANDIDATES = 10
# Phones use a landscape layout of their own: the map fills the height, with a column on each side.
const TOUCH_GAME = Vector2(1016, 572)
const TOUCH_MENU = Vector2(1136, 572)
const TOUCH_VIEW = Vector2(13, 13)
const MENU_AREA = Rect2(48, 238, 1104, 536)
const RESULTS_AREA = Rect2(273, 218, 654, 483)
const LONG_PRESS_MS = 350
const LEAVE_CONFIRM_MS = 3000
const NOWHERE = Vector2(-9999, -9999)
const BAG_ROW = Vector2(64, 340)
const BAG_ROW_STEP = 66

var session
var state = {}
var choosing_character = false
var menu_tab = "solo"
var local_depth = MatchGame.MIN_DEPTH
var cpu_level = MatchGame.CPU_DEFAULT_LEVEL
var actions = []
var candidates = []
var walkable = {}
var walk_route = []
var walk_blocked = false
var selection_text = ""
var received_at = 0
var pointer = Vector2(-1, -1)
var chat_panel: Panel
var chat_field: LineEdit
var chat_count: Label
var log_rows = []
var name_field
var address_field
var code_field
var depth_field
var player_name_font: DynamicFont
var board_view
var board = BOARD
var view = VIEW
var touch = false
var touch_base = Vector2.ZERO
var screen = Vector2(1200, 880)
var safe = Vector2.ZERO
var pressed_at = 0
var touch_info = []
var leave_until = 0
var draw_shift = Vector2.ZERO
var camera = Vector2.ZERO
var tilemap
var overlay
var fonts = {}
var player_sprites = []
var enemy_sprites = {}
var icons = {}
var equip_open = false
var preview = {}
var preview_tiles = []
var preview_from = Vector2.ZERO
var _server_only = false


func _ready() -> void:
	session = Session.new()
	session.name = "Session"
	add_child(session)
	for arg in OS.get_cmdline_args():
		if arg.begins_with("--relay-server"):
			_run_server(arg)
			return
	session.load_profile()
	session.connect("chat_received", self, "_chat_received")
	session.connect("changed", self, "_session_changed")
	session.connect("snapshot_received", self, "_snapshot")
	session.connect("decisions_received", self, "_decisions")
	touch = OS.has_feature("mobile") or "--touch" in OS.get_cmdline_args()
	if touch:
		view = TOUCH_VIEW
		anchor_right = 0
		anchor_bottom = 0
		get_tree().set_quit_on_go_back(false)
	JP_FONT.override_oversampling = 2.0
	MONO_FONT.override_oversampling = 2.0
	var rng = RandomNumberGenerator.new()
	rng.randomize()
	# The second shared floor has an even number, so the example includes a shop.
	preview = Dungeon.generate(rng, Dungeon.PRIVATE_FLOORS + 2)
	preview_from = _best_preview()
	player_name_font = _font(13).duplicate()
	player_name_font.outline_size = 2
	player_name_font.outline_color = BG
	_load_player_sprites()
	for kind in Catalog.ENEMIES:
		enemy_sprites[kind] = PixelArt.enemy_frames(kind)
	for id in PixelArt.ICONS:
		icons[id] = PixelArt.icon(id)
	_create_map()
	_create_chat()
	# The preview shows the visible wall and floor tiles.
	for id in range(2):
		preview_tiles.append(_tile_texture(id, PREVIEW_CELL))
	name_field = _field(Rect2(205, 377, 236, 42), session.player_name, Session.NAME_LIMIT)
	name_field.connect("text_changed", session, "set_player_name")
	name_field.add_font_override("font", _font(14))
	name_field.placeholder_text = "省略可・最大%d文字" % Session.NAME_LIMIT
	address_field = _field(Rect2(75, 506, 308, 42), "127.0.0.1:24636", 72)
	code_field = _field(Rect2(75, 584, 308, 42), "", 16)
	depth_field = _field(Rect2(143, SOLO_DEPTH_TOP + 34, 83, BUTTON_HEIGHT), str(local_depth), 3)
	depth_field.align = LineEdit.ALIGN_CENTER
	depth_field.connect("text_entered", self, "_depth_entered")
	_sync_fields()
	OS.set_window_title("地下回線 | DEEP RELAY")


func _run_server(arg: String) -> void:
	_server_only = true
	var settings = arg.get_slice("=", 1).split(",", true, 1)
	var port = int(settings[0]) if not settings[0].empty() else Session.DEFAULT_PORT
	var code = settings[1] if settings.size() > 1 else ""
	if port < 1 or port > 65535:
		printerr("Invalid UDP port")
		get_tree().quit(1)
		return
	var error = session.host_server(port, code)
	if error != OK:
		printerr("Cannot start UDP server: ", error)
		get_tree().quit(1)


func _process(_delta: float) -> void:
	if _server_only:
		return
	if touch:
		_layout_touch()
	else:
		pointer = get_local_mouse_position()
	_scroll_board()
	update()
	overlay.update()


# Fits the current screen into the window: the safe area counts the notch on either side.
func _layout_touch() -> void:
	var playing = not state.empty() and not state.finished
	var base = TOUCH_GAME if playing else TOUCH_MENU
	if base != touch_base:
		touch_base = base
		get_tree().set_screen_stretch(SceneTree.STRETCH_MODE_2D, SceneTree.STRETCH_ASPECT_EXPAND, base)
	screen = get_viewport().get_visible_rect().size
	var unit = screen.x / max(1, OS.window_size.x)
	var area = OS.get_window_safe_area()
	safe = Vector2(area.position.x, max(0, OS.window_size.x - area.end.x)) * unit if area.size.x > 0 else Vector2.ZERO
	if playing:
		rect_position = Vector2.ZERO
		rect_size = screen
		var size = view * CELL
		board = Vector2(safe.x + (screen.x - safe.x - safe.y - size.x) * 0.5, (screen.y - size.y) * 0.5).round()
		board_view.rect_position = board
		board_view.rect_size = size
		overlay.position = -board
	else:
		# Without a size the engine skips drawing once the top left corner is off the screen.
		rect_size = Vector2(1200, 880)
		var content = MENU_AREA if state.empty() else RESULTS_AREA
		rect_position = ((screen - content.size) * 0.5 - content.position).round()
		# Keep the field that is being edited above the on-screen keyboard.
		var keyboard = OS.get_virtual_keyboard_height() * unit
		var field = get_focus_owner()
		if keyboard > 0 and field is LineEdit:
			rect_position.y = min(rect_position.y, screen.y - keyboard - 12 - field.rect_position.y - field.rect_size.y)
	# A finger only points at something while it is down.
	pointer = get_local_mouse_position() if Input.is_mouse_button_pressed(BUTTON_LEFT) else NOWHERE
	if pressed_at > 0 and OS.get_ticks_msec() - pressed_at >= LONG_PRESS_MS and playing:
		touch_info = _hover_info(_mouse_tile())


# Draws everything that follows, and its buttons, moved by this offset.
func _shift(offset: Vector2) -> void:
	draw_shift = offset
	draw_set_transform(offset, 0, Vector2.ONE)


func _field(bounds: Rect2, initial: String, limit: int, parent: Control = null) -> LineEdit:
	var field = LineEdit.new()
	field.text = initial
	field.max_length = limit
	field.add_font_override("font", _font(18, true))
	field.add_color_override("font_color", TEXT)
	field.add_color_override("cursor_color", CYAN)
	for theme_name in ["normal", "focus"]:
		var border = StyleBoxFlat.new()
		border.bg_color = DEEP
		border.set_border_width_all(1)
		border.border_color = CYAN if theme_name == "focus" else LINE
		border.content_margin_left = 12
		border.content_margin_right = 12
		field.add_stylebox_override(theme_name, border)
	# The default minimum width would stretch the depth field over its "+" button.
	field.add_constant_override("minimum_spaces", 0)
	(parent if parent != null else self).add_child(field)
	field.rect_position = bounds.position
	field.rect_size = bounds.size
	return field


func _create_chat() -> void:
	chat_panel = Panel.new()
	chat_panel.rect_size = Vector2(560, 104)
	var style = StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = CYAN
	style.set_border_width_all(1)
	chat_panel.add_stylebox_override("panel", style)
	add_child(chat_panel)
	chat_panel.hide()
	var heading = Label.new()
	heading.text = "全員にチャット"
	heading.add_font_override("font", _font(17))
	heading.rect_position = Vector2(14, 9)
	chat_panel.add_child(heading)
	chat_count = Label.new()
	chat_count.add_font_override("font", _font(17))
	chat_count.rect_position = Vector2(439, 9)
	chat_panel.add_child(chat_count)
	chat_field = _field(Rect2(12, 44, 364, 46), "", Session.CHAT_LIMIT, chat_panel)
	chat_field.add_font_override("font", _font(19))
	chat_field.placeholder_text = "メッセージを入力"
	chat_field.connect("text_changed", self, "_update_chat_count")
	chat_field.connect("text_entered", self, "_submit_chat")
	for i in range(2):
		var button = Button.new()
		button.text = "送信" if i == 0 else "閉じる"
		button.add_font_override("font", _font(18))
		button.focus_mode = Control.FOCUS_NONE
		button.rect_position = Vector2(385 + i * 86, 44)
		button.rect_size = Vector2(78, 46)
		button.connect("pressed", self, "_submit_chat" if i == 0 else "_close_chat")
		chat_panel.add_child(button)


func _update_chat_count(text: String) -> void:
	chat_count.text = "%d / %d文字" % [text.length(), Session.CHAT_LIMIT]


func _open_chat() -> void:
	pressed_at = 0
	_update_chat_count(chat_field.text)
	chat_panel.rect_position = board + Vector2((view.x * CELL - chat_panel.rect_size.x) / 2, 12)
	chat_panel.show()
	chat_field.grab_focus()
	if touch:
		OS.show_virtual_keyboard(chat_field.text)


func _close_chat() -> void:
	if not chat_panel.visible:
		return
	chat_field.release_focus()
	chat_field.clear()
	chat_panel.hide()
	if touch:
		OS.hide_virtual_keyboard()


func _submit_chat(_value: String = "") -> void:
	var text = chat_field.text.strip_edges()
	if not chat_panel.visible or text.empty():
		return
	session.send_chat(state.number, text)
	_close_chat()


func _chat_received(number: int, line: Dictionary) -> void:
	if not state.empty() and state.number == number and not state.finished:
		MatchGame.append_log(state.log, line)
		_wrap_log()


func _font(size: int, mono: bool = false) -> DynamicFont:
	var key = size * 2 + int(mono)
	if not fonts.has(key):
		var font = DynamicFont.new()
		font.font_data = MONO_FONT if mono else JP_FONT
		if not mono:
			font.add_fallback(JP_FALLBACK)
		font.size = size
		font.use_filter = true
		fonts[key] = font
	return fonts[key]


func _label(at: Vector2, value: String, size: int = 18, color: Color = TEXT, mono: bool = false) -> void:
	draw_string(_font(size, mono), at, value, color)


func _button(bounds: Rect2, value: String, intent: String, strong: bool = false, enabled: bool = true) -> void:
	var area = Rect2(bounds.position + draw_shift, bounds.size)
	var hovered = enabled and area.has_point(pointer)
	var fill = CYAN if strong and enabled else (Color("#1a3042") if hovered else DEEP)
	if strong and hovered:
		fill = Color("#a0ffed")
	draw_rect(bounds, fill)
	draw_rect(bounds, CYAN if hovered or (strong and enabled) else LINE, false)
	var font = _font(20)
	var baseline = (bounds.size.y - font.get_height()) * 0.5 + font.get_ascent()
	draw_string(font, bounds.position + Vector2(13, round(baseline)), value,
		BG if strong and enabled else (TEXT if enabled else MUTED))
	if enabled:
		actions.append({"bounds": area, "intent": intent})


func _panel(bounds: Rect2) -> void:
	draw_rect(bounds, PANEL)
	draw_rect(bounds, LINE, false)


func _draw() -> void:
	if _server_only or session == null:
		return
	actions.clear()
	if touch:
		draw_rect(Rect2(-rect_position, screen), BG)
		if state.empty():
			_draw_menu()
		elif state.finished:
			_draw_results()
		else:
			_draw_touch_game()
		return
	draw_rect(Rect2(0, 0, 1200, 880), BG)
	draw_rect(Rect2(0, 0, 1200, 83), DEEP)
	draw_line(Vector2(0, 83), Vector2(1200, 83), LINE)
	draw_rect(Rect2(48, 32, 7, 27), CYAN)
	_label(Vector2(68, 55), "DEEP RELAY", 28, TEXT, true)
	_label(Vector2(282, 54), "地下回線", 21, MUTED)
	if state.empty():
		_draw_menu()
	elif state.finished:
		_draw_results()
	else:
		_draw_game()


func _draw_menu() -> void:
	_label(Vector2(52, 156), "最深部へ、誰よりも先に。", 40)
	_label(Vector2(55, 193), "ランダム生成ダンジョンを駆け抜ける、4人の個人戦。", 22, MUTED)
	_panel(Rect2(48, 238, 420, 536))
	_panel(Rect2(490, 238, 662, 536))
	var online = session.mode == "online"
	if online or (session.mode == "menu" and menu_tab == "solo"):
		var slot = session.lobby.slot if online else 0
		var id = _menu_characters()[slot]
		_button(Rect2(659, 244, 323, 40), "", "characters", choosing_character)
		_draw_character(self, id, Rect2(668, 250, 28, 28), Vector2.DOWN, Pose.IDLE)
		_label(Vector2(702, 271), ("閉じる" if choosing_character else "キャラ選択") + "  /  " + Catalog.CHARACTERS[id][0], 17, BG if choosing_character else TEXT)
		if choosing_character:
			_draw_characters(slot, online)
		else:
			_draw_preview()
	else:
		_draw_preview()
	if session.mode == "online":
		_draw_lobby()
	elif session.mode == "connecting":
		_label(Vector2(75, 317), session.message, 24, CYAN)
		_button(Rect2(75, 356, 190, BUTTON_HEIGHT), "接続を中止", "leave")
	else:
		_button(Rect2(75, 264, 165, BUTTON_HEIGHT), "CPU対戦", "solo_tab", menu_tab == "solo")
		_button(Rect2(251, 264, 190, BUTTON_HEIGHT), "オンライン", "online_tab", menu_tab == "online")
		_label(Vector2(75, 405), "プレイヤー名", 18, MUTED)
		if menu_tab == "solo":
			_label(Vector2(75, 366), "あなた ＋ CPU 3人", 25)
			_depth_selector(local_depth, SOLO_DEPTH_TOP, true)
			_draw_cpu_levels(cpu_level, 543, true)
			_button(Rect2(75, 622, 366, 54), "ダンジョンに入る", "solo_start", true)
			_label(Vector2(75, 721), "タップで移動・攻撃  長押しで情報" if touch else "マウスで移動・攻撃  WASDで道具  Eで装備", 18, MUTED)
		else:
			_label(Vector2(75, 366), "プライベートルーム", 25)
			_label(Vector2(75, 492), "サーバーアドレス", 18, MUTED)
			_label(Vector2(75, 571), "招待コード", 18, MUTED)
			_button(Rect2(75, 658, 366, 53), "ルームに参加", "join", true)
	if not session.message.empty() and session.mode != "connecting":
		if touch:
			_label(Vector2(62, 764), session.message, 16, GOLD)
		else:
			_label(Vector2(52, 825), session.message, 19, GOLD)


func _depth_selector(depth: int, top: float, enabled: bool) -> void:
	_label(Vector2(75, top + 17), "ダンジョンの深さ", 20, MUTED)
	_button(Rect2(75, top + 34, 54, BUTTON_HEIGHT), "−", "depth_down", false, enabled)
	if not enabled:
		_label(Vector2(151, top + 65), str(depth), 23, CYAN, true)
	_button(Rect2(240, top + 34, 54, BUTTON_HEIGHT), "＋", "depth_up", false, enabled)
	_label(Vector2(310, top + 63), "8〜255階", 17, MUTED)


func _draw_cpu_levels(current: int, top: float, enabled: bool) -> void:
	_label(Vector2(75, top), "CPU難易度", 20, MUTED)
	_label(Vector2(310, top), "%d / %d" % [current, MatchGame.CPU_MAX_LEVEL], 17, MUTED)
	if touch:
		# Sixteen separate stars are too small for a finger, so two buttons step through them.
		_button(Rect2(75, top + 12, 54, BUTTON_HEIGHT), "−",
			"cpu_level_%d" % max(MatchGame.CPU_MIN_LEVEL, current - 1), false, enabled)
		_button(Rect2(387, top + 12, 54, BUTTON_HEIGHT), "＋",
			"cpu_level_%d" % min(MatchGame.CPU_MAX_LEVEL, current + 1), false, enabled)
		for i in range(MatchGame.CPU_MAX_LEVEL):
			_draw_star(Vector2(144 + i * 15.2, top + 36), 7, i < current)
		return
	for level in range(MatchGame.CPU_MIN_LEVEL, MatchGame.CPU_MAX_LEVEL + 1):
		var x = 75 + (level - MatchGame.CPU_MIN_LEVEL) * 23
		_button(Rect2(x, top + 12, 21, BUTTON_HEIGHT), "", "cpu_level_%d" % level, false, enabled)
		_draw_star(Vector2(x + 10.5, top + 36), 9, level <= current)


func _draw_star(center: Vector2, radius: float, lit: bool) -> void:
	var points = PoolVector2Array()
	for i in range(10):
		points.append(center + Vector2.UP.rotated(i * PI / 5) * radius * (1.0 if i % 2 == 0 else 0.48))
	draw_colored_polygon(points, GOLD if lit else LINE)


func _draw_lobby() -> void:
	var data = session.lobby
	_label(Vector2(75, 276), "プライベートルーム", 24)
	_label(Vector2(75, 306), "CODE  " + data.code, 19, CYAN, true)
	var is_host = _is_lobby_host()
	for i in range(4):
		var y = 344 + i * 35
		_label(Vector2(75, y), "P%d" % (i + 1), 17, PLAYER_COLORS[i], true)
		if data.ready[i] != null or data.cpu[i]:
			_draw_player_sprite(self, i, Vector2(210 if data.cpu[i] else 407, y - 23), 2)
		var detail = "CPU" if data.cpu[i] else "参加待ち"
		if data.ready[i] != null:
			detail = "準備完了" if data.ready[i] else "参加済み"
			if data.names[i] != "P%d" % (i + 1):
				detail = _fit_text(data.names[i], 18, 143) + "  " + detail
		if data.slot == i:
			detail += "  /  自分"
		_label(Vector2(113, y), detail, 18, MUTED)
		# Seats without a person can be switched between waiting for a player and the CPU.
		if is_host and data.ready[i] == null:
			_button(Rect2(239, y - 22, 128, 31), "プレイヤー", "slot_human_%d" % i, not data.cpu[i])
			_button(Rect2(375, y - 22, 66, 31), "CPU", "slot_cpu_%d" % i, data.cpu[i])
	_depth_selector(data.depth, LOBBY_DEPTH_TOP, is_host)
	_draw_cpu_levels(data.cpu_level, 587, is_host)
	_button(Rect2(75, 665, 223, BUTTON_HEIGHT),
		"準備を取り消す" if data.ready[data.slot] else "準備完了", "ready", true)
	_button(Rect2(310, 665, 131, BUTTON_HEIGHT), "退出", "leave")
	_label(Vector2(75, 742), "CPU以外の全員の準備が揃うと開始します。", 17, MUTED)


func _menu_characters() -> Array:
	return session.lobby.characters if session.mode == "online" else session.characters


func _draw_characters(slot: int, online: bool) -> void:
	var lineup = _menu_characters()
	var locked = online and session.lobby.ready[slot]
	_label(Vector2(510, 274), "準備完了" if locked else "キャラ一覧", 19, CYAN)
	_label(Vector2(510, 303), "準備を取り消すと変更できます。" if locked else "他の参加者が選んだキャラは使用できません。CPUとは交代できます。", 16, MUTED)
	for id in range(Catalog.CHARACTERS.size()):
		var owner = lineup.find(id)
		var mine = owner == slot
		var taken = online and owner >= 0 and not mine and session.lobby.ready[owner] != null
		var at = Vector2(507 + (id % 4) * 158, 322 + (id / 4) * 109)
		_button(Rect2(at, Vector2(151, 101)), "", "character_%d" % id, mine, not locked and not taken)
		_draw_character(self, id, Rect2(at + Vector2(47, 7), Vector2(56, 56)), Vector2.DOWN, Pose.IDLE)
		if owner >= 0 and (mine or taken or not online or session.lobby.cpu[owner]):
			_label(at + Vector2(7, 22), "P%d" % (owner + 1) if mine or taken else "CPU", 15, BG if mine and not locked else PLAYER_COLORS[owner], true)
		var title = Catalog.CHARACTERS[id][0]
		var ink = BG if mine and not locked else (MUTED if taken else TEXT)
		_label(at + Vector2(round((151 - _font(18).get_string_size(title).x) / 2), 88), title, 18, ink)


func _draw_preview() -> void:
	_label(Vector2(506, 271), "ダンジョン例", 18, MUTED)
	draw_line(Vector2(506, 285), Vector2(982, 285), LINE)
	_draw_legend()
	if preview.empty():
		return
	for y in range(PREVIEW_VIEW.y):
		for x in range(PREVIEW_VIEW.x):
			var offset = Vector2(x, y)
			draw_texture(preview_tiles[1 if preview.cells.has(preview_from + offset) else 0], PREVIEW + offset * PREVIEW_CELL)
	for marker in [[preview.entry, ENTRY, "in"], [preview.exit, CYAN, "down"], [preview.shop, GOLD, "shop"]]:
		if marker[0] != null and _in_preview(marker[0]):
			_draw_marker(self, _preview_at(marker[0]), PREVIEW_CELL, marker[1], marker[2])
	for trap in preview.traps:
		_preview_icon(icons[trap.kind], trap.pos, ICON_SIZE)
	for item in preview.loot:
		_preview_icon(_loot_icon(item), item.pos, ICON_SIZE)
	for enemy in preview.enemies:
		_preview_icon(enemy_sprites[enemy.kind][0], enemy.pos, PLAYER_SPRITE_SIZE)
	# The players gather around the entry, one per tile.
	var slot = 0
	for pos in Dungeon.distances(preview.cells, preview.entry, 4):
		if slot < 4 and _in_preview(pos):
			_draw_player_sprite(self, slot, _preview_at(pos), 1)
			slot += 1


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
	var inset = Vector2(PREVIEW_CELL - size, PREVIEW_CELL - size) / 2
	draw_texture_rect(texture, Rect2(_preview_at(pos) + inset, Vector2(size, size)), false)


# Every icon except the enemies: players, map markers, supplies and traps below the map, gear beside it.
func _draw_legend() -> void:
	for slot in range(4):
		var at = Vector2(506 + slot * 119, 652)
		_draw_player_sprite(self, slot, at, 2)
		_label(at + Vector2(35, 20), "P%d" % (slot + 1), 16, PLAYER_COLORS[slot], true)
	var markers = [["in", ENTRY, "入口"], ["down", CYAN, "下り階段"],
		["gate", CYAN, "脱出ゲート"], ["shop", GOLD, "販売端末"]]
	for i in range(markers.size()):
		var at = Vector2(506 + i * 119, 682)
		_draw_marker(self, at, LEGEND_CELL, markers[i][1], markers[i][0])
		_label(at + Vector2(35, 20), markers[i][2], 16)
	_legend_icon(Vector2(508, 714), "pack", "回復パック")
	_legend_icon(Vector2(627, 714), "gold", "G（お金）")
	for i in range(Catalog.TRAPS.size()):
		var kind = Catalog.TRAPS.keys()[i]
		_legend_icon(Vector2(508 + i * 119, 744), kind, Catalog.TRAPS[kind].name)
	var y = 271
	for group in [["武器", Catalog.WEAPONS], ["防具", Catalog.ARMORS]]:
		_label(Vector2(998, y), group[0], 17, MUTED)
		for i in range(group[1].size()):
			_legend_icon(Vector2(998, y + 7 + i * 28), group[1][i], Catalog.gear(group[1][i]).name)
		y += 256


func _legend_icon(at: Vector2, id: String, title: String) -> void:
	draw_texture_rect(icons[id], Rect2(at, Vector2(ICON_SIZE, ICON_SIZE) * 2), false)
	_label(at + Vector2(33, 18), title, 16)


# A through F run clockwise from the top. G is the middle bar.
const DIGIT_MASKS = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
const TIMER_WIDTH = 92
var timer_segments = _make_timer_segments()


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


static func _timer_digits(milliseconds: int) -> String:
	# Keep 00.01 lit until the actual deadline.
	return "%04d" % int((max(0, milliseconds) + 9) / 10)


func _draw_timer(top_right: Vector2, scale: float, milliseconds: int, tint: Color) -> void:
	var digits = _timer_digits(milliseconds)
	var origin = (top_right - Vector2(TIMER_WIDTH * scale, 0)).round()
	for i in range(4):
		var x = i * 22 + (8 if i >= 2 else 0)
		draw_set_transform(origin + Vector2(x * scale, 0), 0, Vector2.ONE * scale)
		var mask = DIGIT_MASKS[int(digits[i])]
		for segment in range(7):
			draw_colored_polygon(timer_segments[segment], tint if mask & (1 << segment) else LINE)
		if i == 1:
			draw_rect(Rect2(23, 28, 4, 4), tint)
	draw_set_transform(draw_shift, 0, Vector2.ONE)


func _draw_game() -> void:
	_button(Rect2(990, 19, 162, 46), "C  チャット", "chat")
	_label(Vector2(48, 128), "B%02dF" % state.floor, 34, TEXT, true)
	_label(Vector2(175, 125), "最深 B%02dF" % state.depth, 19, MUTED)
	var remaining = _milliseconds_left()
	var fraction = min(1.0, float(remaining) / MatchGame.TURN_MS)
	var timer_color = GOLD if fraction < 0.25 else CYAN
	_label(Vector2(319, 125), _floor_rule(), 17, RED if state.floor == state.depth else MUTED)
	_label(Vector2(475, 125), "TURN %d/%d" % [state.turn, state.turn_limit], 17, MUTED, true)
	_draw_timer(Vector2(796, 99), 1.0, remaining, timer_color)
	draw_rect(Rect2(48, 144, 748, 4), LINE)
	draw_rect(Rect2(48, 144, 748 * fraction, 4), timer_color)
	draw_rect(Rect2(BOARD - Vector2(1, 1), Vector2(750, 574)), LINE)
	draw_rect(Rect2(BOARD, Vector2(748, 572)), DEEP)
	_draw_status()
	_draw_controls()
	_draw_standings()
	if equip_open:
		_draw_equipment()
	var info = [] if equip_open else _hover_info(_mouse_tile())
	if not info.empty():
		_label(Vector2(48, 794), info[0], 20, info[2])
		_label(Vector2(48, 830), info[1], 18, MUTED)
	elif equip_open:
		_label(Vector2(48, 794), "装備の変更と破棄は1ターン使う   ／   EかEscでマップに戻る", 20, MUTED)
		_label(Vector2(48, 830), "この画面を開いている間も試合は進みます。", 18, GOLD)
	else:
		_label(Vector2(48, 794), "床をクリックで自動移動   ／   Spaceで停止   ／   Eで装備画面", 20, MUTED)
		_label(Vector2(48, 830), "階段・ゲート", 17, CYAN)
		_label(Vector2(187, 830), "物資・販売端末", 17, GOLD)
		_label(Vector2(340, 830), "敵・物資・見つけた罠はカーソルで詳細を表示", 17, MUTED)
	if session.mode == "solo":
		_button(Rect2(990, 796, 162, BUTTON_HEIGHT), "メニューに戻る", "leave")
	if not candidates.empty():
		_draw_candidates()


func _draw_touch_game() -> void:
	draw_rect(Rect2(board - Vector2(1, 1), view * CELL + Vector2(2, 2)), DEEP)
	draw_rect(Rect2(board - Vector2(1, 1), view * CELL + Vector2(2, 2)), LINE, false)
	_draw_touch_status(Rect2(safe.x + 10, board.y, board.x - safe.x - 22, view.y * CELL))
	if equip_open:
		# Covers the map and the buttons, but not the health on the left.
		_shift(Vector2(screen.x - safe.y - 756, (screen.y - 574) * 0.5).round() - BOARD + Vector2(1, 1))
		_draw_equipment()
		_shift(Vector2.ZERO)
		return
	var left = board.x + view.x * CELL + 12
	_draw_touch_buttons(Rect2(left, board.y, screen.x - safe.y - left - 10, view.y * CELL))
	if not candidates.empty():
		_draw_candidates()


func _draw_touch_status(area: Rect2) -> void:
	var x = area.position.x
	var y = area.position.y
	var right = area.end.x
	var remaining = _milliseconds_left()
	var fraction = min(1.0, float(remaining) / MatchGame.TURN_MS)
	var timer_color = GOLD if fraction < 0.25 else CYAN
	_label(Vector2(x, y + 30), "B%02dF" % state.floor, 29, TEXT, true)
	_label(Vector2(x + 72, y + 30), "/B%02dF" % state.depth, 14, MUTED, true)
	_draw_timer(Vector2(right, y + 7), clamp((area.size.x - 125) / TIMER_WIDTH, 0.5, 0.75), remaining, timer_color)
	draw_rect(Rect2(x, y + 39, area.size.x, 5), LINE)
	draw_rect(Rect2(x, y + 39, area.size.x * fraction, 5), timer_color)
	_label(Vector2(x, y + 63), _floor_rule(), 14, RED if state.floor == state.depth else MUTED)
	_label(Vector2(x + 116, y + 63), "T%d/%d" % [state.turn, state.turn_limit], 13, MUTED, true)
	_draw_player_sprite(self, state.slot, Vector2(x, y + 74), 2)
	_label(Vector2(x + 36, y + 97), "P%d" % (state.slot + 1), 19, PLAYER_COLORS[state.slot], true)
	_label(Vector2(x + 72, y + 97), "Lv%d" % state.level, 18, GOLD, true)
	_label(Vector2(x + 126, y + 97), _xp_text(), 15, MUTED, true)
	_label(Vector2(x, y + 127), "HP", 17, MUTED, true)
	_label(Vector2(x + 34, y + 127), "%d / %d" % [state.hp, state.max_hp], 19, TEXT if state.hp * 3 > state.max_hp else RED, true)
	draw_rect(Rect2(x, y + 135, area.size.x, 9), LINE)
	draw_rect(Rect2(x, y + 135, round(area.size.x * state.hp / state.max_hp), 9), CYAN)
	draw_rect(Rect2(x, y + 147, area.size.x, 3), LINE)
	var growth = 1.0 if state.xp_next == 0 else float(state.xp) / state.xp_next
	draw_rect(Rect2(x, y + 147, round(area.size.x * growth), 3), GOLD)
	for part in [["gold", 0, 160, "%d" % state.gold], ["pack", 100, 160, "×%d" % state.packs],
			[state.weapon, 0, 188, "攻%d 射%d" % [state.atk, state.range]],
			[state.armor, 100, 188, "防%d%s" % [state.def, " 隠密" if state.stealth else ""]]]:
		var at = Vector2(x + part[1], y + part[2])
		draw_texture_rect(icons[part[0]], Rect2(at, Vector2(24, 24)), false)
		_label(at + Vector2(29, 18), part[3], 16)
	var note = _floor_hint() if state.note.empty() else state.note
	if state.hurt > 0:
		note = "被ダメージ %d  %s" % [state.hurt, state.note]
	_paragraph(Vector2(x, y + 236), note, area.size.x, 15, RED if state.hurt > 0 else MUTED, 2)
	draw_line(Vector2(x, y + 268), Vector2(right, y + 268), LINE)
	for i in range(state.order.size()):
		var slot = state.order[i]
		var player = state.players[slot]
		var color = PLAYER_COLORS[slot] if player.alive else MUTED
		var row = y + 290 + i * 27
		_draw_player_sprite(self, slot, Vector2(x, row - 13), 1)
		_label(Vector2(x + 19, row), "P%d" % (slot + 1), 15, color, true)
		_label(Vector2(x + 42, row), _fit_text(_standings_name(slot), 12, 70), 12, color)
		_label(Vector2(x + 115, row), "B%02dF" % player.floor, 12, color, true)
		_label(Vector2(x + 154, row), "Lv%d" % player.level if player.alive else "脱落", 12, color if player.alive else RED)
		if player.alive:
			draw_circle(Vector2(right - 8, row - 5), 5, CYAN if state.decided[slot] else LINE)
	draw_line(Vector2(x, y + 388), Vector2(right, y + 388), LINE)
	if touch_info.empty():
		_paragraph(Vector2(x, y + 412), "タップで移動・攻撃\n長押しで敵や物資の情報", area.size.x, 15, MUTED, 4)
	else:
		var lines = _paragraph(Vector2(x, y + 412), touch_info[0], area.size.x, 16, touch_info[2], 4)
		_paragraph(Vector2(x, y + 418 + lines * 21), touch_info[1], area.size.x, 15, MUTED, 4)


# Large buttons for the thumb; they light up only while the command would do something.
func _draw_touch_buttons(area: Rect2) -> void:
	var alive = state.hp > 0
	var loot_here = false
	for item in state.loot:
		loot_here = loot_here or item.pos == state.pos
	var status = "行動を選んでください" if selection_text.empty() else selection_text
	if state.decided[state.slot] and state.decided.has(false):
		status += "\n他のプレイヤー待ち"
	_paragraph(area.position + Vector2(0, 66), status if alive else "試合終了まで待機", area.size.x, 17, CYAN, 3)
	var asking = OS.get_ticks_msec() < leave_until
	var half = (area.size.x - 8) * 0.5
	_touch_button(Rect2(area.position, Vector2(half, 36)), "チャット", "", "chat", true, false)
	_touch_button(Rect2(area.end.x - half, area.position.y, half, 36), "本当に終了" if asking else "終了", "", "ask_leave", true, asking)
	var gap = 10
	var size = Vector2((area.size.x - gap) * 0.5, 138)
	var specs = [
		["回収", "足元の物資", "command_W", alive and loot_here],
		["階段", "下りる", "command_D", alive and state.exit == state.pos and state.floor < state.depth],
		["回復", "パック×%d" % state.packs, "command_S", alive and state.packs > 0 and state.hp < state.max_hp],
		["購入", "パック 8G", "command_A", alive and state.shop == state.pos and state.stock > 0 and state.gold >= 8],
		["装備", "持ち物%d" % state.bag.size(), "equipment", alive and candidates.empty()],
		["待機", "1ターン", "command_SPACE", alive]]
	var top = area.end.y - size.y * 3 - gap * 2
	for i in range(specs.size()):
		var at = Vector2(area.position.x + (i % 2) * (size.x + gap), top + int(i / 2) * (size.y + gap))
		_touch_button(Rect2(at, size), specs[i][0], specs[i][1], specs[i][2], specs[i][3], i < 2 and specs[i][3])


func _touch_button(bounds: Rect2, title: String, detail: String, intent: String, enabled: bool, strong: bool) -> void:
	var held = enabled and bounds.has_point(pointer)
	draw_rect(bounds, Color("#2b5063") if held else (Color("#1a3042") if enabled else DEEP))
	draw_rect(bounds, CYAN if strong or held else LINE, false, 2)
	var center = bounds.position + bounds.size * 0.5
	var size = 18 if detail.empty() else 25
	var width = _font(size).get_string_size(title).x
	_label(center + Vector2(-width * 0.5, 7 if detail.empty() else 2).round(), title, size, TEXT if enabled else Color("#4d6379"))
	width = _font(14).get_string_size(detail).x
	_label(center + Vector2(-width * 0.5, 28).round(), detail, 14, MUTED if enabled else Color("#4d6379"))
	if enabled:
		actions.append({"bounds": bounds, "intent": intent})


# Wraps text to the width and returns the number of lines drawn.
func _paragraph(at: Vector2, text: String, width: float, size: int, color: Color, max_lines: int) -> int:
	var font = _font(size)
	var lines = [""]
	for letter in text:
		if letter == "\n":
			lines.append("")
		elif font.get_string_size(lines[-1] + letter).x > width:
			lines.append(letter.strip_edges())
		else:
			lines[-1] += letter
	for i in range(min(max_lines, lines.size())):
		_label(at + Vector2(0, i * (size + 5)), lines[i], size, color)
	return lines.size()


func _floor_rule() -> String:
	if state.floor == state.depth:
		return "ボス階・対人可能"
	return "隔離区画" if state.floor <= Dungeon.PRIVATE_FLOORS else "対人攻撃可能"


func _draw_status() -> void:
	_panel(Rect2(CARD_X, 101, CARD_W, 202))
	var x = CARD_X + 19
	_draw_player_sprite(self, state.slot, Vector2(x, 108), 2)
	_label(Vector2(x + 38, 131), "P%d" % (state.slot + 1), 22, PLAYER_COLORS[state.slot], true)
	_label(Vector2(x + 74, 131), _fit_text(_standings_name(state.slot), 16, 98) if state.hp > 0 else "脱落", 16, TEXT if state.hp > 0 else RED)
	_label(Vector2(x + 177, 131), "Lv%d" % state.level, 20, GOLD, true)
	_label(Vector2(x + 233, 131), _xp_text(), 16, MUTED, true)
	_label(Vector2(x, 163), "HP", 18, MUTED, true)
	_label(Vector2(x + 192, 163), "%02d / %02d" % [state.hp, state.max_hp], 18, TEXT, true)
	if state.max_hp <= 20:
		var pip = 290.0 / state.max_hp
		for i in range(state.max_hp):
			draw_rect(Rect2(x + round(i * pip), 170, round(pip) - 5, 7), CYAN if i < state.hp else LINE)
	else:
		draw_rect(Rect2(x, 170, 286, 7), LINE)
		draw_rect(Rect2(x, 170, round(286.0 * state.hp / state.max_hp), 7), CYAN)
	draw_rect(Rect2(x, 181, 286, 3), LINE)
	var growth = 1.0 if state.xp_next == 0 else float(state.xp) / state.xp_next
	draw_rect(Rect2(x, 181, round(286 * growth), 3), GOLD)
	_label(Vector2(x, 206), "%d G" % state.gold, 21, GOLD, true)
	_label(Vector2(x + 116, 206), "回復パック ×%d" % state.packs, 18)
	draw_texture_rect(icons[state.weapon], Rect2(x, 216, 24, 24), false)
	_label(Vector2(x + 30, 234), "攻撃%d 射程%d" % [state.atk, state.range], 17)
	draw_texture_rect(icons[state.armor], Rect2(x + 148, 216, 24, 24), false)
	_label(Vector2(x + 178, 234), "防御%d%s" % [state.def, " 隠密" if state.stealth else ""], 17)
	if state.hurt > 0:
		_label(Vector2(x, 264), "被ダメージ %d" % state.hurt, 18, RED)
		_label(Vector2(x, 290), _fit_text(state.note, 17, 290), 17, MUTED)
	else:
		var note = _floor_hint() if state.note.empty() else state.note
		_paragraph(Vector2(x, 264), note, 290, 17, MUTED, 2)


func _xp_text() -> String:
	return "MAX" if state.xp_next == 0 else "%d/%d" % [state.xp, state.xp_next]


func _key(letter: String) -> String:
	return "足元  " if touch else letter + "  "


func _floor_hint() -> String:
	if state.hp <= 0:
		return ""
	if state.shop == state.pos:
		return _key("A") + "回復パック 8 G  /  残り %d" % state.stock
	if state.exit == state.pos:
		return _key("D") + "下り階段"
	for item in state.loot:
		if item.pos == state.pos:
			return _key("W") + _loot_name(item)
	if state.boss:
		return "ボスを倒すとゲートに入れる"
	return ""


func _draw_controls() -> void:
	_panel(Rect2(CARD_X, 316, CARD_W, 241))
	var x = CARD_X + 19
	var decided = state.decided[state.slot]
	_label(Vector2(x, 348), "決定済み・他のプレイヤー待ち" if decided and state.decided.has(false) else "選択中", 17, MUTED)
	var status = "行動を選んでください" if selection_text.empty() else selection_text
	_label(Vector2(x, 381), status if state.hp > 0 else "試合終了まで待機", 25, CYAN)
	draw_line(Vector2(x, 397), Vector2(1133, 397), LINE)
	var hints = [["W", "回収"], ["A", "購入"], ["S", "回復"], ["D", "階段"]]
	for i in range(hints.size()):
		var at = Vector2(x + (i % 2) * 148, 413 + int(i / 2) * 42)
		draw_rect(Rect2(at, Vector2(34, 29)), DEEP)
		draw_rect(Rect2(at, Vector2(34, 29)), LINE, false)
		_label(at + Vector2(10, 21), hints[i][0], 19, CYAN, true)
		_label(at + Vector2(45, 21), hints[i][1], 20)
	_label(Vector2(x, 533), "SPACE", 19, CYAN, true)
	_label(Vector2(x + 72, 533), "待機", 20)
	var toggle = Rect2(x + 148, 512, 142, 29)
	var enabled = state.hp > 0 and candidates.empty()
	var chip = Rect2(toggle.position, Vector2(34, 29))
	draw_rect(chip, Color("#1a3042") if equip_open else DEEP)
	draw_rect(chip, CYAN if equip_open or (enabled and toggle.has_point(pointer)) else LINE, false)
	_label(chip.position + Vector2(10, 21), "E", 19, CYAN, true)
	_label(chip.position + Vector2(45, 21), "閉じる" if equip_open else "装備", 20)
	if enabled:
		actions.append({"bounds": toggle, "intent": "equipment"})


func _draw_equipment() -> void:
	_panel(Rect2(BOARD - Vector2(1, 1), Vector2(750, 574)))
	_label(Vector2(64, 204), "装備", 22, CYAN)
	_label(Vector2(130, 204), "Lv%d  EXP %s   レベル補正 攻撃+%d 最大HP+%d" % [state.level, _xp_text(),
		Catalog.level_atk(state.level), Catalog.level_hp(state.level)], 17, GOLD)
	_button(Rect2(672, 176, 120, 46) if touch else Rect2(672, 182, 108, 34), "閉じる", "equipment")
	_draw_equipped(Rect2(64, 224, 352, 76), "武器", state.weapon)
	_draw_equipped(Rect2(428, 224, 352, 76), "防具", state.armor)
	_label(Vector2(64, 328), "所持品  %d / %d" % [state.bag.size(), Catalog.BAG_LIMIT], 18, MUTED)
	for i in range(Catalog.BAG_LIMIT):
		var bounds = Rect2(BAG_ROW + Vector2(0, i * BAG_ROW_STEP), Vector2(716, 60))
		draw_rect(bounds, DEEP)
		draw_rect(bounds, LINE, false)
		var at = bounds.position
		if i >= state.bag.size():
			_label(at + Vector2(62, 36), "空き", 17, LINE)
			continue
		var id = state.bag[i]
		var item = Catalog.gear(id)
		draw_texture_rect(icons[id], Rect2(at + Vector2(12, 12), Vector2(36, 36)), false)
		_label(at + Vector2(62, 25), item.name, 18)
		_label(at + Vector2(62, 49), item.desc, 15, MUTED)
		var x = at.x + 246
		for part in _gear_comparison(id):
			_label(Vector2(x, at.y + 25), part[0], 16, part[1])
			x += _font(16).get_string_size(part[0]).x + 10
		var grow = 10 if touch else 0
		_button(Rect2(at + Vector2(528, 11), Vector2(78, 38)).grow_individual(6 if touch else 0, grow, 0, grow), "装備", "equip_%d" % i, false, state.hp > 0)
		_button(Rect2(at + Vector2(614, 11), Vector2(90, 38)).grow_individual(0, grow, 6 if touch else 0, grow), "捨てる", "drop_%d" % i, false, state.hp > 0)


func _draw_equipped(bounds: Rect2, title: String, id: String) -> void:
	draw_rect(bounds, DEEP)
	draw_rect(bounds, CYAN, false)
	var at = bounds.position
	draw_texture_rect(icons[id], Rect2(at + Vector2(12, 14), Vector2(48, 48)), false)
	_label(at + Vector2(74, 31), title, 15, MUTED)
	_label(at + Vector2(114, 31), Catalog.gear(id).name, 19)
	_label(at + Vector2(74, 59), _gear_stats(id), 17, MUTED)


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
		var change = item[stat[1]] - current[stat[1]]
		var text = "%s%d" % [stat[0], item[stat[1]]]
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


func _loot_name(item: Dictionary) -> String:
	if item.kind == "pack":
		return "回復パック ×%d" % item.amount
	if item.kind == "gear":
		return Catalog.gear(item.gear).name
	return "%d G" % item.amount


# Title, description, and color for whatever is under the pointer on the map.
func _hover_info(tile: Vector2) -> Array:
	for actor in state.actors:
		if actor.pos != tile or actor.get("dead", false):
			continue
		if actor.npc:
			var info = Catalog.ENEMIES[actor.kind]
			var text = "%s   HP %d/%d   攻撃%d   防御%d" % [info.name, actor.hp, actor.max_hp, actor.power, actor.def]
			text += "   EXP%d" % actor.xp
			return [text + ("   次は停止" if actor.resting else ""), info.desc, RED]
		if actor.id != state.slot:
			return ["P%d %s   Lv%d   HP %d" % [actor.id + 1, _nickname(actor.id), actor.level, actor.hp], "%s（%s）   %s（%s）" % [
				Catalog.gear(actor.weapon).name, _gear_stats(actor.weapon),
				Catalog.gear(actor.armor).name, _gear_stats(actor.armor)], PLAYER_COLORS[actor.id]]
	for item in state.loot:
		if item.pos == tile:
			if item.kind == "gear":
				return ["%s   %s" % [_loot_name(item), _gear_stats(item.gear)], Catalog.gear(item.gear).desc, GOLD]
			return [_loot_name(item), "HPを%d回復する。" % Catalog.pack_heal(state.max_hp) if item.kind == "pack" else "販売端末で使えるお金。", GOLD]
	for trap in state.traps:
		if trap.pos == tile:
			return [Catalog.TRAPS[trap.kind].name, Catalog.TRAPS[trap.kind].desc, RED]
	return []


# Truncate only the rendered label. The profile and match keep the full name.
func _fit_text(value: String, size: int, width: float) -> String:
	var font = _font(size)
	if font.get_string_size(value).x <= width:
		return value
	var end = value.length() - 1
	while end > 0 and font.get_string_size(value.left(end) + "…").x > width:
		end -= 1
	return value.left(end) + "…"


func _nickname(slot: int) -> String:
	return "" if state.names[slot] == "P%d" % (slot + 1) else state.names[slot]


func _standings_name(slot: int) -> String:
	if state.players[slot].cpu:
		return "CPU"
	var nickname = _nickname(slot)
	return "自分" if nickname.empty() and slot == state.slot else nickname


func _draw_standings() -> void:
	_panel(Rect2(CARD_X, 570, CARD_W, 176))
	var x = CARD_X + 19
	_label(Vector2(x, 601), "行動順", 20, MUTED)
	var has_cpu = false
	for player in state.players:
		has_cpu = has_cpu or player.cpu
	if has_cpu:
		_label(Vector2(x + 100, 600), "CPU", 17, MUTED, true)
		for i in range(state.cpu_level):
			_draw_star(Vector2(x + 147 + (i % 8) * 18, 586 + int(i / 8) * 16), 7, true)
	for i in range(state.order.size()):
		var slot = state.order[i]
		var player = state.players[slot]
		var color = PLAYER_COLORS[slot] if player.alive else MUTED
		var y = 629 + i * 29
		_label(Vector2(x, y), "%d" % (i + 1), 17, MUTED, true)
		_draw_player_sprite(self, slot, Vector2(x + 30, y - 12), 1)
		_label(Vector2(x + 52, y), "P%d" % (slot + 1), 18, color, true)
		_label(Vector2(x + 81, y), _fit_text(_standings_name(slot), 15, 91), 15, color)
		_label(Vector2(x + 177, y), "B%02dF" % player.floor, 18, color, true)
		if player.alive:
			_label(Vector2(x + 239, y), "Lv%d" % player.level, 18, color, true)
			# Filled once the player has decided on this turn's action.
			draw_circle(Vector2(x + 298, y - 6), 5, CYAN if state.decided[slot] else LINE)
		else:
			_label(Vector2(x + 239, y), "脱落", 18, RED)


func _draw_candidates() -> void:
	var bounds = _candidate_bounds()
	_panel(bounds)
	_label(bounds.position + Vector2(15, 31), "対象を選択", 20, CYAN)
	for i in range(candidates.size()):
		var step = 50 if touch else 39
		var row = bounds.position + Vector2(14, 45 + step * i)
		_button(Rect2(row, Vector2(bounds.size.x - 28, step - 4)), _fit_text(candidates[i].label, 20, bounds.size.x - 54), "candidate_%d" % i)


func _candidate_bounds() -> Rect2:
	if touch:
		var size = Vector2(360, 55 + candidates.size() * 50)
		return Rect2((board + (view * CELL - size) * 0.5).round(), size)
	return Rect2(CARD_X, 316, CARD_W, 65 + candidates.size() * 39)


func _draw_results() -> void:
	_label(Vector2(52, 160), "試合結果", 38)
	_panel(Rect2(273, 218, 654, 483))
	var title = "引き分け" if state.winner < 0 else "%s が脱出" % state.names[state.winner]
	var title_size = min(39, int(39 * 584 / _font(39).get_string_size(title).x))
	_label(Vector2(308, 283), title, title_size, CYAN)
	_label(Vector2(309, 323), "最深到達階とレベル", 19, MUTED)
	draw_line(Vector2(307, 350), Vector2(893, 350), LINE)
	for player in state.players:
		var i = player.id
		var y = 394 + i * 49
		_draw_player_sprite(self, i, Vector2(308, y - 22), 2)
		_label(Vector2(352, y), "P%d" % (i + 1), 21, PLAYER_COLORS[i], true)
		_label(Vector2(390, y), _fit_text(_nickname(i), 15, 244), 15, TEXT)
		_label(Vector2(640, y), "あなた" if i == state.slot else ("CPU" if player.cpu else ""), 19, MUTED)
		_label(Vector2(708, y), "Lv%d" % player.level, 20, MUTED, true)
		_label(Vector2(773, y), "B%02dF" % player.floor, 20, TEXT, true)
		if state.winner == i:
			_label(Vector2(848, y), "勝者", 21, CYAN)
	_button(Rect2(308, 610, 325, 52), "ルームへ戻る" if session.mode == "online" else "メニューへ戻る", "results_back", true)


func _load_player_sprites() -> void:
	for character in Catalog.CHARACTERS:
		var path = "res://assets/players/%s.png" % character[1]
		var texture: Texture
		if ResourceLoader.exists(path, "Texture"):
			texture = load(path)
			texture.flags = 0
		else:
			# The command-line launcher also supports a checkout before editor import.
			var image = Image.new()
			if image.load(path) != OK:
				push_error("Could not load player sprite: " + path)
			else:
				texture = ImageTexture.new()
				texture.create_from_image(image, 0)
		player_sprites.append(texture)


func _draw_player_sprite(canvas: CanvasItem, slot: int, position: Vector2, scale: int,
		facing: Vector2 = Vector2.DOWN, frame: int = 0) -> void:
	var size = PLAYER_SPRITE_SIZE * scale
	var bounds = Rect2(position, Vector2(size, size))
	var lineup = state.characters if not state.empty() else _menu_characters()
	_draw_character(canvas, lineup[slot], bounds, facing, frame)


func _draw_character(canvas: CanvasItem, id: int, bounds: Rect2, facing: Vector2, frame: int) -> void:
	var texture = player_sprites[id]
	if texture != null:
		var column = PLAYER_FACINGS.find(facing)
		var source = Rect2(Vector2(column, frame) * PLAYER_SPRITE_SIZE,
			Vector2(PLAYER_SPRITE_SIZE, PLAYER_SPRITE_SIZE))
		canvas.draw_texture_rect_region(texture, bounds, source)
	else:
		canvas.draw_rect(bounds, MUTED, false)


func _create_map() -> void:
	board_view = Control.new()
	board_view.rect_position = board
	board_view.rect_size = view * CELL
	board_view.rect_clip_content = true
	board_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board_view)
	tilemap = TileMap.new()
	tilemap.cell_size = Vector2(CELL, CELL)
	tilemap.tile_set = TileSet.new()
	for id in range(TILE_COLORS.size()):
		var texture = _tile_texture(id, CELL)
		tilemap.tile_set.create_tile(id)
		tilemap.tile_set.tile_set_texture(id, texture)
		tilemap.tile_set.tile_set_region(id, Rect2(0, 0, CELL, CELL))
	board_view.add_child(tilemap)
	overlay = Node2D.new()
	overlay.connect("draw", self, "_draw_board")
	# Everything on the overlay is drawn in window coordinates.
	overlay.position = -board
	board_view.add_child(overlay)
	tilemap.hide()
	overlay.hide()


func _tile_texture(id: int, size: int) -> ImageTexture:
	var colors = TILE_COLORS[id]
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color("#0d1b2b"))
	image.fill_rect(Rect2(1, 1, size - 2, size - 2), colors[0])
	var inset = 4 if size > LEGEND_CELL else 3
	var line = 2 if size > LEGEND_CELL else 1
	if id % 2 == 0:
		image.fill_rect(Rect2(inset, inset, size - inset * 2, line), colors[1])
		image.fill_rect(Rect2(inset, size - inset - line, size - inset * 2, line), colors[1])
	else:
		image.fill_rect(Rect2(inset, inset, line * 2, line), colors[1])
		image.fill_rect(Rect2(size - inset - line * 2, size - inset - line, line * 2, line), colors[1])
	var texture = ImageTexture.new()
	texture.create_from_image(image, 0)
	return texture


func _draw_board() -> void:
	if state.empty() or state.finished:
		return
	if state.entry != null:
		_draw_marker(overlay, _tile_origin(state.entry), CELL, ENTRY, "in")
	if state.exit != null:
		_draw_marker(overlay, _tile_origin(state.exit), CELL, CYAN if state.visible.has(state.exit) else Color("#437a7c"),
			"gate" if state.floor == state.depth else "down")
	if state.shop != null:
		_draw_marker(overlay, _tile_origin(state.shop), CELL, GOLD, "shop")
	for trap in state.traps:
		var tint = Color.white if state.visible.has(trap.pos) else Color(0.55, 0.6, 0.68)
		overlay.draw_texture_rect(icons[trap.kind], Rect2(_tile_origin(trap.pos) + Vector2(4, 4),
			Vector2(ICON_SIZE, ICON_SIZE) * 3), false, tint)
	_draw_loot()
	var tile = _mouse_tile()
	var attack = []
	if state.hp > 0 and candidates.empty():
		attack = _attack_options(tile)
		if not walk_route.empty():
			_draw_walk_route(walk_route, GOLD if walk_blocked else CYAN)
		elif attack.empty() and _points_to_floor(tile):
			_draw_walk_route(_plan_route(tile), Color(0.38, 0.91, 0.84, 0.64))
	var elapsed = _turn_elapsed()
	for actor in state.actors:
		if actor.npc:
			_draw_enemy(actor, elapsed)
	var sprites = {}
	for actor in state.actors:
		if not actor.npc:
			sprites[actor.id] = _draw_player(actor, elapsed)
	var target_player = -1
	if not attack.empty():
		for actor in state.actors:
			if not actor.npc and actor.pos == tile:
				target_player = actor.id
		if target_player == -1:
			overlay.draw_rect(_actor_hitbox(tile).grow(2), RED, false, 2)
	_draw_log()
	var occupied = sprites.values()
	for id in sprites:
		var label = _name_bounds(sprites[id], state.names[id], occupied)
		occupied.append(label)
		if id == target_player:
			overlay.draw_line(Vector2(label.position.x, label.end.y), label.end, RED, 2)
		overlay.draw_string(player_name_font, label.position + Vector2(2, 13), state.names[id], PLAYER_COLORS[id])
	for actor in state.actors:
		_draw_hits(actor, elapsed)


# Cache wrapped lines when a turn or a chat message arrives.
func _wrap_log() -> void:
	log_rows.clear()
	var font = _font(15)
	var width = min(480, view.x * CELL - 24)
	for entry in state.log:
		var tint = PLAYER_COLORS[entry.slot] if entry.slot >= 0 else TEXT
		var row = ""
		for ch in entry.text:
			if font.get_string_size(row + ch).x > width:
				log_rows.append([row, tint])
				row = ""
			row += ch
		log_rows.append([row, tint])
	while log_rows.size() > MatchGame.LOG_LINES:
		log_rows.pop_front()


func _draw_log() -> void:
	var font = _font(15)
	var at = board + Vector2(12, view.y * CELL - 8 - log_rows.size() * 21)
	for row in log_rows:
		var width = font.get_string_size(row[0]).x
		overlay.draw_rect(Rect2(at - Vector2(6, 0), Vector2(width + 12, 21)), Color(DEEP.r, DEEP.g, DEEP.b, 0.76))
		overlay.draw_string(font, at + Vector2(0, 16), row[0], row[1])
		at.y += 21


# Supplies are drawn before the actors, so whoever stands on them covers them.
func _draw_loot() -> void:
	var piles = {}
	for item in state.loot:
		if not piles.has(item.pos):
			piles[item.pos] = []
		piles[item.pos].append(item)
	for tile in piles:
		var pile = piles[tile]
		if pile.size() == 1:
			_draw_icon(pile[0], _tile_origin(tile) + Vector2(10, 10), 2)
			continue
		for i in range(min(3, pile.size())):
			_draw_icon(pile[i], _tile_origin(tile) + Vector2(3 + i * 13, 31), 1)


func _loot_icon(item: Dictionary) -> Texture:
	return icons[item.gear if item.kind == "gear" else item.kind]


func _draw_icon(item: Dictionary, at: Vector2, scale: int) -> void:
	overlay.draw_texture_rect(_loot_icon(item), Rect2(at, Vector2(ICON_SIZE, ICON_SIZE) * scale), false)


func _draw_walk_route(route: Array, tint: Color) -> void:
	if route.empty():
		return
	var offset = Vector2(CELL, CELL) * 0.5
	var start = _tile_origin(state.pos) + offset
	for tile in route:
		var finish = _tile_origin(tile) + offset
		var step = (finish - start).normalized()
		var tip = finish - step * 6
		var wing = Vector2(-step.y, step.x) * 6
		overlay.draw_line(start, tip, DEEP, 5)
		overlay.draw_line(start, tip, tint, 2)
		overlay.draw_line(tip, tip - step * 7 + wing, tint, 2)
		overlay.draw_line(tip, tip - step * 7 - wing, tint, 2)
		start = finish
	var target = Rect2(_tile_origin(route.back()) + Vector2(3, 3), Vector2(CELL - 6, CELL - 6))
	overlay.draw_rect(target, tint, false, 1.5)


func _draw_marker(canvas: CanvasItem, origin: Vector2, size: int, color: Color, kind: String) -> void:
	var width = ICON_SIZE * int(size / ICON_SIZE)
	var at = origin + Vector2.ONE * ((size - width) / 2)
	var tint = Color.white
	if (kind == "gate" or kind == "down") and color != CYAN:
		tint = Color(0.46, 0.52, 0.56)
	canvas.draw_texture_rect(icons[kind], Rect2(at, Vector2.ONE * width), false, tint)
	if size == CELL:
		for actor in state.actors:
			if not actor.npc and _tile_origin(actor.pos) == origin:
				return
		canvas.draw_rect(Rect2(origin + Vector2(3, 3), Vector2(38, 38)), color, false, 1.5)


func _draw_enemy(actor: Dictionary, elapsed: float) -> void:
	var center = _tile_origin(actor.pos) + Vector2(22, 22)
	if actor.dead:
		if elapsed < BLAST_SECONDS:
			var progress = elapsed / BLAST_SECONDS
			overlay.draw_circle(center, 6 + 14 * progress, Color(1.0, 0.79, 0.47, 0.8 * (1.0 - progress)))
			for i in range(8):
				var ray = Vector2.RIGHT.rotated(i * PI / 4)
				overlay.draw_line(center + ray * (6 + 12 * progress), center + ray * (10 + 14 * progress), RED, 2)
		return
	var scale = 3 if actor.kind == "heavy" else 2
	var size = enemy_sprites[actor.kind][0].get_width() * scale
	var frame = 0
	var attacking = actor.motion == MatchGame.MOTION_ATTACK and elapsed < ATTACK_MOTION_SECONDS
	if actor.pos != actor.from and state.visible.has(actor.from) and elapsed < WALK_MOTION_SECONDS:
		center += ((actor.from - actor.pos) * CELL * (1.0 - elapsed / WALK_MOTION_SECONDS)).round()
	elif attacking and actor.kind != "turret" and actor.kind != Catalog.BOSS:
		center += (actor.facing * sin(elapsed / ATTACK_MOTION_SECONDS * PI) * 8).round()
	if attacking:
		frame = 1
	if actor.hurt > 0 and elapsed < FLASH_SECONDS:
		frame = 2
	overlay.draw_circle(center, size * 0.5, Color(1.0, 0.46, 0.53, 0.16))
	var tint = Color(0.62, 0.66, 0.74) if actor.resting and frame == 0 else Color.white
	overlay.draw_texture_rect(enemy_sprites[actor.kind][frame],
		Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), false, tint)
	if attacking and (actor.kind == "turret" or actor.kind == Catalog.BOSS):
		_draw_beam(center, _tile_origin(actor.strike) + Vector2(22, 22), RED)
	if actor.hp < actor.max_hp or actor.kind == Catalog.BOSS:
		var bar = Rect2(_tile_origin(actor.pos) + Vector2(6, 39), Vector2(32, 3))
		overlay.draw_rect(bar, DEEP)
		overlay.draw_rect(Rect2(bar.position, Vector2(32.0 * actor.hp / actor.max_hp, 3)), RED)


func _draw_beam(from: Vector2, to: Vector2, tint: Color) -> void:
	overlay.draw_line(from, to, tint, 5)
	overlay.draw_line(from, to, TEXT, 2)
	overlay.draw_circle(to, 6, tint)


func _draw_hits(actor: Dictionary, elapsed: float) -> void:
	if not actor.npc and actor.leveled and elapsed < LEVEL_UP_SECONDS:
		var top = _tile_origin(actor.pos) + Vector2(-8, -16 - 12.0 * elapsed / LEVEL_UP_SECONDS)
		overlay.draw_string(_font(14, true), top + Vector2(1, 1), "LEVEL UP", BG)
		overlay.draw_string(_font(14, true), top, "LEVEL UP", CYAN)
	if actor.hurt <= 0 or elapsed >= DAMAGE_SECONDS:
		return
	var rise = 14.0 * elapsed / DAMAGE_SECONDS
	var at = _tile_origin(actor.pos) + Vector2(25, (16 if actor.npc else 25) - rise)
	overlay.draw_string(_font(17, true), at + Vector2(1, 1), "-%d" % actor.hurt, BG)
	overlay.draw_string(_font(17, true), at, "-%d" % actor.hurt, GOLD if actor.npc else RED)


func _draw_player(actor: Dictionary, elapsed: float) -> Rect2:
	var scale = 2
	var size = Vector2(PLAYER_SPRITE_SIZE, PLAYER_SPRITE_SIZE) * scale
	var pose = _player_pose(actor, elapsed, scale)
	var at = _tile_origin(actor.pos) + Vector2(22, 22) - size * 0.5 + pose.offset
	_draw_player_sprite(overlay, actor.id, at, scale, actor.facing, pose.frame)
	if pose.strike:
		_draw_strike(at + size * 0.5, actor, scale)
	return Rect2(at, size)


# Keep the full name visible, stacking labels when nearby players share a row.
func _name_bounds(sprite: Rect2, nickname: String, occupied: Array) -> Rect2:
	var width = ceil(player_name_font.get_string_size(nickname).x) + 4
	var center = sprite.position.x + sprite.size.x * 0.5
	var x = clamp(round(center - width * 0.5), board.x, board.x + view.x * CELL - width)
	var bounds = Rect2(x, sprite.position.y - 16, width, 16)
	for direction in [-1, 1]:
		if direction == 1:
			bounds.position.y = sprite.end.y
		while bounds.position.y >= board.y and bounds.end.y <= board.y + view.y * CELL:
			var clear = true
			for other in occupied:
				if bounds.intersects(other):
					bounds.position.y = other.position.y - bounds.size.y if direction < 0 else other.end.y
					clear = false
					break
			if clear:
				return bounds
	return bounds


func _player_pose(actor: Dictionary, elapsed: float, scale: int) -> Dictionary:
	var frame = Pose.IDLE
	var offset = Vector2.ZERO
	var strike = false
	var action_end = 0.0
	if actor.motion == MatchGame.MOTION_WALK:
		action_end = WALK_MOTION_SECONDS
	elif actor.motion == MatchGame.MOTION_ATTACK:
		action_end = PLAYER_ATTACK_SECONDS

	if elapsed < action_end:
		var progress = clamp(elapsed / action_end, 0.0, 1.0)
		if actor.motion == MatchGame.MOTION_WALK:
			var step = int(progress * 4)
			if step % 2 == 0:
				frame = Pose.STEP_A if (state.turn + step / 2) % 2 == 0 else Pose.STEP_B
			offset = (actor.facing * (progress - 1.0) * CELL).round()
		else:
			var reach = 0.0
			if progress < 0.25:
				frame = Pose.WINDUP
				reach = -8.0 * progress
			elif progress < 0.65:
				frame = Pose.STRIKE
				reach = lerp(-2.0, 5.0, min(1.0, (progress - 0.25) / 0.2))
			else:
				frame = Pose.FOLLOW_THROUGH
				reach = 5.0 * (1.0 - progress) / 0.35
			strike = progress >= 0.35 and progress < 0.8
			offset = (actor.facing * reach * scale).round()
	elif actor.hurt > 0 and elapsed < action_end + FLASH_SECONDS:
		frame = Pose.HIT
		offset.x = scale if elapsed < action_end + FLASH_SECONDS * 0.5 else -scale
	else:
		# Keep breathing between turns, with a different phase for each player.
		var ticks = OS.get_ticks_msec() + actor.id * 227
		if actor.hp * 3 <= actor.get("max_hp", MatchGame.MAX_HP):
			frame = Pose.TIRED if ticks % 800 < 350 else Pose.PANT
		elif ticks % 2200 < 650:
			frame = Pose.BREATHE
	return {"offset": offset, "frame": frame, "strike": strike}


func _draw_strike(center: Vector2, actor: Dictionary, scale: int) -> void:
	var tint = PLAYER_COLORS[actor.id]
	var facing = actor.facing
	var target = _tile_origin(actor.strike) + Vector2(22, 22)
	match Catalog.gear(actor.weapon).fx:
		"shot":
			_draw_beam(center + facing * 7 * scale, target, tint)
		"thrust":
			var tip = target if actor.strike != actor.pos else center + facing * 14 * scale
			overlay.draw_line(center + facing * 5 * scale, tip, tint, 2 * scale)
			overlay.draw_line(tip - facing * 8 * scale, tip, TEXT, scale)
		"smash":
			var impact = center + facing * 12 * scale
			overlay.draw_arc(impact, 5 * scale, 0, TAU, 16, tint, 2 * scale)
			overlay.draw_circle(impact, 2 * scale, TEXT)
		_:
			var side = Vector2(-facing.y, facing.x)
			var points = PoolVector2Array([
				center + (facing * 5 - side * 6) * scale,
				center + (facing * 10 - side * 2) * scale,
				center + (facing * 11 + side * 3) * scale,
				center + (facing * 7 + side * 7) * scale
			])
			overlay.draw_polyline(points, tint, 2 * scale)
			overlay.draw_line(points[1], points[2], TEXT, scale)


func _turn_elapsed() -> float:
	return float(OS.get_ticks_msec() - received_at + MatchGame.TURN_MS - state.milliseconds) / 1000.0


# Centers the board on the player, following each step, without scrolling past the edge of the floor.
func _scroll_board() -> void:
	if state.empty() or state.finished:
		return
	var focus = state.pos * CELL
	for actor in state.actors:
		if not actor.npc and actor.id == state.slot and actor.motion == MatchGame.MOTION_WALK:
			focus += _player_pose(actor, _turn_elapsed(), 2).offset
	var limit = (Vector2(Dungeon.WIDTH, Dungeon.HEIGHT) - view) * CELL
	camera = focus - ((view - Vector2.ONE) * 0.5).floor() * CELL
	camera = Vector2(clamp(camera.x, 0, limit.x), clamp(camera.y, 0, limit.y)).round()
	tilemap.position = -camera


func _tile_origin(pos: Vector2) -> Vector2:
	return board + pos * CELL - camera


func _mouse_tile() -> Vector2:
	if not Rect2(board, view * CELL).has_point(pointer):
		return Vector2(-1, -1)
	var point = (pointer - board + camera) / CELL
	return Vector2(floor(point.x), floor(point.y))


func _actor_hitbox(tile: Vector2) -> Rect2:
	if touch:
		return Rect2(_tile_origin(tile), Vector2(CELL, CELL))
	return Rect2(_tile_origin(tile) + Vector2(8, 8), Vector2(28, 28))


func _attack_options(tile: Vector2) -> Array:
	var result = []
	if not _actor_hitbox(tile).has_point(pointer) or not Catalog.reaches(state.cells, state.pos, tile, state.range):
		return result
	for actor in state.actors:
		if actor.pos == tile and actor.attackable:
			result.append({"action": {"kind": "attack", "id": actor.id}, "label": _actor_label(actor)})
	return result


func _actor_label(actor: Dictionary) -> String:
	if actor.npc:
		return "攻撃　%s" % Catalog.ENEMIES[actor.kind].name
	return "攻撃　P%d %s" % [actor.id + 1, _nickname(actor.id)]


func _points_to_floor(tile: Vector2) -> bool:
	return tile != state.pos and state.cells.get(tile, false)


func _refresh_walkable() -> void:
	walkable.clear()
	for cell in state.cells:
		if state.cells[cell]:
			walkable[cell] = true


# The shortest route around the known traps; through them only when there is no other way.
func _plan_route(tile: Vector2) -> Array:
	var clear = walkable.duplicate()
	for trap in state.traps:
		if trap.pos != tile and trap.pos != state.pos:
			clear.erase(trap.pos)
	var route = Dungeon.route(clear, state.pos, tile)
	return route if not route.empty() else Dungeon.route(walkable, state.pos, tile)


func _start_walk(tile: Vector2) -> void:
	var route = _plan_route(tile)
	if route.empty():
		if walk_route.empty():
			selection_text = "通れる経路がありません"
		return
	walk_route = route
	_send_walk_step()


func _send_walk_step() -> void:
	var next = walk_route[0]
	walk_blocked = false
	for actor in state.actors:
		if actor.npc and not actor.dead and actor.pos == next:
			walk_blocked = true
			break
	selection_text = "前方に敵  行動を選択" if walk_blocked else "自動移動  残り%dマス" % walk_route.size()
	if _milliseconds_left() > 0:
		var action = {"kind": "think"} if walk_blocked else {"kind": "move", "pos": next}
		session.send_action(state.number, state.turn, action)


func _stop_walk() -> void:
	walk_route.clear()
	walk_blocked = false


func _milliseconds_left() -> int:
	return int(max(0, state.milliseconds - (OS.get_ticks_msec() - received_at)))


func _session_changed() -> void:
	_close_chat()
	actions.clear()
	state = {}
	equip_open = false
	candidates.clear()
	_stop_walk()
	_sync_fields()
	_sync_board()


func _decisions(turn: int, decided: Array) -> void:
	if not state.empty() and state.turn == turn:
		state.decided = decided


func _snapshot(data: Dictionary) -> void:
	actions.clear()
	if state.empty() or state.number != data.number or state.floor != data.floor or data.finished or data.hp <= 0 or data.hurt > 0:
		_stop_walk()
	if state.empty() or state.number != data.number or data.finished or data.hp <= 0:
		equip_open = false
	if state.empty() or state.number != data.number or data.finished:
		_close_chat()
	state = data
	_wrap_log()
	candidates.clear()
	selection_text = ""
	received_at = OS.get_ticks_msec()
	_refresh_walkable()
	if not walk_route.empty():
		var goal = walk_route.back()
		if state.pos == walk_route[0]:
			walk_route.pop_front()
		if state.pos == goal:
			_stop_walk()
			selection_text = "目的地に到着"
		elif Dungeon.distance(state.pos, walk_route[0]) > 2:
			# A warp trap moved the player far off the route.
			_stop_walk()
		elif _needs_new_route():
			_stop_walk()
			_start_walk(goal)
		else:
			_send_walk_step()
	_sync_fields()
	_sync_board()


# Another player may have traded places with this one, or sprung a trap further along the route.
func _needs_new_route() -> bool:
	if Dungeon.distance(state.pos, walk_route[0]) != 1:
		return true
	for trap in state.traps:
		if trap.pos != walk_route.back() and walk_route.has(trap.pos):
			return true
	return false


func _is_lobby_host() -> bool:
	if session.mode != "online" or session.lobby.empty():
		return false
	for i in range(4):
		if session.lobby.ready[i] != null:
			return i == session.lobby.slot
	return false


func _sync_fields() -> void:
	name_field.visible = state.empty() and session.mode == "menu"
	var show_fields = state.empty() and menu_tab == "online" and session.mode == "menu"
	address_field.visible = show_fields
	code_field.visible = show_fields
	var lobby_host = state.empty() and _is_lobby_host()
	depth_field.visible = lobby_host or (state.empty() and menu_tab == "solo" and session.mode == "menu")
	depth_field.rect_position.y = LOBBY_DEPTH_TOP + 34 if lobby_host else SOLO_DEPTH_TOP + 34
	if depth_field.visible and not depth_field.has_focus():
		depth_field.text = str(session.lobby.depth if lobby_host else local_depth)


func _depth_entered(_value: String) -> void:
	_commit_depth()


func _commit_depth(step: int = 0) -> void:
	if not depth_field.visible:
		return
	var baseline = session.lobby.depth if session.mode == "online" else local_depth
	var typed = int(depth_field.text) if depth_field.text.is_valid_integer() else baseline
	var depth = int(clamp(typed + step, MatchGame.MIN_DEPTH, MatchGame.MAX_DEPTH))
	depth_field.text = str(depth)
	if session.mode == "online":
		session.set_depth(depth)
	else:
		local_depth = depth


func _sync_board() -> void:
	var show_board = not state.empty() and not state.finished
	tilemap.visible = show_board and not equip_open
	overlay.visible = show_board and not equip_open
	if not show_board:
		return
	tilemap.clear()
	for cell in state.cells:
		var variant = int(state.cells[cell])
		if not state.visible.has(cell):
			variant += 2
		tilemap.set_cellv(cell, variant)


func _input(event: InputEvent) -> void:
	if _server_only or session == null:
		return
	if chat_panel.visible:
		if event is InputEventKey and event.pressed and event.scancode == KEY_ESCAPE:
			_close_chat()
			get_tree().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_C:
		if not state.empty() and not state.finished:
			get_tree().set_input_as_handled()
			_open_chat()
		return
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		pointer = get_local_mouse_position()
		if event.pressed:
			_press()
		elif touch:
			# A short touch acts when the finger leaves; a longer one only showed information.
			if pressed_at > 0 and OS.get_ticks_msec() - pressed_at < LONG_PRESS_MS:
				_tap_board()
			pressed_at = 0
			pointer = NOWHERE
	elif event is InputEventKey and event.pressed and not event.echo:
		if state.empty() or state.finished or state.hp <= 0:
			return
		if event.scancode == KEY_E or (event.scancode == KEY_ESCAPE and equip_open):
			_toggle_equipment()
		elif event.scancode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
			_command(OS.get_scancode_string(event.scancode).to_upper())


func _press() -> void:
	pressed_at = 0
	touch_info = []
	for button in actions:
		if button.bounds.has_point(pointer):
			_on_button(button.intent)
			get_tree().set_input_as_handled()
			return
	if not state.empty() and not state.finished and state.hp > 0:
		if not candidates.empty() and _candidate_bounds().has_point(pointer):
			return
		candidates.clear()
		if touch:
			pressed_at = OS.get_ticks_msec()
		else:
			_tap_board()


func _tap_board() -> void:
	if state.empty() or state.finished or state.hp <= 0 or equip_open:
		return
	var tile = _mouse_tile()
	var targets = _attack_options(tile)
	if not targets.empty():
		_pick_option(targets)
	elif _points_to_floor(tile):
		_start_walk(tile)


func _command(key: String) -> void:
	candidates.clear()
	match key:
		"W":
			var items = []
			for item in state.loot:
				if item.pos == state.pos:
					items.append({"action": {"kind": "pickup", "id": item.id}, "label": _loot_name(item)})
			_pick_option(items)
		"A":
			_choose({"kind": "buy"}, "購入")
		"S":
			_choose({"kind": "heal"}, "回復")
		"D":
			_choose({"kind": "stairs"}, "階段")
		"SPACE":
			_choose({"kind": "wait"}, "待機")


func _notification(what: int) -> void:
	if what != MainLoop.NOTIFICATION_WM_GO_BACK_REQUEST or session == null:
		return
	if chat_panel != null and chat_panel.visible:
		_close_chat()
		return
	if state.empty():
		var field = get_focus_owner()
		if field is LineEdit:
			field.release_focus()
		elif choosing_character and (session.mode == "online" or menu_tab == "solo"):
			_on_button("characters")
		elif session.mode != "menu":
			session.leave()
		elif menu_tab == "online":
			_on_button("solo_tab")
		else:
			get_tree().quit()
	elif state.finished:
		session.return_after_match()
	elif not candidates.empty():
		candidates.clear()
	elif equip_open:
		_toggle_equipment()
	else:
		_ask_leave()


# Leaving a match takes a second press within a few seconds.
func _ask_leave() -> void:
	if OS.get_ticks_msec() < leave_until:
		leave_until = 0
		session.leave()
	else:
		leave_until = OS.get_ticks_msec() + LEAVE_CONFIRM_MS


func _pick_option(options: Array) -> void:
	if options.size() == 1:
		_choose(options[0].action, options[0].label)
	elif options.size() > 1:
		# The turn must not end on an earlier choice while the list is open.
		_choose({"kind": "think"}, "")
		candidates = options.slice(0, MAX_CANDIDATES - 1)


func _choose(action: Dictionary, label: String) -> void:
	if not state.empty() and not state.finished and state.hp > 0:
		_stop_walk()
		selection_text = label
		candidates.clear()
		if _milliseconds_left() > 0:
			session.send_action(state.number, state.turn, action)


func _toggle_equipment() -> void:
	candidates.clear()
	equip_open = not equip_open
	_sync_board()


func _choose_gear(kind: String, index: int) -> void:
	if index < state.bag.size():
		var id = state.bag[index]
		_choose({"kind": kind, "index": index, "gear": id},
			"%s　%s" % ["装備" if kind == "equip" else "破棄", Catalog.gear(id).name])


func _on_button(intent: String) -> void:
	if intent == "chat":
		_open_chat()
		return
	if intent == "characters":
		if get_focus_owner() is LineEdit:
			get_focus_owner().release_focus()
		choosing_character = not choosing_character
		actions.clear()
		return
	if intent.begins_with("character_"):
		session.select_character(int(intent.get_slice("_", 1)))
		return
	if intent == "equipment":
		_toggle_equipment()
		return
	if intent.begins_with("equip_") or intent.begins_with("drop_"):
		_choose_gear(intent.get_slice("_", 0), int(intent.get_slice("_", 1)))
		return
	if intent.begins_with("cpu_level_"):
		var level = int(intent.get_slice("_", 2))
		if session.mode == "online":
			session.set_cpu_level(level)
		else:
			cpu_level = level
		return
	if intent.begins_with("slot_"):
		session.set_slot_cpu(int(intent.get_slice("_", 2)), intent.get_slice("_", 1) == "cpu")
		return
	if intent.begins_with("command_"):
		_command(intent.get_slice("_", 1))
		return
	if intent.begins_with("candidate_"):
		var index = int(intent.get_slice("_", 1))
		if index < candidates.size():
			_choose(candidates[index].action, candidates[index].label)
		return
	match intent:
		"solo_tab", "online_tab":
			menu_tab = "solo" if intent == "solo_tab" else "online"
			_sync_fields()
		"depth_up", "depth_down":
			_commit_depth(1 if intent == "depth_up" else -1)
		"solo_start":
			_commit_depth()
			session.set_player_name(name_field.text)
			session.start_solo(local_depth, cpu_level)
		"join":
			session.set_player_name(name_field.text)
			session.join(address_field.text, code_field.text)
		"ready":
			_commit_depth()
			session.toggle_ready()
		"ask_leave":
			_ask_leave()
		"leave":
			session.leave()
		"results_back":
			session.return_after_match()
