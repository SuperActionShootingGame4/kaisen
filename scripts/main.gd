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
# The same tiles in RETRO mode, using only the four shades the filter turns green, so that none is rounded
# into another: lit walls are white and lit floors dark grey, explored walls light grey and explored
# floors a checker of black and dark grey, apart from the plain black of unexplored space.
const MONO_TILE_COLORS = [
	[Color("#ffffff"), Color("#aaaaaa")],
	[Color("#555555"), Color("#000000")],
	[Color("#aaaaaa"), Color("#555555")],
	[Color("#000000"), Color("#555555")]
]
# One color per seat, P1 to P16.
const PLAYER_COLORS = [Color("#ff6161"), Color("#8eaaff"), Color("#6fdc6f"), Color("#ffe45c"),
	Color("#ff9f43"), Color("#ff7ad9"), Color("#5fd7ff"), Color("#c39bff"),
	Color("#b8f05a"), Color("#ffb3a7"), Color("#4fe0b0"), Color("#d8b07a"),
	Color("#ff4f8f"), Color("#e8e8e8"), Color("#c8c85a"), Color("#e0c4ff")]
# Above this many players, the lists switch to two compact columns.
const FULL_ROWS = 4
const PLAYER_SPRITE_SIZE = 14
# The roguelike keys: hjkl for the straight steps, yubn for the diagonal ones; the keypad as well.
const STEP_KEYS = {KEY_K: Vector2.UP, KEY_J: Vector2.DOWN, KEY_H: Vector2.LEFT, KEY_L: Vector2.RIGHT,
	KEY_Y: Vector2(-1, -1), KEY_U: Vector2(1, -1), KEY_B: Vector2(-1, 1), KEY_N: Vector2(1, 1),
	KEY_KP_8: Vector2.UP, KEY_KP_2: Vector2.DOWN, KEY_KP_4: Vector2.LEFT, KEY_KP_6: Vector2.RIGHT,
	KEY_KP_7: Vector2(-1, -1), KEY_KP_9: Vector2(1, -1), KEY_KP_1: Vector2(-1, 1), KEY_KP_3: Vector2(1, 1)}
# Sprite sheet columns: the four straight views drawn by hand, then the diagonal views that
# tools/diagonal_players.gd makes from them.
const PLAYER_FACINGS = [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT,
	Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
# Sprite sheet rows, shared by all eight facing columns.
enum Pose { IDLE, STEP_A, STEP_B, WINDUP, STRIKE, FOLLOW_THROUGH, BREATHE, TIRED, PANT, HIT }
const PLAYER_ATTACK_SECONDS = 0.34
const WALK_MOTION_SECONDS = 0.28
# A step key or D-pad button held at least this long keeps walking, one step each turn.
const HOLD_REPEAT_MS = 300
const SP_COLOR = Color("#b48cff")
# The status chart's spokes, clockwise from the top, and the value that fills a spoke.
const STAT_CHART = [["str", "STR"], ["dex", "DEX"], ["agi", "AGI"], ["con", "CON"],
	["wil", "WIL"], ["luck", "LUK"], ["int", "INT"], ["per", "PER"]]
const STAT_CHART_FULL = 10.0
# The level-up pick: the direction of each STAT_CHART spoke, and the key that moves that way.
const GROWTH_STEPS = [Vector2.UP, Vector2(1, -1), Vector2.RIGHT, Vector2(1, 1), Vector2.DOWN, Vector2(-1, 1),
	Vector2.LEFT, Vector2(-1, -1)]
const GROWTH_KEYS = ["K", "U", "L", "N", "J", "B", "H", "Y"]
# Ghosts are drawn pale blue and see-through.
const GHOST_TINT = Color(1.4, 1.7, 2.0, 0.6)
# The chosen character on the selection screen turns on the spot: front, front left, left, and on round.
const SPIN_FACINGS = [Vector2.DOWN, Vector2(-1, 1), Vector2.LEFT, Vector2(-1, -1),
	Vector2.UP, Vector2(1, -1), Vector2.RIGHT, Vector2(1, 1)]
const SPIN_STEP_MS = 200
const ATTACK_MOTION_SECONDS = 0.24
const ICON_SIZE = 12
const FLASH_SECONDS = 0.16
const BLAST_SECONDS = 0.45
const DAMAGE_SECONDS = 0.7
const LEVEL_UP_SECONDS = 0.9

const BOARD = Vector2(48, 174)
const CELL = 44
# The board shows this many tiles at once and scrolls with the player across the larger floor.
const VIEW = Vector2(13, 13)
const PREVIEW = Vector2(506, 296)
const PREVIEW_CELL = 14
# The example shows this part of the floor, chosen to include the entry and as much else as possible.
const PREVIEW_VIEW = Vector2(33, 25)
const LEGEND_CELL = 28
const BUTTON_HEIGHT = 46
const SOLO_DEPTH_TOP = 428
const LOBBY_DEPTH_TOP = 380
const MAX_CANDIDATES = 10
# Shared landscape layout. Only the input method differs between devices.
const GAME_SIZE = Vector2(1016, 572)
const MENU_SIZE = Vector2(1136, 572)
const MENU_AREA = Rect2(48, 238, 1104, 536)
const RESULTS_AREA = Rect2(273, 218, 654, 483)
const LONG_PRESS_MS = 350
const LEAVE_CONFIRM_MS = 3000
const NOWHERE = Vector2(-9999, -9999)
const BAG_ROW = Vector2(64, 340)
const BAG_ROW_STEP = 66
# Reads the finished frame, sorts its brightness into four shades and paints them in the greens of an
# old handheld LCD. The second lightest green is darker than on the real screen, so that lit and
# explored walls stay apart.
const MONOCHROME_SHADER = """
shader_type canvas_item;

const vec3 GREEN_0 = vec3(0.059, 0.220, 0.059);
const vec3 GREEN_1 = vec3(0.188, 0.384, 0.188);
const vec3 GREEN_2 = vec3(0.404, 0.549, 0.102);
const vec3 GREEN_3 = vec3(0.608, 0.737, 0.059);

void fragment() {
	vec3 color = texture(SCREEN_TEXTURE, SCREEN_UV).rgb;
	float shade = floor(dot(color, vec3(0.299, 0.587, 0.114)) * 3.0 + 0.5);
	vec3 green = shade < 0.5 ? GREEN_0 : (shade < 1.5 ? GREEN_1 : (shade < 2.5 ? GREEN_2 : GREEN_3));
	COLOR = vec4(green, 1.0);
}
"""

var session
var state = {}
var choosing_character = false
var menu_tab = "solo"
var local_depth = MatchGame.MIN_DEPTH
var cpu_level = MatchGame.CPU_DEFAULT_LEVEL
var turn_seconds = MatchGame.DEFAULT_TURN_SECONDS
var player_count = MatchGame.DEFAULT_PLAYERS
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
var player_facing = Vector2.DOWN
# The arrow key or D-pad direction being held down; each new turn takes one more step that way.
var held_step = Vector2.ZERO
# When the step key or button went down, and whether a turn is waiting for the hold to count as one.
var held_since = 0
var held_waiting = false
var held_key = 0
var held_by_pointer = false
var touch = false
var layout_base = Vector2.ZERO
var screen = Vector2(1200, 880)
var safe = Vector2.ZERO
var pressed_at = 0
var target_info = []
var leave_until = 0
var draw_shift = Vector2.ZERO
# Where _label, _button and _panel draw: this node, or popup_layer while it is being drawn.
var canvas: CanvasItem = null
# Drawn above the map, which is a child of this node and so covers whatever this node draws.
var popup_layer: Control
var camera = Vector2.ZERO
var map_zoom = 1.0
# The player's position on the map in pixels, following the walk, for the sight mask.
var sight_focus = Vector2.ZERO
var map_transform = Transform2D.IDENTITY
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
var monochrome_filter: ColorRect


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
	anchor_right = 0
	anchor_bottom = 0
	if touch:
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
	for kind in Catalog.Book.DATA:
		enemy_sprites[kind] = PixelArt.enemy_views(kind)
	for id in PixelArt.ICONS:
		icons[id] = PixelArt.icon(id)
	_create_map()
	_create_chat()
	_create_monochrome_filter()
	_update_tiles()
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
	OS.set_window_title(_title())


# The game's name and version, as "Kaisen ver0.1.1"; both are set in project.godot.
static func _title() -> String:
	return "%s ver%s" % [ProjectSettings.get_setting("application/config/name"),
		ProjectSettings.get_setting("application/config/version")]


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
	_layout_screen()
	_scroll_board()
	if held_waiting and (held_step == Vector2.ZERO or OS.get_ticks_msec() - held_since >= HOLD_REPEAT_MS):
		held_waiting = false
		_continue_held_step()
	update()
	overlay.update()


# Fits the current screen into the window: the safe area counts the notch on either side.
func _layout_screen() -> void:
	var playing = not state.empty() and not state.finished
	var base = GAME_SIZE if playing else MENU_SIZE
	if base != layout_base:
		layout_base = base
		get_tree().set_screen_stretch(SceneTree.STRETCH_MODE_2D, SceneTree.STRETCH_ASPECT_EXPAND, base)
	screen = get_viewport().get_visible_rect().size
	var unit = screen.x / max(1, OS.window_size.x)
	var area = OS.get_window_safe_area() if touch else Rect2()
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
	pointer = get_local_mouse_position() if not touch or Input.is_mouse_button_pressed(BUTTON_LEFT) else NOWHERE
	if not playing or equip_open:
		target_info = []
	elif not touch or (pressed_at > 0 and OS.get_ticks_msec() - pressed_at >= LONG_PRESS_MS):
		target_info = _hover_info(_mouse_tile())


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


func _create_monochrome_filter() -> void:
	# Its own layer keeps the filter above the text fields and the chat panel.
	var layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var shader = Shader.new()
	shader.code = MONOCHROME_SHADER
	var material = ShaderMaterial.new()
	material.shader = shader
	monochrome_filter = ColorRect.new()
	monochrome_filter.material = material
	monochrome_filter.anchor_right = 1
	monochrome_filter.anchor_bottom = 1
	monochrome_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	monochrome_filter.visible = session.monochrome
	layer.add_child(monochrome_filter)


func _toggle_monochrome() -> void:
	session.set_monochrome(not session.monochrome)
	monochrome_filter.visible = session.monochrome
	_update_tiles()
	update()


func _update_chat_count(text: String) -> void:
	chat_count.text = "%d / %d文字" % [text.length(), Session.CHAT_LIMIT]


func _open_chat() -> void:
	pressed_at = 0
	held_step = Vector2.ZERO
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


func _canvas() -> CanvasItem:
	return self if canvas == null else canvas


func _label(at: Vector2, value: String, size: int = 18, color: Color = TEXT, mono: bool = false) -> void:
	_canvas().draw_string(_font(size, mono), at, value, color)


func _button(bounds: Rect2, value: String, intent: String, strong: bool = false, enabled: bool = true) -> void:
	var area = Rect2(bounds.position + draw_shift, bounds.size)
	var hovered = enabled and area.has_point(pointer)
	var fill = CYAN if strong and enabled else (Color("#1a3042") if hovered else DEEP)
	if strong and hovered:
		fill = Color("#a0ffed")
	var target = _canvas()
	target.draw_rect(bounds, fill)
	target.draw_rect(bounds, CYAN if hovered or (strong and enabled) else LINE, false)
	var font = _font(20)
	var baseline = (bounds.size.y - font.get_height()) * 0.5 + font.get_ascent()
	target.draw_string(font, bounds.position + Vector2(13, round(baseline)), value,
		BG if strong and enabled else (TEXT if enabled else MUTED))
	# The popup layer only paints: its buttons are registered while this node draws.
	if enabled and target == self:
		actions.append({"bounds": area, "intent": intent})


func _panel(bounds: Rect2) -> void:
	_canvas().draw_rect(bounds, PANEL)
	_canvas().draw_rect(bounds, LINE, false)


func _draw() -> void:
	if _server_only or session == null:
		return
	actions.clear()
	draw_rect(Rect2(-rect_position, screen), BG)
	if state.empty():
		_draw_menu()
	elif state.finished:
		_draw_results()
	else:
		_draw_game()


func _draw_menu() -> void:
	if rect_position.y + MENU_AREA.position.y >= 44:
		_label(Vector2(48, 222), _title(), 22, TEXT)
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
		elif online:
			_draw_seats()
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
		_button(Rect2(75, 264, 120, BUTTON_HEIGHT), "CPU対戦", "solo_tab", menu_tab == "solo")
		_button(Rect2(203, 264, 126, BUTTON_HEIGHT), "オンライン", "online_tab", menu_tab == "online")
		_button(Rect2(337, 264, 104, BUTTON_HEIGHT), "RETRO", "monochrome", session.monochrome)
		_label(Vector2(75, 405), "プレイヤー名", 18, MUTED)
		if menu_tab == "solo":
			_draw_player_count(player_count, 330, true, MatchGame.MIN_PLAYERS)
			_depth_selector(local_depth, SOLO_DEPTH_TOP, true)
			_draw_cpu_levels(cpu_level, 543, true)
			_draw_turn_seconds(turn_seconds, 612, true)
			_button(Rect2(75, 664, 366, 54), "ビルに潜入する", "solo_start", true)
			if session.message.empty():
				_label(Vector2(75, 752), "十字キーで移動  タップで攻撃  長押しで情報" if touch else "hjkl yubnで移動  Zで攻撃  WASDで道具  Eで装備", 18, MUTED)
		else:
			_label(Vector2(75, 366), "プライベートルーム", 25)
			_label(Vector2(75, 492), "サーバーアドレス", 18, MUTED)
			_label(Vector2(75, 571), "招待コード", 18, MUTED)
			_button(Rect2(75, 658, 366, 53), "ルームに参加", "join", true)
	if not session.message.empty() and session.mode != "connecting":
		_label(Vector2(62, 764), session.message, 16, GOLD)


func _depth_selector(depth: int, top: float, enabled: bool) -> void:
	_label(Vector2(75, top + 17), "ビルの高さ", 20, MUTED)
	_button(Rect2(75, top + 34, 54, BUTTON_HEIGHT), "−", "depth_down", false, enabled)
	if not enabled:
		_label(Vector2(151, top + 65), str(depth), 23, CYAN, true)
	_button(Rect2(240, top + 34, 54, BUTTON_HEIGHT), "＋", "depth_up", false, enabled)
	_label(Vector2(310, top + 63), "8〜255階", 17, MUTED)


func _draw_cpu_levels(current: int, top: float, enabled: bool) -> void:
	_label(Vector2(75, top), "CPU難易度", 20, MUTED)
	_label(Vector2(310, top), "%d / %d" % [current, MatchGame.CPU_MAX_LEVEL], 17, MUTED)
	_button(Rect2(75, top + 12, 54, BUTTON_HEIGHT), "−",
		"cpu_level_%d" % max(MatchGame.CPU_MIN_LEVEL, current - 1), false, enabled)
	_button(Rect2(387, top + 12, 54, BUTTON_HEIGHT), "＋",
		"cpu_level_%d" % min(MatchGame.CPU_MAX_LEVEL, current + 1), false, enabled)
	for i in range(MatchGame.CPU_MAX_LEVEL):
		_draw_star(Vector2(144 + i * 15.2, top + 36), 7, i < current)


# A row with a title, the allowed range, and − and ＋ around the current value.
func _draw_stepper(title: String, limits: String, value: String, top: float, intent: String,
		enabled: bool, can_lower: bool, can_raise: bool) -> void:
	_label(Vector2(75, top + 27), title, 20, MUTED)
	_label(Vector2(80 + _font(20).get_string_size(title).x, top + 26), limits, 15, MUTED)
	_button(Rect2(255, top, 46, 40), "−", intent + "_down", false, enabled and can_lower)
	var font = _font(21)
	draw_string(font, Vector2(348 - font.get_string_size(value).x * 0.5, top + 28), value, CYAN if enabled else TEXT)
	_button(Rect2(395, top, 46, 40), "＋", intent + "_up", false, enabled and can_raise)


# The longest time a turn waits for decisions, in steps of five seconds.
func _draw_turn_seconds(seconds: int, top: float, enabled: bool) -> void:
	_draw_stepper("待ち時間", "%d〜%d秒" % [MatchGame.MIN_TURN_SECONDS, MatchGame.MAX_TURN_SECONDS], "%d秒" % seconds,
		top, "turn", enabled, seconds > MatchGame.MIN_TURN_SECONDS, seconds < MatchGame.MAX_TURN_SECONDS)


func _draw_player_count(count: int, top: float, enabled: bool, lowest: int) -> void:
	_draw_stepper("人数", "%d〜%d人" % [MatchGame.MIN_PLAYERS, MatchGame.MAX_PLAYERS], "%d人" % count,
		top, "count", enabled, count > max(MatchGame.MIN_PLAYERS, lowest), count < MatchGame.MAX_PLAYERS)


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
	# Seats with a person in them cannot be removed.
	var lowest = MatchGame.MIN_PLAYERS
	for i in range(data.ready.size()):
		if data.ready[i] != null:
			lowest = i + 1
	_draw_player_count(_lobby_count(), 326, is_host, lowest)
	_depth_selector(data.depth, LOBBY_DEPTH_TOP, is_host)
	_draw_cpu_levels(data.cpu_level, 490, is_host)
	_draw_turn_seconds(data.get("turn_seconds", MatchGame.DEFAULT_TURN_SECONDS), 562, is_host)
	_button(Rect2(75, 620, 223, BUTTON_HEIGHT),
		"準備を取り消す" if data.ready[data.slot] else "準備完了", "ready", true)
	_button(Rect2(310, 620, 131, BUTTON_HEIGHT), "退出", "leave")
	if session.message.empty():
		_label(Vector2(75, 700), "CPU以外の全員の準備が揃うと開始します。", 17, MUTED)


func _lobby_count() -> int:
	return session.lobby.get("count", MatchGame.DEFAULT_PLAYERS)


# One row per seat of the room, in the right panel.
func _draw_seats() -> void:
	var data = session.lobby
	var is_host = _is_lobby_host()
	for i in range(_lobby_count()):
		var y = 298 + i * 29
		_label(Vector2(506, y + 20), "P%d" % (i + 1), 17, PLAYER_COLORS[i], true)
		if data.ready[i] != null or data.cpu[i]:
			_draw_player_sprite(self, i, Vector2(550, y), 2)
		var detail = "CPU" if data.cpu[i] else "参加待ち"
		if data.ready[i] != null:
			detail = "準備完了" if data.ready[i] else "参加済み"
			if data.names[i] != "P%d" % (i + 1):
				detail = _fit_text(data.names[i], 18, 200) + "  " + detail
		if data.slot == i:
			detail += "  /  自分"
		_label(Vector2(590, y + 20), detail, 18, TEXT if data.slot == i else MUTED)
		# Seats without a person can be switched between waiting for a player and the CPU.
		if is_host and data.ready[i] == null:
			_button(Rect2(952, y + 1, 118, 27), "プレイヤー", "slot_human_%d" % i, not data.cpu[i])
			_button(Rect2(1076, y + 1, 66, 27), "CPU", "slot_cpu_%d" % i, data.cpu[i])


func _menu_characters() -> Array:
	return session.lobby.characters if session.mode == "online" else session.characters


func _draw_characters(slot: int, online: bool) -> void:
	var lineup = _menu_characters()
	var locked = online and session.lobby.ready[slot]
	_label(Vector2(510, 274), "準備完了" if locked else "キャラ一覧", 19, CYAN)
	_label(Vector2(510, 303), "準備を取り消すと変更できます。" if locked else "他の参加者が選んだキャラは使用できません。CPUとは交代できます。", 16, MUTED)
	var count = _lobby_count() if online else player_count
	for id in range(Catalog.CHARACTERS.size()):
		var owner = lineup.find(id)
		# Seats beyond the player count leave their characters free.
		if owner >= count:
			owner = -1
		var mine = owner == slot
		var taken = online and owner >= 0 and not mine and session.lobby.ready[owner] != null
		var at = Vector2(507 + (id % 4) * 158, 322 + (id / 4) * 109)
		_button(Rect2(at, Vector2(151, 101)), "", "character_%d" % id, mine, not locked and not taken)
		var facing = Vector2.DOWN
		if mine:
			facing = SPIN_FACINGS[(OS.get_ticks_msec() / SPIN_STEP_MS) % SPIN_FACINGS.size()]
		_draw_character(self, id, Rect2(at + Vector2(47, 7), Vector2(56, 56)), facing, Pose.IDLE)
		if owner >= 0 and (mine or taken or not online or session.lobby.cpu[owner]):
			_label(at + Vector2(7, 22), "P%d" % (owner + 1) if mine or taken else "CPU", 15, BG if mine and not locked else PLAYER_COLORS[owner], true)
		var title = Catalog.CHARACTERS[id][0]
		var ink = BG if mine and not locked else (MUTED if taken else TEXT)
		_label(at + Vector2(round((151 - _font(18).get_string_size(title).x) / 2), 88), title, 18, ink)


func _draw_preview() -> void:
	_label(Vector2(506, 271), "フロア例", 18, MUTED)
	draw_line(Vector2(506, 285), Vector2(982, 285), LINE)
	_draw_legend()
	if preview.empty():
		return
	for y in range(PREVIEW_VIEW.y):
		for x in range(PREVIEW_VIEW.x):
			var offset = Vector2(x, y)
			draw_texture(preview_tiles[1 if preview.cells.has(preview_from + offset) else 0], PREVIEW + offset * PREVIEW_CELL)
	for marker in [[preview.entry, ENTRY, "in"], [preview.exit, CYAN, "up"], [preview.shop, GOLD, "shop"]]:
		if marker[0] != null and _in_preview(marker[0]):
			_draw_marker(self, _preview_at(marker[0]), PREVIEW_CELL, marker[1], marker[2])
	for trap in preview.traps:
		_preview_icon(icons[trap.kind], trap.pos, ICON_SIZE)
	for item in preview.loot:
		_preview_icon(_loot_icon(item), item.pos, ICON_SIZE)
	for enemy in preview.enemies:
		_preview_icon(enemy_sprites[enemy.kind][Vector2.DOWN][0], enemy.pos, PLAYER_SPRITE_SIZE)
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
	var markers = [["in", ENTRY, "入口"], ["up", CYAN, "上り階段"],
		["gate", CYAN, "機密保管庫"], ["shop", GOLD, "販売端末"]]
	for i in range(markers.size()):
		var at = Vector2(506 + i * 119, 682)
		_draw_marker(self, at, LEGEND_CELL, markers[i][1], markers[i][0])
		_label(at + Vector2(35, 20), markers[i][2], 16)
	_legend_icon(Vector2(508, 714), "pack", "回復パック")
	_legend_icon(Vector2(627, 714), "gold", "G（お金）")
	_legend_icon(Vector2(746, 714), "hole", Catalog.TRAPS.hole.name)
	_legend_icon(Vector2(865, 714), "mine", Catalog.TRAPS.mine.name)
	var traps = ["shock","net","warp","pit"]
	for i in range(traps.size()):
		var kind = traps[i]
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
		draw_set_transform(origin + Vector2(x * scale, 0), 0, Vector2.ONE * scale)
		var mask = DIGIT_MASKS[int(digits[i])]
		for segment in range(7):
			# Unlit segments are left out entirely.
			if mask & (1 << segment):
				draw_colored_polygon(timer_segments[segment], tint)
		if i == point:
			draw_rect(Rect2(23, 28, 4, 4), tint)
	draw_set_transform(draw_shift, 0, Vector2.ONE)


func _draw_game() -> void:
	draw_rect(Rect2(board - Vector2(1, 1), view * CELL + Vector2(2, 2)), DEEP)
	draw_rect(Rect2(board - Vector2(1, 1), view * CELL + Vector2(2, 2)), LINE, false)
	_draw_status(Rect2(safe.x + 10, board.y, board.x - safe.x - 22, view.y * CELL))
	if equip_open:
		# Covers the map and the buttons, but not the health on the left.
		_shift(Vector2(screen.x - safe.y - 756, (screen.y - 574) * 0.5).round() - BOARD + Vector2(1, 1))
		_draw_equipment()
		_shift(Vector2.ZERO)
		return
	var left = board.x + view.x * CELL + 12
	_draw_buttons(Rect2(left, board.y, screen.x - safe.y - left - 10, view.y * CELL))
	if _choosing_growth():
		for i in range(GROWTH_STEPS.size()):
			actions.append({"bounds": _growth_cell(GROWTH_STEPS[i]), "intent": "grow_%d" % i})
	elif not candidates.empty():
		_register_candidates()
	popup_layer.update()


func _draw_status(area: Rect2) -> void:
	var x = area.position.x
	var y = area.position.y
	var right = area.end.x
	var remaining = _milliseconds_left()
	var fraction = min(1.0, float(remaining) / state.turn_ms)
	var timer_color = GOLD if fraction < 0.25 else CYAN
	_label(Vector2(x, y + 30), "%dF" % state.floor, 29, TEXT, true)
	_label(Vector2(x + 72, y + 30), "/%dF" % state.depth, 14, MUTED, true)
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
	# Skill points: the number at the right of the HP line, the bar under the experience bar.
	var sp_text = "SP %d" % state.sp
	_label(Vector2(right - _font(15, true).get_string_size(sp_text).x, y + 127), sp_text, 15, SP_COLOR, true)
	draw_rect(Rect2(x, y + 152, area.size.x, 3), LINE)
	draw_rect(Rect2(x, y + 152, round(area.size.x * state.sp / state.max_sp), 3), SP_COLOR)
	# Belongings and gear in a column on the left, the eight stats as a chart on the right.
	for part in [["gold", 160, "%d" % state.gold], ["pack", 185, "×%d" % state.packs],
			[state.weapon, 210, "攻%d 射%d" % [state.atk, state.range]],
			[state.armor, 235, "防%d%s" % [state.def, " 隠密" if state.stealth else ""]]]:
		var at = Vector2(x, y + part[1])
		draw_texture_rect(icons[part[0]], Rect2(at, Vector2(22, 22)), false)
		_label(at + Vector2(26, 17), part[2], 15)
	_draw_stat_chart(Vector2(right - 52, y + 212))
	if not target_info.empty() and not equip_open:
		var lines = _paragraph(Vector2(x, y + 278), target_info[0], area.size.x, 16, target_info[2], 3)
		_paragraph(Vector2(x, y + 284 + lines * 21), target_info[1], area.size.x, 15, MUTED, 3)
		_draw_dpad(area)
		return
	var note = _floor_hint() if state.note.empty() else state.note
	if state.hurt > 0:
		note = "被ダメージ %d  %s" % [state.hurt, state.note]
	_paragraph(Vector2(x, y + 278), note, area.size.x, 14, RED if state.hurt > 0 else MUTED, 1)
	draw_line(Vector2(x, y + 286), Vector2(right, y + 286), LINE)
	if state.order.size() > FULL_ROWS:
		var column = floor(area.size.x / 2)
		for i in range(state.order.size()):
			var slot = state.order[i]
			var player = state.players[slot]
			var color = PLAYER_COLORS[slot] if player.alive else MUTED
			var at = Vector2(x + int(i / 8) * column, y + 299 + (i % 8) * 11)
			_label(at, "P%d" % (slot + 1), 11, color, true)
			_label(at + Vector2(26, 0), "%dF" % player.floor if player.alive else "脱落", 11, color if player.alive else RED, true)
			if player.alive:
				draw_circle(at + Vector2(column - 10, -4), 3, CYAN if state.decided[slot] else LINE)
	for i in range(state.order.size() if state.order.size() <= FULL_ROWS else 0):
		var slot = state.order[i]
		var player = state.players[slot]
		var color = PLAYER_COLORS[slot] if player.alive else MUTED
		var row = y + 306 + i * 22
		_draw_player_sprite(self, slot, Vector2(x, row - 13), 1)
		_label(Vector2(x + 19, row), "P%d" % (slot + 1), 15, color, true)
		_label(Vector2(x + 42, row), _fit_text(_standings_name(slot), 12, 70), 12, color)
		_label(Vector2(x + 115, row), "%dF" % player.floor, 12, color, true)
		_label(Vector2(x + 154, row), "Lv%d" % player.level if player.alive else "脱落", 12, color if player.alive else RED)
		if player.alive:
			draw_circle(Vector2(right - 8, row - 5), 5, CYAN if state.decided[slot] else LINE)
	draw_line(Vector2(x, y + 388), Vector2(right, y + 388), LINE)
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
		draw_line(center, center + spoke * radius, LINE)
		var share = clamp(float(state[key]) / STAT_CHART_FULL, 0.06, 1.0)
		points.append(center + spoke * radius * share)
		# The name over the value, in a block pushed out along the spoke.
		var title = STAT_CHART[i][1]
		var value = "%d" % state[key]
		var font = _font(10, true)
		var block = Vector2(max(font.get_string_size(title).x, font.get_string_size(value).x), 20)
		var middle = center + spoke * (radius + 3) + spoke * block * 0.5
		var top = middle.y - block.y * 0.5
		_label(Vector2(middle.x - font.get_string_size(title).x / 2, top + 8).round(), title, 10,
			GOLD if state[key] >= STAT_CHART_FULL else MUTED, true)
		_label(Vector2(middle.x - font.get_string_size(value).x / 2, top + 18).round(), value, 10, TEXT, true)
	for ring in rings:
		ring.append(ring[0])
		draw_polyline(PoolVector2Array(ring), LINE)
	var fill = CYAN
	fill.a = 0.35
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, CYAN, 1.5)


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
			draw_colored_polygon(PoolVector2Array([corner, corner - Vector2(direction.x * 16, 0),
				corner - Vector2(0, direction.y * 16)]), color)
			continue
		var side = Vector2(-direction.y, direction.x)
		var base = at - direction * 7
		draw_colored_polygon(PoolVector2Array([at + direction * 11, base + side * 11, base - side * 11]), color)


# Large buttons for the thumb; they light up only while the command would do something.
func _draw_buttons(area: Rect2) -> void:
	var alive = state.hp > 0
	var loot_here = false
	for item in state.loot:
		loot_here = loot_here or item.pos == state.pos
	var nearby = _adjacent_traps()
	var status = "行動を選んでください" if selection_text.empty() else selection_text
	if state.decided[state.slot] and state.decided.has(false):
		status += "\n他のプレイヤー待ち"
	var gap = 10
	var size = Vector2((area.size.x - gap) * 0.5, 101)
	var top = area.end.y - size.y * 4 - gap * 3
	var skill = Catalog.SKILLS[state.skill]
	# Pointing at the skill button explains the skill in the status lines.
	if Rect2(Vector2(area.end.x - size.x, top), size).has_point(pointer):
		status = "%s  SP%d\n%s" % [skill.name, skill.sp, skill.desc]
	_paragraph(area.position + Vector2(0, 66), status if alive else "試合終了まで待機", area.size.x, 17, CYAN, 3)
	var asking = OS.get_ticks_msec() < leave_until
	var half = (area.size.x - 8) * 0.5
	_touch_button(Rect2(area.position, Vector2(half, 36)), "チャット", "", "chat", true, false)
	_touch_button(Rect2(area.end.x - half, area.position.y, half, 36), "本当に終了" if asking else "終了", "", "ask_leave", true, asking)
	var targets = _targets_in_reach() if alive else []
	_touch_button(Rect2(Vector2(area.position.x, top), size), "攻撃",
		"射程内 %d体" % targets.size() if not targets.empty() else "相手なし", "attack",
		alive and not targets.empty(), not targets.empty(), "Z")
	var skill_detail = "SP%d / %d" % [skill.sp, state.sp]
	if skill.get("passive", false):
		skill_detail = "幽霊 残り%dT" % state.ghost if state.get("ghost", 0) > 0 else "脱落時に自動"
	_touch_button(Rect2(Vector2(area.end.x - size.x, top), size), skill.name, skill_detail, "skill",
		alive and state.sp >= skill.sp and not skill.get("passive", false), false, "X")
	top += size.y + gap
	var specs = [
		["回収" if nearby.empty() else "回収・解除", "足元の物資" if nearby.empty() else "隣の罠", "command_W", alive and (loot_here or not nearby.empty()), "W"],
		["階段", "上る", "command_D", alive and state.exit == state.pos and state.floor < state.depth, "D"],
		["回復", "パック×%d" % state.packs, "command_S", alive and state.packs > 0 and state.hp < state.max_hp, "S"],
		["端末", "パック %dG" % state.price, "command_A", alive and state.shop == state.pos, "A"],
		["装備", "持ち物%d" % state.bag.size(), "equipment", alive and candidates.empty(), "E"],
		["待機", "1ターン", "command_SPACE", alive, "Space"]]
	for i in range(specs.size()):
		var at = Vector2(area.position.x + (i % 2) * (size.x + gap), top + int(i / 2) * (size.y + gap))
		_touch_button(Rect2(at, size), specs[i][0], specs[i][1], specs[i][2], specs[i][3], i < 2 and specs[i][3], specs[i][4])


# hotkey names the keyboard key for the same command; it is shown in the corner, but not on touch screens.
func _touch_button(bounds: Rect2, title: String, detail: String, intent: String, enabled: bool, strong: bool,
		hotkey: String = "") -> void:
	var held = enabled and bounds.has_point(pointer)
	draw_rect(bounds, Color("#2b5063") if held else (Color("#1a3042") if enabled else DEEP))
	draw_rect(bounds, CYAN if strong or held else LINE, false, 2)
	if not hotkey.empty() and not touch:
		_label(bounds.position + Vector2(8, 20), hotkey, 14, CYAN if enabled else Color("#4d6379"))
	var center = bounds.position + bounds.size * 0.5
	var size = 18 if detail.empty() else 25
	var width = _font(size).get_string_size(title).x
	# A long title takes a smaller size rather than touch the border.
	while size > 16 and width > bounds.size.x - 16:
		size -= 2
		width = _font(size).get_string_size(title).x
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
	if state.boss or state.floor == state.depth:
		return "ボス階・対人可能"
	return "隔離区画" if state.floor <= Dungeon.PRIVATE_FLOORS else "対人攻撃可能"


func _xp_text() -> String:
	return "MAX" if state.xp_next == 0 else "%d/%d" % [state.xp, state.xp_next]


func _key(letter: String) -> String:
	return "足元  " if touch else letter + "  "


func _floor_hint() -> String:
	if state.hp <= 0:
		return ""
	if state.shop == state.pos:
		return _key("A") + "売買 パック%d G / 残り%d" % [state.price, state.stock]
	if state.exit == state.pos:
		return _key("D") + "上り階段"
	for item in state.loot:
		if item.pos == state.pos:
			return _key("W") + _loot_name(item)
	if not _adjacent_traps().empty():
		return _key("W") + "隣の罠を解除  成功率%d%%" % (Catalog.disarm_roll(state.dex) / 2)
	if state.boss:
		return "★の敵を倒すと出口が開く"
	return ""


func _draw_equipment() -> void:
	_panel(Rect2(BOARD - Vector2(1, 1), Vector2(750, 574)))
	_label(Vector2(64, 204), "装備", 22, CYAN)
	_label(Vector2(126, 204), "Lv%d  EXP %s   HP %d/%d" % [state.level, _xp_text(), state.hp, state.max_hp], 17, GOLD)
	_label(Vector2(393, 204), "所持品 %d/%d   重量 %d/%d" % [state.bag.size(), Catalog.BAG_LIMIT, state.weight, state.capacity], 17, MUTED)
	_label(Vector2(574, 204), "視%d SP%d/%d" % [state.sight, state.sp, state.max_sp], 15, CYAN)
	_button(Rect2(672, 176, 120, 46), "閉じる", "equipment")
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
		_label(Vector2(x, y), "%s %d" % [stat[0], stat[1]], 16, CYAN, true)
		_label(Vector2(x + 72, y), stat[2], 16)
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
		var allowed = state.str >= Catalog.required_str(id)
		_label(at + Vector2(62, 49), _fit_text(item.desc, 15, 321), 15, MUTED)
		_label(at + Vector2(390, 49), _weight_text(id), 15, MUTED if allowed else RED)
		var x = at.x + 246
		for part in _gear_comparison(id):
			_label(Vector2(x, at.y + 25), part[0], 16, part[1])
			x += _font(16).get_string_size(part[0]).x + 10
		var grow = 10
		_button(Rect2(at + Vector2(528, 11), Vector2(78, 38)).grow_individual(6, grow, 0, grow), "装備", "equip_%d" % i, false, state.hp > 0 and allowed)
		_button(Rect2(at + Vector2(614, 11), Vector2(90, 38)).grow_individual(0, grow, 6, grow), "捨てる", "drop_%d" % i, false, state.hp > 0)


func _draw_equipped(bounds: Rect2, title: String, id: String) -> void:
	draw_rect(bounds, DEEP)
	draw_rect(bounds, CYAN, false)
	var at = bounds.position
	draw_texture_rect(icons[id], Rect2(at + Vector2(8, 6), Vector2(40, 40)), false)
	_label(at + Vector2(56, 21), title, 15, MUTED)
	_label(at + Vector2(98, 21), Catalog.gear(id).name, 17)
	var stats = "攻撃%d  射程%d" % [state.atk, state.range] if id == state.weapon else _gear_stats(id)
	_label(at + Vector2(56, 43), stats + "   重量%d" % Catalog.weight(id), 15, MUTED)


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
			value += Catalog.level_atk(state.level) + (0 if item.fx == "shot" else state.melee)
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
			var info = Catalog.Book.info(actor.kind)
			var text = "%03d [%s] %s%s HP%d/%d 攻%d 防%d AGI%d EXP%d" % [
				actor.kind, info.type, "★" if actor.gate else "", info.name, actor.hp, actor.max_hp,
				actor.power, actor.def, actor.agi, actor.xp]
			return [text, info.skill + "  " + info.desc, RED]
		if actor.id != state.slot:
			return ["P%d %s   Lv%d   HP %d" % [actor.id + 1, _nickname(actor.id), actor.level, actor.hp], "%s（%s）   %s（%s）" % [
				Catalog.gear(actor.weapon).name, _gear_stats(actor.weapon),
				Catalog.gear(actor.armor).name, _gear_stats(actor.armor)], PLAYER_COLORS[actor.id]]
	for item in state.loot:
		if item.pos == tile:
			if item.kind == "gear":
				return ["%s   %s" % [_loot_name(item), _gear_stats(item.gear) + "  " + _weight_text(item.gear)], Catalog.gear(item.gear).desc, GOLD]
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


func _candidate_row(i: int) -> Rect2:
	var bounds = _candidate_bounds()
	var step = 50
	return Rect2(bounds.position + Vector2(14, 45 + step * i), Vector2(bounds.size.x - 28, step - 4))


func _register_candidates() -> void:
	for i in range(candidates.size()):
		actions.append({"bounds": _candidate_row(i), "intent": "candidate_%d" % i})


# The list of targets to choose from, painted on the popup layer above the map.
func _draw_popup() -> void:
	if _choosing_growth():
		_draw_growth()
		return
	if state.empty() or state.finished or equip_open or candidates.empty():
		return
	canvas = popup_layer
	var bounds = _candidate_bounds()
	_panel(bounds)
	_label(bounds.position + Vector2(15, 31), "対象を選択", 20, CYAN)
	for i in range(candidates.size()):
		var width = bounds.size.x - 28
		_button(_candidate_row(i), _fit_text(candidates[i].label, 20, width - 26), "candidate_%d" % i)
	canvas = null


func _choosing_growth() -> bool:
	return not state.empty() and not state.finished and not equip_open and state.hp > 0 and state.get("points", 0) > 0


# The level-up pick: each stat sits where its spoke points on the status chart, under its movement key.
func _draw_growth() -> void:
	canvas = popup_layer
	var bounds = _growth_bounds()
	_panel(bounds)
	_label(bounds.position + Vector2(15, 30), "レベルアップ  上げる能力を選択", 19, GOLD)
	for i in range(GROWTH_STEPS.size()):
		var cell = _growth_cell(GROWTH_STEPS[i])
		var key = STAT_CHART[i][0]
		_button(cell, "", "grow_%d" % i)
		_label(cell.position + Vector2(6, 17), GROWTH_KEYS[i], 13, MUTED, true)
		_label(cell.position + Vector2(30, 28), STAT_CHART[i][1], 18, CYAN, true)
		var value = "%d → %d" % [state[key], state[key] + Catalog.LEVEL_POINTS]
		_label(cell.position + Vector2(round((cell.size.x - _font(15, true).get_string_size(value).x) / 2), 52), value, 15, TEXT, true)
	var middle = _growth_cell(Vector2.ZERO)
	_label(middle.position + Vector2(18, 26), "残り%d" % state.points, 17, GOLD)
	_label(middle.position + Vector2(8, 50), "時間切れで", 13, MUTED)
	_label(middle.position + Vector2(8, 66), "ランダム", 13, MUTED)
	canvas = null


func _growth_bounds() -> Rect2:
	var size = Vector2(3 * 104 + 24, 3 * 76 + 54)
	return Rect2((board + (view * CELL - size) * 0.5).round(), size)


func _growth_cell(direction: Vector2) -> Rect2:
	var bounds = _growth_bounds()
	return Rect2(bounds.position + Vector2(12 + (direction.x + 1) * 104, 46 + (direction.y + 1) * 76), Vector2(100, 72))


func _grow(direction: Vector2) -> void:
	var i = GROWTH_STEPS.find(direction)
	if i < 0 or not _choosing_growth():
		return
	var key = STAT_CHART[i][0]
	session.send_growth(state.number, key)
	# Shown at once; the server's next snapshot confirms it.
	state[key] += Catalog.LEVEL_POINTS
	state.points -= 1
	selection_text = "%s +%d" % [STAT_CHART[i][1], Catalog.LEVEL_POINTS]
	update()
	popup_layer.update()


func _candidate_bounds() -> Rect2:
	var size = Vector2(360, 55 + candidates.size() * 50)
	return Rect2((board + (view * CELL - size) * 0.5).round(), size)


func _draw_results() -> void:
	_label(Vector2(273, 204), "試合結果", 22)
	_panel(Rect2(273, 218, 654, 483))
	var title = "引き分け" if state.winner < 0 else "%s が機密情報を奪取" % state.names[state.winner]
	var title_size = min(39, int(39 * 584 / _font(39).get_string_size(title).x))
	_label(Vector2(308, 283), title, title_size, CYAN)
	_label(Vector2(309, 323), "最高到達階とレベル", 19, MUTED)
	draw_line(Vector2(307, 350), Vector2(893, 350), LINE)
	if state.players.size() > FULL_ROWS:
		# Two columns of eight: seat, name, level, highest floor, and a star for the winner.
		for player in state.players:
			var i = player.id
			var x = 308 + int(i / 8) * 296
			var y = 380 + (i % 8) * 27
			_draw_player_sprite(self, i, Vector2(x, y - 15), 1)
			_label(Vector2(x + 20, y), "P%d" % (i + 1), 15, PLAYER_COLORS[i], true)
			var who = "あなた" if i == state.slot else _nickname(i)
			if who.empty() and player.cpu:
				who = "CPU"
			_label(Vector2(x + 58, y), _fit_text(who, 13, 104), 13, CYAN if i == state.winner else TEXT)
			_label(Vector2(x + 168, y), "Lv%d" % player.level, 14, MUTED, true)
			_label(Vector2(x + 214, y), "%dF" % player.floor, 14, TEXT, true)
			if state.winner == i:
				_label(Vector2(x + 254, y), "勝者", 14, CYAN)
	for player in state.players if state.players.size() <= FULL_ROWS else []:
		var i = player.id
		var y = 394 + i * 49
		_draw_player_sprite(self, i, Vector2(308, y - 22), 2)
		_label(Vector2(352, y), "P%d" % (i + 1), 21, PLAYER_COLORS[i], true)
		_label(Vector2(390, y), _fit_text(_nickname(i), 15, 244), 15, TEXT)
		_label(Vector2(640, y), "あなた" if i == state.slot else ("CPU" if player.cpu else ""), 19, MUTED)
		_label(Vector2(708, y), "Lv%d" % player.level, 20, MUTED, true)
		_label(Vector2(773, y), "%dF" % player.floor, 20, TEXT, true)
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
		facing: Vector2 = Vector2.DOWN, frame: int = 0, tint: Color = Color.white) -> void:
	var size = PLAYER_SPRITE_SIZE * scale
	var bounds = Rect2(position, Vector2(size, size))
	var lineup = state.characters if not state.empty() else _menu_characters()
	_draw_character(canvas, lineup[slot], bounds, facing, frame, tint)


# One of the eight views: a facing is a step to a touching tile, or none at all.
static func _view(facing: Vector2) -> Vector2:
	var view = Vector2(sign(facing.x), sign(facing.y))
	return Vector2.DOWN if view == Vector2.ZERO else view


func _draw_character(canvas: CanvasItem, id: int, bounds: Rect2, facing: Vector2, frame: int,
		tint: Color = Color.white) -> void:
	var texture = player_sprites[id]
	if texture != null:
		var column = PLAYER_FACINGS.find(_view(facing))
		# A sheet without the diagonal columns falls back to the side view.
		if column * PLAYER_SPRITE_SIZE >= texture.get_width():
			column = PLAYER_FACINGS.find(Vector2(_view(facing).x, 0))
		var source = Rect2(Vector2(column, frame) * PLAYER_SPRITE_SIZE,
			Vector2(PLAYER_SPRITE_SIZE, PLAYER_SPRITE_SIZE))
		canvas.draw_texture_rect_region(texture, bounds, source, tint)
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
		tilemap.tile_set.create_tile(id)
		tilemap.tile_set.tile_set_region(id, Rect2(0, 0, CELL, CELL))
	board_view.add_child(tilemap)
	overlay = Node2D.new()
	overlay.connect("draw", self, "_draw_board")
	# Everything on the overlay is drawn in window coordinates.
	overlay.position = -board
	board_view.add_child(overlay)
	popup_layer = Control.new()
	popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_layer.connect("draw", self, "_draw_popup")
	add_child_below_node(board_view, popup_layer)
	tilemap.hide()
	overlay.hide()


# Draws the map and preview tiles in the colors of the current display mode.
func _update_tiles() -> void:
	for id in range(TILE_COLORS.size()):
		tilemap.tile_set.tile_set_texture(id, _tile_texture(id, CELL, session.monochrome))
	# The preview shows the visible wall and floor tiles.
	preview_tiles.clear()
	for id in range(2):
		preview_tiles.append(_tile_texture(id, PREVIEW_CELL, session.monochrome))


func _tile_texture(id: int, size: int, mono: bool = false) -> ImageTexture:
	var colors = MONO_TILE_COLORS[id] if mono else TILE_COLORS[id]
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color("#0d1b2b"))
	image.fill_rect(Rect2(1, 1, size - 2, size - 2), colors[0])
	var inset = 4 if size > LEGEND_CELL else 3
	var line = 2 if size > LEGEND_CELL else 1
	if mono and id == 3:
		image.lock()
		for y in range(1, size - 1):
			for x in range(1, size - 1):
				if (x / line + y / line) % 2 == 0:
					image.set_pixel(x, y, colors[1])
		image.unlock()
	elif id % 2 == 0:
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
	overlay.draw_set_transform_matrix(map_transform)
	for field in state.fields:
		var at = _tile_origin(field.pos)
		if field.kind=="vendor":
			_draw_marker(overlay,at,CELL,GOLD,"shop")
		elif field.kind=="bait":
			_draw_icon({"kind":"gear","gear":"railgun"},at+Vector2(10,10),2)
		else:
			var colors = {"wet":CYAN,"grass":Color.green,"毒":Color.purple,"sleep":Color.blue,"acid":Color.yellow,
				"blast":Color("#ff7a2e")}
			var color = colors.get(field.kind,RED)
			color.a = 0.65 if field.kind=="warning" else (0.5 if field.kind=="blast" else 0.28)
			overlay.draw_rect(Rect2(at,Vector2(CELL,CELL)),color)
	if state.entry != null:
		_draw_marker(overlay, _tile_origin(state.entry), CELL, ENTRY, "in")
	if state.exit != null:
		_draw_marker(overlay, _tile_origin(state.exit), CELL, CYAN if state.visible.has(state.exit) else Color("#437a7c"),
			"gate" if state.floor == state.depth else "up")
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
			sprites[actor.id] = map_transform.xform(_draw_player(actor, elapsed))
	var target_player = -1
	if not attack.empty():
		for actor in state.actors:
			if not actor.npc and actor.pos == tile:
				target_player = actor.id
		if target_player == -1:
			overlay.draw_rect(_actor_hitbox(tile).grow(2), RED, false, 2)
	_draw_sight_mask()
	# Keep text at its normal size as more tiles come into view.
	overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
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


# Covers the board outside the player's sight window: as many rows as the sight reaches above and below,
# and columns in the board's proportion, the part the map used to be zoomed to.
func _draw_sight_mask() -> void:
	var window = _sight_window()
	var whole = Rect2(board, view / map_zoom * CELL).grow(CELL)
	for part in [Rect2(whole.position, Vector2(whole.size.x, window.position.y - whole.position.y)),
			Rect2(whole.position.x, window.end.y, whole.size.x, whole.end.y - window.end.y),
			Rect2(whole.position.x, window.position.y, window.position.x - whole.position.x, window.size.y),
			Rect2(window.end.x, window.position.y, whole.end.x - window.end.x, window.size.y)]:
		if part.size.x > 0 and part.size.y > 0:
			overlay.draw_rect(part, DEEP)


# The unmasked part of the board, in the same coordinates as _tile_origin.
func _sight_window() -> Rect2:
	var half = Vector2(view.x / view.y, 1) * (state.sight + 0.5) * CELL
	var center = board + sight_focus + Vector2(CELL, CELL) * 0.5 - camera
	return Rect2(center - half, half * 2)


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
	if (kind == "gate" or kind == "up") and color != CYAN:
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
	var scale = 2.5 if actor.gate else 2.0
	var view = _view(actor.facing)
	var frames = enemy_sprites[actor.kind].get(view, enemy_sprites[actor.kind][Vector2.DOWN])
	var size = frames[0].get_width() * scale
	var frame = 0
	var attacking = actor.motion == MatchGame.MOTION_ATTACK and elapsed < ATTACK_MOTION_SECONDS
	if actor.pos != actor.from and state.visible.has(actor.from) and elapsed < WALK_MOTION_SECONDS:
		center += ((actor.from - actor.pos) * CELL * (1.0 - elapsed / WALK_MOTION_SECONDS)).round()
	elif attacking and not actor.ranged:
		center += (actor.facing * sin(elapsed / ATTACK_MOTION_SECONDS * PI) * 8).round()
	if attacking:
		frame = 1
	if actor.hurt > 0 and elapsed < FLASH_SECONDS:
		frame = 2
	overlay.draw_circle(center, size * 0.5, Color(1.0, 0.46, 0.53, 0.16))
	var tint = GOLD if actor.gate and frame == 0 else Color.white
	overlay.draw_texture_rect(frames[frame],
		Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), false, tint)
	if attacking and actor.ranged:
		_draw_beam(center, _tile_origin(actor.strike) + Vector2(22, 22), RED)
	if actor.gate:
		overlay.draw_string(_font(15),center+Vector2(-19,-8),"★",GOLD)
	if actor.hp < actor.max_hp or actor.gate:
		var bar = Rect2(_tile_origin(actor.pos) + Vector2(6, 39), Vector2(32, 3))
		overlay.draw_rect(bar, DEEP)
		overlay.draw_rect(Rect2(bar.position, Vector2(32.0 * actor.hp / actor.max_hp, 3)), RED)


func _draw_beam(from: Vector2, to: Vector2, tint: Color) -> void:
	overlay.draw_line(from, to, tint, 5)
	overlay.draw_line(from, to, TEXT, 2)
	overlay.draw_circle(to, 6, tint)


func _draw_hits(actor: Dictionary, elapsed: float) -> void:
	if not actor.npc and actor.leveled and elapsed < LEVEL_UP_SECONDS:
		var top = map_transform.xform(_tile_origin(actor.pos) + Vector2(22, 0)) + Vector2(-30, -16 - 12.0 * elapsed / LEVEL_UP_SECONDS)
		overlay.draw_string(_font(14, true), top + Vector2(1, 1), "LEVEL UP", BG)
		overlay.draw_string(_font(14, true), top, "LEVEL UP", CYAN)
	if actor.hurt <= 0 or elapsed >= DAMAGE_SECONDS:
		return
	var rise = 14.0 * elapsed / DAMAGE_SECONDS
	var at = map_transform.xform(_tile_origin(actor.pos) + Vector2(25, 16 if actor.npc else 25)) - Vector2(0, rise)
	overlay.draw_string(_font(17, true), at + Vector2(1, 1), "-%d" % actor.hurt, BG)
	overlay.draw_string(_font(17, true), at, "-%d" % actor.hurt, GOLD if actor.npc else RED)


func _draw_player(actor: Dictionary, elapsed: float) -> Rect2:
	var scale = 2
	var size = Vector2(PLAYER_SPRITE_SIZE, PLAYER_SPRITE_SIZE) * scale
	var pose = _player_pose(actor, elapsed, scale)
	var at = _tile_origin(actor.pos) + Vector2(22, 22) - size * 0.5 + pose.offset
	_draw_player_sprite(overlay, actor.id, at, scale, player_facing if actor.id == state.slot else actor.facing, pose.frame,
		GHOST_TINT if actor.get("ghost", false) else Color.white)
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
	return float(OS.get_ticks_msec() - received_at + state.turn_ms - state.milliseconds) / 1000.0


# Centers the board on the player, following each step, without scrolling past the edge of the floor.
func _scroll_board() -> void:
	if state.empty() or state.finished:
		return
	var focus = state.pos * CELL
	for actor in state.actors:
		if not actor.npc and actor.id == state.slot and actor.motion == MatchGame.MOTION_WALK:
			focus += _player_pose(actor, _turn_elapsed(), 2).offset
	sight_focus = focus
	# Scale terrain and sprites around the board origin, leaving the HUD unchanged. The scale always fits
	# the widest sight, so it stays put as the sight changes; _draw_sight_mask hides what lies beyond.
	map_zoom = min(1.0, view.y / (2 * Dungeon.MAX_SIGHT + 1))
	map_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * map_zoom)
	map_transform.origin = board * (1.0 - map_zoom)
	var span = view / map_zoom
	var limit = (Vector2(Dungeon.WIDTH, Dungeon.HEIGHT) - span) * CELL
	camera = focus - (span - Vector2.ONE) * 0.5 * CELL
	camera = Vector2(clamp(camera.x, 0, limit.x), clamp(camera.y, 0, limit.y))
	tilemap.scale = Vector2.ONE * map_zoom
	tilemap.position = -camera * map_zoom


func _tile_origin(pos: Vector2) -> Vector2:
	return board + pos * CELL - camera


func _mouse_tile() -> Vector2:
	if not Rect2(board, view * CELL).has_point(pointer):
		return Vector2(-1, -1)
	var point = ((pointer - board) / map_zoom + camera) / CELL
	var tile = Vector2(floor(point.x), floor(point.y))
	# Tiles under the sight mask cannot be pointed at.
	if not _sight_window().has_point(_tile_origin(tile) + Vector2(CELL, CELL) * 0.5):
		return Vector2(-1, -1)
	return tile


func _actor_hitbox(tile: Vector2) -> Rect2:
	return Rect2(_tile_origin(tile), Vector2(CELL, CELL))


func _attack_options(tile: Vector2) -> Array:
	if not map_transform.xform(_actor_hitbox(tile)).has_point(pointer):
		return []
	return _targets_at(tile)


func _targets_at(tile: Vector2) -> Array:
	var result = []
	if not Catalog.reaches(state.cells, state.pos, tile, state.range):
		return result
	for actor in state.actors:
		if actor.pos == tile and actor.attackable:
			result.append({"action": {"kind": "attack", "id": actor.id}, "label": _actor_label(actor)})
	return result


func _actor_label(actor: Dictionary) -> String:
	if actor.npc:
		return "攻撃　%s" % Catalog.Book.info(actor.kind).name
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
	for actor in state.actors:
		if not actor.npc and actor.id == state.slot:
			player_facing = actor.facing
			break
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
	_continue_held_step()
	_sync_fields()
	_sync_board()


func _continue_held_step() -> void:
	if held_step == Vector2.ZERO:
		return
	# A release can go unseen, for example while the window was in the background.
	var pressed = Input.is_mouse_button_pressed(BUTTON_LEFT)
	if not held_by_pointer:
		pressed = Input.is_key_pressed(held_key)
	if not pressed:
		held_step = Vector2.ZERO
		return
	if state.finished or state.hp <= 0 or equip_open or chat_panel.visible or not walk_route.empty() or not candidates.empty():
		return
	# A turn can end the moment the first step is chosen, while the finger is still on the key:
	# only a press held past HOLD_REPEAT_MS walks on, and _process takes that step when it does.
	if OS.get_ticks_msec() - held_since < HOLD_REPEAT_MS:
		held_waiting = true
		return
	_step(held_step)


func _start_hold() -> void:
	held_since = OS.get_ticks_msec()
	held_waiting = false


# Another player may have traded places with this one, or sprung a trap further along the route.
func _needs_new_route() -> bool:
	if not Dungeon.can_step(state.cells, state.pos, walk_route[0]):
		return true
	for trap in state.traps:
		if trap.pos != walk_route.back() and walk_route.has(trap.pos):
			return true
	return false


func _is_lobby_host() -> bool:
	if session.mode != "online" or session.lobby.empty():
		return false
	for i in range(session.lobby.ready.size()):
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
	if event is InputEventKey and not event.pressed and not held_by_pointer and held_step != Vector2.ZERO \
			and event.scancode == held_key:
		held_step = Vector2.ZERO
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_F2:
		get_tree().set_input_as_handled()
		_toggle_monochrome()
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
		elif held_by_pointer or touch:
			if held_by_pointer:
				held_step = Vector2.ZERO
				held_by_pointer = false
			# A short touch acts when the finger leaves; a longer one only showed information.
			if pressed_at > 0 and OS.get_ticks_msec() - pressed_at < LONG_PRESS_MS:
				_tap_board()
			pressed_at = 0
			if touch:
				pointer = NOWHERE
	elif event is InputEventKey and event.pressed and not event.echo:
		if state.empty() or state.finished or state.hp <= 0:
			return
		if event.scancode == KEY_E or (event.scancode == KEY_ESCAPE and equip_open):
			_toggle_equipment()
		elif event.scancode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
			_command(OS.get_scancode_string(event.scancode).to_upper())
		elif not equip_open and STEP_KEYS.has(event.scancode):
			held_by_pointer = false
			held_step = STEP_KEYS[event.scancode]
			_start_hold()
			held_key = event.scancode
			_step(held_step)
		elif not equip_open and event.scancode == KEY_Z:
			_attack_forward()
		elif not equip_open and event.scancode == KEY_X:
			_use_skill()


func _step(direction: Vector2) -> void:
	# While a level-up pick is open, the movement keys pick a stat instead, once per press.
	if _choosing_growth():
		held_step = Vector2.ZERO
		_grow(direction)
		return
	var dest = state.pos + direction
	if not state.cells.get(dest, false):
		return
	if not Dungeon.can_step(state.cells, state.pos, dest):
		player_facing = direction
		selection_text = "壁の角は斜めに抜けられません"
		return
	for actor in state.actors:
		if actor.npc and not actor.dead and actor.pos == dest:
			player_facing = direction
			_choose({"kind": "think"}, "前方に敵  攻撃できます")
			return
	_choose({"kind": "move", "pos": dest}, "移動  1マス")


# Z and the attack button: the nearest target straight ahead, otherwise every target in reach.
func _attack_forward() -> void:
	for distance in range(1, state.range + 1):
		var options = _targets_at(state.pos + player_facing * distance)
		if not options.empty():
			_pick_option(options)
			return
	var options = _targets_in_reach()
	if options.empty():
		selection_text = "射程内に攻撃できる相手がいません"
	else:
		_pick_option(options)


# X and the skill button: the skill acts toward the way the player faces.
func _use_skill() -> void:
	var skill = Catalog.SKILLS[state.skill]
	if skill.get("passive", false):
		selection_text = "%sは自動で発動します  %s" % [skill.name, skill.desc]
		return
	if state.sp < skill.sp:
		selection_text = "SPが足りません  %s SP%d" % [skill.name, skill.sp]
		return
	_choose({"kind": "skill", "dir": _view(player_facing)}, "スキル  %s" % skill.name)


# Targets along the eight lines from the player, nearest first.
func _targets_in_reach() -> Array:
	var options = []
	for distance in range(1, state.range + 1):
		for direction in Dungeon.NEIGHBORS:
			options += _targets_at(state.pos + direction * distance)
	return options


func _press() -> void:
	pressed_at = 0
	target_info = []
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


func _adjacent_traps() -> Array:
	var traps = []
	for trap in state.traps:
		if Dungeon.distance(state.pos, trap.pos) == 1:
			traps.append(trap)
	return traps


func _command(key: String) -> void:
	candidates.clear()
	match key:
		"W":
			var items = []
			for item in state.loot:
				if item.pos == state.pos:
					items.append({"action": {"kind": "pickup", "id": item.id}, "label": _loot_name(item)})
			for trap in _adjacent_traps():
				var delta = trap.pos - state.pos
				var side = {Vector2.UP: "上", Vector2.DOWN: "下", Vector2.LEFT: "左", Vector2.RIGHT: "右"}
				items.append({"action": {"kind": "disarm", "pos": trap.pos},
					"label": "%sの%sを解除 %d%%" % [side[delta], Catalog.TRAPS[trap.kind].name, Catalog.disarm_roll(state.dex) / 2]})
			_pick_option(items)
		"A":
			if state.pos != state.shop:
				return
			var trades = [{"action": {"kind": "buy"}, "label": "購入 回復パック %dG 残%d" % [state.price, state.stock]}]
			for index in range(state.bag.size()):
				var id = state.bag[index]
				trades.append({"action": {"kind": "sell", "index": index, "gear": id},
					"label": "売却 %s %dG" % [Catalog.gear(id).name, Catalog.sell_price(id, state.wil)]})
			if not state.bag.empty():
				trades.append({"action": {"kind": "material"}, "label": "回復パック作成 %d%%" % (Catalog.craft_roll(state.int) / 2)})
			_pick_option(trades)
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
	held_waiting = false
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
	if intent == "monochrome":
		_toggle_monochrome()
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
	if intent == "attack":
		_attack_forward()
		return
	if intent == "skill":
		_use_skill()
		return
	if intent.begins_with("equip_") or intent.begins_with("drop_"):
		_choose_gear(intent.get_slice("_", 0), int(intent.get_slice("_", 1)))
		return
	if intent == "count_down" or intent == "count_up":
		var current = _lobby_count() if session.mode == "online" else player_count
		var value = int(clamp(current + (1 if intent == "count_up" else -1), MatchGame.MIN_PLAYERS, MatchGame.MAX_PLAYERS))
		if session.mode == "online":
			session.set_player_count(value)
		else:
			player_count = value
		return
	if intent == "turn_down" or intent == "turn_up":
		var step = MatchGame.TURN_STEP_SECONDS * (1 if intent == "turn_up" else -1)
		var current = session.lobby.get("turn_seconds", MatchGame.DEFAULT_TURN_SECONDS) if session.mode == "online" else turn_seconds
		var value = int(clamp(current + step, MatchGame.MIN_TURN_SECONDS, MatchGame.MAX_TURN_SECONDS))
		if session.mode == "online":
			session.set_turn_seconds(value)
		else:
			turn_seconds = value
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
	if intent.begins_with("grow_"):
		_grow(GROWTH_STEPS[int(intent.get_slice("_", 1))])
		return
	if intent.begins_with("step_"):
		held_by_pointer = true
		held_step = Dungeon.NEIGHBORS[int(intent.get_slice("_", 1))]
		_start_hold()
		_step(held_step)
		return
	if intent.begins_with("command_"):
		_command(intent.get_slice("_", 1))
		return
	if intent.begins_with("candidate_"):
		var index = int(intent.get_slice("_", 1))
		if index < candidates.size():
			if candidates[index].action.kind == "material":
				candidates.clear()
				for slot in range(state.bag.size()):
					var id = state.bag[slot]
					candidates.append({"action": {"kind": "craft", "index": slot, "gear": id},
						"label": "素材にする  " + Catalog.gear(id).name})
			else:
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
			session.start_solo(local_depth, cpu_level, turn_seconds, player_count)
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
