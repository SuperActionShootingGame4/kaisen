extends Control

const ThemeData = preload("res://scripts/ui_theme.gd")
const UiDraw = preload("res://scripts/ui_draw.gd")
const BoardRenderer = preload("res://scripts/board_renderer.gd")
const MenuRenderer = preload("res://scripts/menu_renderer.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const MatchGame = preload("res://scripts/match.gd")
const Session = preload("res://scripts/session.gd")
const Catalog = preload("res://scripts/catalog.gd")
const PixelArt = preload("res://scripts/pixel_art.gd")
const InputHandler = preload("res://scripts/input_handler.gd")
const Action = InputHandler.Action
const ActorAnimation = preload("res://scripts/actor_animation.gd")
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
const BOARD = Vector2(48, 174)
# The board shows this many tiles at once and scrolls with the player across the larger floor.
const VIEW = Vector2.ONE * (2 * Dungeon.MAX_SIGHT + 1)
const MAX_CANDIDATES = 10
const Layout = preload("res://scripts/ui_layout.gd")
const LEAVE_CONFIRM_MS = 3000
const BAG_ROW = Vector2(64, 340)
const BAG_ROW_STEP = 66
# Text on a button that would do nothing now.
const DISABLED_TEXT = Color("#4d6379")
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

var art = UiDraw.new()
var menu = MenuRenderer.new()
var map_renderer = BoardRenderer.new()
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
# Drawn above the map, which is a child of this node and so covers whatever this node draws.
var popup_layer: Control
var camera = Vector2.ZERO
var map_zoom = 1.0
# The player's position on the map in pixels, following the walk, for the sight mask.
var sight_focus = Vector2.ZERO
var map_transform = Transform2D.IDENTITY
var tilemap
var overlay
var equip_open = false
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
	var rng = RandomNumberGenerator.new()
	rng.randomize()
	# The second shared floor has an even number, so the example includes a shop.
	menu.setup(art, Dungeon.generate(rng, Dungeon.PRIVATE_FLOORS + 2), touch, _title())
	player_name_font = art.font(13).duplicate()
	player_name_font.outline_size = 2
	player_name_font.outline_color = ThemeData.BG
	_load_player_sprites()
	for kind in Catalog.Book.DATA:
		art.enemy_sprites[kind] = PixelArt.enemy_views(kind)
	for id in PixelArt.ICONS:
		art.icons[id] = PixelArt.icon(id)
	_create_map()
	map_renderer.setup(art, overlay, player_name_font)
	_create_chat()
	_create_monochrome_filter()
	_update_tiles()
	name_field = _field(Rect2(205, 377, 236, 42), session.player_name, Session.NAME_LIMIT)
	name_field.connect("text_changed", session, "set_player_name")
	name_field.add_font_override("font", art.font(14))
	name_field.placeholder_text = "省略可・最大%d文字" % Session.NAME_LIMIT
	address_field = _field(Rect2(75, 506, 308, 42), "127.0.0.1:24636", 72)
	code_field = _field(Rect2(75, 584, 308, 42), "", 16)
	depth_field = _field(Rect2(143, ThemeData.SOLO_DEPTH_TOP + 34, 83, ThemeData.BUTTON_HEIGHT), str(local_depth), 3)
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
	var playing = _in_match()
	var base = Layout.GAME_SIZE if playing else Layout.MENU_SIZE
	if base != layout_base:
		layout_base = base
		get_tree().set_screen_stretch(SceneTree.STRETCH_MODE_2D, SceneTree.STRETCH_ASPECT_EXPAND, base)
	screen = get_viewport().get_visible_rect().size
	var unit = screen.x / max(1, OS.window_size.x)
	var area = OS.get_window_safe_area() if touch else Rect2()
	safe = Layout.margins(area, OS.window_size.x, unit)
	if playing:
		rect_position = Vector2.ZERO
		rect_size = screen
		var size = view * ThemeData.CELL
		board = Layout.board_origin(screen, safe, size)
		board_view.rect_position = board
		board_view.rect_size = size
		overlay.position = -board
	else:
		# Without a size the engine skips drawing once the top left corner is off the screen.
		rect_size = Vector2(1200, 880)
		rect_position = Layout.menu_origin(screen, not state.empty())
		# Keep the field that is being edited above the on-screen keyboard.
		var keyboard = OS.get_virtual_keyboard_height() * unit
		var field = get_focus_owner()
		if keyboard > 0 and field is LineEdit:
			rect_position.y = min(rect_position.y, screen.y - keyboard - 12 - field.rect_position.y - field.rect_size.y)
	_update_pointer(playing)


func _update_pointer(playing: bool) -> void:
	# A finger only points at something while it is down.
	pointer = get_local_mouse_position() if not touch or Input.is_mouse_button_pressed(BUTTON_LEFT) else InputHandler.NOWHERE
	if not playing or equip_open:
		target_info = []
	elif not touch or (pressed_at > 0 and OS.get_ticks_msec() - pressed_at >= InputHandler.LONG_PRESS_MS):
		target_info = _hover_info(_mouse_tile())


# Draws everything that follows, and its buttons, moved by this offset.
func _shift(offset: Vector2) -> void:
	art.draw_shift = offset
	draw_set_transform(offset, 0, Vector2.ONE)


func _field(bounds: Rect2, initial: String, limit: int, parent: Control = null) -> LineEdit:
	var field = LineEdit.new()
	field.text = initial
	field.max_length = limit
	field.add_font_override("font", art.font(18, true))
	field.add_color_override("font_color", ThemeData.TEXT)
	field.add_color_override("cursor_color", ThemeData.CYAN)
	for theme_name in ["normal", "focus"]:
		var border = StyleBoxFlat.new()
		border.bg_color = ThemeData.DEEP
		border.set_border_width_all(1)
		border.border_color = ThemeData.CYAN if theme_name == "focus" else ThemeData.LINE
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
	style.bg_color = ThemeData.PANEL
	style.border_color = ThemeData.CYAN
	style.set_border_width_all(1)
	chat_panel.add_stylebox_override("panel", style)
	add_child(chat_panel)
	chat_panel.hide()
	var heading = Label.new()
	heading.text = "全員にチャット"
	heading.add_font_override("font", art.font(17))
	heading.rect_position = Vector2(14, 9)
	chat_panel.add_child(heading)
	chat_count = Label.new()
	chat_count.add_font_override("font", art.font(17))
	chat_count.rect_position = Vector2(439, 9)
	chat_panel.add_child(chat_count)
	chat_field = _field(Rect2(12, 44, 364, 46), "", Session.CHAT_LIMIT, chat_panel)
	chat_field.add_font_override("font", art.font(19))
	chat_field.placeholder_text = "メッセージを入力"
	chat_field.connect("text_changed", self, "_update_chat_count")
	chat_field.connect("text_entered", self, "_submit_chat")
	for i in range(2):
		var button = Button.new()
		button.text = "送信" if i == 0 else "閉じる"
		button.add_font_override("font", art.font(18))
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
	chat_panel.rect_position = board + Vector2((view.x * ThemeData.CELL - chat_panel.rect_size.x) / 2, 12)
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
	if _in_match() and state.number == number:
		MatchGame.append_log(state.log, line)
		_wrap_log()


func _draw() -> void:
	if _server_only or session == null:
		return
	actions.clear()
	art.begin(self, actions, pointer)
	draw_rect(Rect2(-rect_position, screen), ThemeData.BG)
	if state.empty():
		menu.lobby = session.lobby
		menu.lineup = session.lobby.characters if session.mode == "online" else session.characters
		menu.host = _is_lobby_host()
		menu.player_count = player_count
		menu.local_depth = local_depth
		menu.cpu_level = cpu_level
		menu.turn_seconds = turn_seconds
		menu.menu_tab = menu_tab
		menu.choosing_character = choosing_character
		menu.draw_menu(session.mode, session.message, session.monochrome, rect_position.y)
	elif state.finished:
		menu.draw_results(state, session.mode == "online")
	else:
		_draw_game()


func _draw_game() -> void:
	draw_rect(Rect2(board - Vector2(1, 1), view * ThemeData.CELL + Vector2(2, 2)), ThemeData.DEEP)
	draw_rect(Rect2(board - Vector2(1, 1), view * ThemeData.CELL + Vector2(2, 2)), ThemeData.LINE, false)
	_draw_status(Layout.status_bounds(board, safe, view * ThemeData.CELL))
	if equip_open:
		# Covers the map and the buttons, but not the health on the left.
		_shift(Layout.equipment_origin(screen, safe) - BOARD + Vector2(1, 1))
		_draw_equipment()
		_shift(Vector2.ZERO)
		return
	_draw_buttons(Layout.controls_bounds(screen, board, safe, view * ThemeData.CELL))
	if _choosing_growth():
		for i in range(GROWTH_STEPS.size()):
			actions.append({"bounds": _growth_cell(GROWTH_STEPS[i]), "intent": "grow_%d" % i})
	elif not candidates.empty():
		_register_candidates()
	popup_layer.update()


func _lobby_count() -> int:
	return session.lobby.get("count", MatchGame.DEFAULT_PLAYERS)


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
	draw_set_transform(art.draw_shift, 0, Vector2.ONE)


func _draw_status(area: Rect2) -> void:
	var x = area.position.x
	var y = area.position.y
	var right = area.end.x
	var remaining = _milliseconds_left()
	var fraction = min(1.0, float(remaining) / state.turn_ms)
	var timer_color = ThemeData.GOLD if fraction < 0.25 else ThemeData.CYAN
	art.label(Vector2(x, y + 30), "%dF" % state.floor, 29, ThemeData.TEXT, true)
	art.label(Vector2(x + 72, y + 30), "/%dF" % state.depth, 14, ThemeData.MUTED, true)
	_draw_timer(Vector2(right, y + 7), clamp((area.size.x - 125) / TIMER_WIDTH, 0.5, 0.75), remaining, timer_color)
	draw_rect(Rect2(x, y + 39, area.size.x, 5), ThemeData.LINE)
	draw_rect(Rect2(x, y + 39, area.size.x * fraction, 5), timer_color)
	art.label(Vector2(x, y + 63), _floor_rule(), 14, ThemeData.RED if state.floor == state.depth else ThemeData.MUTED)
	art.label(Vector2(x + 116, y + 63), "T%d/%d" % [state.turn, state.turn_limit], 13, ThemeData.MUTED, true)
	art.draw_player_sprite(state.characters, self, state.slot, Vector2(x, y + 74), 2)
	art.label(Vector2(x + 36, y + 97), "P%d" % (state.slot + 1), 19, ThemeData.PLAYER_COLORS[state.slot], true)
	art.label(Vector2(x + 72, y + 97), "Lv%d" % state.level, 18, ThemeData.GOLD, true)
	art.label(Vector2(x + 126, y + 97), _xp_text(), 15, ThemeData.MUTED, true)
	art.label(Vector2(x, y + 127), "HP", 17, ThemeData.MUTED, true)
	art.label(Vector2(x + 34, y + 127), "%d / %d" % [state.hp, state.max_hp], 19, ThemeData.TEXT if state.hp * 3 > state.max_hp else ThemeData.RED, true)
	draw_rect(Rect2(x, y + 135, area.size.x, 9), ThemeData.LINE)
	draw_rect(Rect2(x, y + 135, round(area.size.x * state.hp / state.max_hp), 9), ThemeData.CYAN)
	draw_rect(Rect2(x, y + 147, area.size.x, 3), ThemeData.LINE)
	var growth = 1.0 if state.xp_next == 0 else float(state.xp) / state.xp_next
	draw_rect(Rect2(x, y + 147, round(area.size.x * growth), 3), ThemeData.GOLD)
	# Skill points: the number at the right of the HP line, the bar under the experience bar.
	var sp_text = "SP %d" % state.sp
	art.label(Vector2(right - art.font(15, true).get_string_size(sp_text).x, y + 127), sp_text, 15, SP_COLOR, true)
	draw_rect(Rect2(x, y + 152, area.size.x, 3), ThemeData.LINE)
	draw_rect(Rect2(x, y + 152, round(area.size.x * state.sp / state.max_sp), 3), SP_COLOR)
	# Belongings and gear in a column on the left, the eight stats as a chart on the right.
	for part in [["gold", 160, "%d" % state.gold], ["pack", 185, "×%d" % state.packs],
			[state.weapon, 210, "攻%d 射%d" % [state.atk, state.range]],
			[state.armor, 235, "防%d%s" % [state.def, " 隠密" if state.stealth else ""]]]:
		var at = Vector2(x, y + part[1])
		draw_texture_rect(art.icons[part[0]], Rect2(at, Vector2(22, 22)), false)
		art.label(at + Vector2(26, 17), part[2], 15)
	_draw_stat_chart(Vector2(right - 52, y + 212))
	if not target_info.empty() and not equip_open:
		var lines = _paragraph(Vector2(x, y + 278), target_info[0], area.size.x, 16, target_info[2], 3)
		_paragraph(Vector2(x, y + 284 + lines * 21), target_info[1], area.size.x, 15, ThemeData.MUTED, 3)
		_draw_dpad(area)
		return
	var note = _floor_hint() if state.note.empty() else state.note
	if state.hurt > 0:
		note = "被ダメージ %d  %s" % [state.hurt, state.note]
	_paragraph(Vector2(x, y + 278), note, area.size.x, 14, ThemeData.RED if state.hurt > 0 else ThemeData.MUTED, 1)
	draw_line(Vector2(x, y + 286), Vector2(right, y + 286), ThemeData.LINE)
	if state.order.size() > ThemeData.FULL_ROWS:
		var column = floor(area.size.x / 2)
		for i in range(state.order.size()):
			var slot = state.order[i]
			var player = state.players[slot]
			var color = ThemeData.PLAYER_COLORS[slot] if player.alive else ThemeData.MUTED
			var at = Vector2(x + int(i / 8) * column, y + 299 + (i % 8) * 11)
			art.label(at, "P%d" % (slot + 1), 11, color, true)
			art.label(at + Vector2(26, 0), "%dF" % player.floor if player.alive else "脱落", 11, color if player.alive else ThemeData.RED, true)
			if player.alive:
				draw_circle(at + Vector2(column - 10, -4), 3, ThemeData.CYAN if state.decided[slot] else ThemeData.LINE)
	for i in range(state.order.size() if state.order.size() <= ThemeData.FULL_ROWS else 0):
		var slot = state.order[i]
		var player = state.players[slot]
		var color = ThemeData.PLAYER_COLORS[slot] if player.alive else ThemeData.MUTED
		var row = y + 306 + i * 22
		art.draw_player_sprite(state.characters, self, slot, Vector2(x, row - 13), 1)
		art.label(Vector2(x + 19, row), "P%d" % (slot + 1), 15, color, true)
		art.label(Vector2(x + 42, row), art.fit_text(_standings_name(slot), 12, 70), 12, color)
		art.label(Vector2(x + 115, row), "%dF" % player.floor, 12, color, true)
		art.label(Vector2(x + 154, row), "Lv%d" % player.level if player.alive else "脱落", 12, color if player.alive else ThemeData.RED)
		if player.alive:
			draw_circle(Vector2(right - 8, row - 5), 5, ThemeData.CYAN if state.decided[slot] else ThemeData.LINE)
	draw_line(Vector2(x, y + 388), Vector2(right, y + 388), ThemeData.LINE)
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
		draw_line(center, center + spoke * radius, ThemeData.LINE)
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
			ThemeData.GOLD if state[key] >= STAT_CHART_FULL else ThemeData.MUTED, true)
		art.label(Vector2(middle.x - font.get_string_size(value).x / 2, top + 18).round(), value, 10, ThemeData.TEXT, true)
	for ring in rings:
		ring.append(ring[0])
		draw_polyline(PoolVector2Array(ring), ThemeData.LINE)
	var fill = ThemeData.CYAN
	fill.a = 0.35
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, ThemeData.CYAN, 1.5)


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
		var color = ThemeData.CYAN if state.hp > 0 else ThemeData.LINE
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
	_paragraph(area.position + Vector2(0, 66), status if alive else "試合終了まで待機", area.size.x, 17, ThemeData.CYAN, 3)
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
	draw_rect(bounds, Color("#2b5063") if held else (Color("#1a3042") if enabled else ThemeData.DEEP))
	draw_rect(bounds, ThemeData.CYAN if strong or held else ThemeData.LINE, false, 2)
	if not hotkey.empty() and not touch:
		art.label(bounds.position + Vector2(8, 20), hotkey, 14, ThemeData.CYAN if enabled else DISABLED_TEXT)
	var center = bounds.position + bounds.size * 0.5
	var size = 18 if detail.empty() else 25
	var width = art.font(size).get_string_size(title).x
	# A long title takes a smaller size rather than touch the border.
	while size > 16 and width > bounds.size.x - 16:
		size -= 2
		width = art.font(size).get_string_size(title).x
	art.label(center + Vector2(-width * 0.5, 7 if detail.empty() else 2).round(), title, size, ThemeData.TEXT if enabled else DISABLED_TEXT)
	width = art.font(14).get_string_size(detail).x
	art.label(center + Vector2(-width * 0.5, 28).round(), detail, 14, ThemeData.MUTED if enabled else DISABLED_TEXT)
	if enabled:
		actions.append({"bounds": bounds, "intent": intent})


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
	art.panel(Rect2(BOARD - Vector2(1, 1), Vector2(750, 574)))
	art.label(Vector2(64, 204), "装備", 22, ThemeData.CYAN)
	art.label(Vector2(126, 204), "Lv%d  EXP %s   HP %d/%d" % [state.level, _xp_text(), state.hp, state.max_hp], 17, ThemeData.GOLD)
	art.label(Vector2(393, 204), "所持品 %d/%d   重量 %d/%d" % [state.bag.size(), Catalog.BAG_LIMIT, state.weight, state.capacity], 17, ThemeData.MUTED)
	art.label(Vector2(574, 204), "視%d SP%d/%d" % [state.sight, state.sp, state.max_sp], 15, ThemeData.CYAN)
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
		art.label(Vector2(x, y), "%s %d" % [stat[0], stat[1]], 16, ThemeData.CYAN, true)
		art.label(Vector2(x + 72, y), stat[2], 16)
	for i in range(Catalog.BAG_LIMIT):
		var bounds = Rect2(BAG_ROW + Vector2(0, i * BAG_ROW_STEP), Vector2(716, 60))
		draw_rect(bounds, ThemeData.DEEP)
		draw_rect(bounds, ThemeData.LINE, false)
		var at = bounds.position
		if i >= state.bag.size():
			art.label(at + Vector2(62, 36), "空き", 17, ThemeData.LINE)
			continue
		var id = state.bag[i]
		var item = Catalog.gear(id)
		draw_texture_rect(art.icons[id], Rect2(at + Vector2(12, 12), Vector2(36, 36)), false)
		art.label(at + Vector2(62, 25), item.name, 18)
		var allowed = state.str >= Catalog.required_str(id)
		art.label(at + Vector2(62, 49), art.fit_text(item.desc, 15, 321), 15, ThemeData.MUTED)
		art.label(at + Vector2(390, 49), _weight_text(id), 15, ThemeData.MUTED if allowed else ThemeData.RED)
		var x = at.x + 246
		for part in _gear_comparison(id):
			art.label(Vector2(x, at.y + 25), part[0], 16, part[1])
			x += art.font(16).get_string_size(part[0]).x + 10
		var grow = 10
		art.button(Rect2(at + Vector2(528, 11), Vector2(78, 38)).grow_individual(6, grow, 0, grow), "装備", "equip_%d" % i, false, state.hp > 0 and allowed)
		art.button(Rect2(at + Vector2(614, 11), Vector2(90, 38)).grow_individual(0, grow, 6, grow), "捨てる", "drop_%d" % i, false, state.hp > 0)


func _draw_equipped(bounds: Rect2, title: String, id: String) -> void:
	draw_rect(bounds, ThemeData.DEEP)
	draw_rect(bounds, ThemeData.CYAN, false)
	var at = bounds.position
	draw_texture_rect(art.icons[id], Rect2(at + Vector2(8, 6), Vector2(40, 40)), false)
	art.label(at + Vector2(56, 21), title, 15, ThemeData.MUTED)
	art.label(at + Vector2(98, 21), Catalog.gear(id).name, 17)
	var stats = "攻撃%d  射程%d" % [state.atk, state.range] if id == state.weapon else _gear_stats(id)
	art.label(at + Vector2(56, 43), stats + "   重量%d" % Catalog.weight(id), 15, ThemeData.MUTED)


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
		parts.append([text, ThemeData.CYAN if change > 0 else (ThemeData.RED if change < 0 else ThemeData.MUTED)])
	if item.slot == "armor" and (item.stealth or current.stealth):
		parts.append(["隠密" if item.stealth else "隠密なし",
			ThemeData.MUTED if item.stealth == current.stealth else (ThemeData.CYAN if item.stealth else ThemeData.RED)])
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
			return [text, info.skill + "  " + info.desc, ThemeData.RED]
		if actor.id != state.slot:
			return ["P%d %s   Lv%d   HP %d" % [actor.id + 1, art.nickname(state, actor.id), actor.level, actor.hp], "%s（%s）   %s（%s）" % [
				Catalog.gear(actor.weapon).name, _gear_stats(actor.weapon),
				Catalog.gear(actor.armor).name, _gear_stats(actor.armor)], ThemeData.PLAYER_COLORS[actor.id]]
	for item in state.loot:
		if item.pos == tile:
			if item.kind == "gear":
				return ["%s   %s" % [_loot_name(item), _gear_stats(item.gear) + "  " + _weight_text(item.gear)], Catalog.gear(item.gear).desc, ThemeData.GOLD]
			return [_loot_name(item), "HPを%d回復する。" % Catalog.pack_heal(state.max_hp) if item.kind == "pack" else "販売端末で使えるお金。", ThemeData.GOLD]
	for trap in state.traps:
		if trap.pos == tile:
			return [Catalog.TRAPS[trap.kind].name, Catalog.TRAPS[trap.kind].desc, ThemeData.RED]
	return []


# Truncate only the rendered label. The profile and match keep the full name.
func _standings_name(slot: int) -> String:
	if state.players[slot].cpu:
		return "CPU"
	var nickname = art.nickname(state, slot)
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
	if not _in_match() or equip_open or candidates.empty():
		return
	art.begin_popup(popup_layer, pointer)
	var bounds = _candidate_bounds()
	art.panel(bounds)
	art.label(bounds.position + Vector2(15, 31), "対象を選択", 20, ThemeData.CYAN)
	for i in range(candidates.size()):
		var width = bounds.size.x - 28
		art.button(_candidate_row(i), art.fit_text(candidates[i].label, 20, width - 26), "candidate_%d" % i)
	art.begin(self, actions, pointer)


func _choosing_growth() -> bool:
	return _in_match() and not equip_open and state.hp > 0 and state.get("points", 0) > 0


# The level-up pick: each stat sits where its spoke points on the status chart, under its movement key.
func _draw_growth() -> void:
	art.begin_popup(popup_layer, pointer)
	var bounds = _growth_bounds()
	art.panel(bounds)
	art.label(bounds.position + Vector2(15, 30), "レベルアップ  上げる能力を選択", 19, ThemeData.GOLD)
	for i in range(GROWTH_STEPS.size()):
		var cell = _growth_cell(GROWTH_STEPS[i])
		var key = STAT_CHART[i][0]
		art.button(cell, "", "grow_%d" % i)
		art.label(cell.position + Vector2(6, 17), GROWTH_KEYS[i], 13, ThemeData.MUTED, true)
		art.label(cell.position + Vector2(30, 28), STAT_CHART[i][1], 18, ThemeData.CYAN, true)
		var value = "%d → %d" % [state[key], state[key] + Catalog.LEVEL_POINTS]
		art.label(cell.position + Vector2(round((cell.size.x - art.font(15, true).get_string_size(value).x) / 2), 52), value, 15, ThemeData.TEXT, true)
	var middle = _growth_cell(Vector2.ZERO)
	art.label(middle.position + Vector2(18, 26), "残り%d" % state.points, 17, ThemeData.GOLD)
	art.label(middle.position + Vector2(8, 50), "時間切れで", 13, ThemeData.MUTED)
	art.label(middle.position + Vector2(8, 66), "ランダム", 13, ThemeData.MUTED)
	art.begin(self, actions, pointer)


func _growth_bounds() -> Rect2:
	return _centered_on_board(Vector2(3 * 104 + 24, 3 * 76 + 54))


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
	return _centered_on_board(Vector2(360, 55 + candidates.size() * 50))


# A popup of this size in the middle of the map.
func _centered_on_board(size: Vector2) -> Rect2:
	return Rect2((board + (view * ThemeData.CELL - size) * 0.5).round(), size)


func _load_player_sprites() -> void:
	for character in Catalog.CHARACTERS:
		art.player_sprites.append(PixelArt.player_views(character[1]))


func _create_map() -> void:
	board_view = Control.new()
	board_view.rect_position = board
	board_view.rect_size = view * ThemeData.CELL
	board_view.rect_clip_content = true
	board_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board_view)
	tilemap = TileMap.new()
	tilemap.cell_size = Vector2(ThemeData.CELL, ThemeData.CELL)
	tilemap.tile_set = TileSet.new()
	for id in range(ThemeData.TILE_COLORS.size()):
		tilemap.tile_set.create_tile(id)
		tilemap.tile_set.tile_set_region(id, Rect2(0, 0, ThemeData.CELL, ThemeData.CELL))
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
	for id in range(ThemeData.TILE_COLORS.size()):
		tilemap.tile_set.tile_set_texture(id, _tile_texture(id, ThemeData.CELL, session.monochrome))
	# The preview shows the visible wall and floor tiles.
	menu.preview_tiles.clear()
	for id in range(2):
		menu.preview_tiles.append(_tile_texture(id, ThemeData.PREVIEW_CELL, session.monochrome))


func _tile_texture(id: int, size: int, mono: bool = false) -> ImageTexture:
	var colors = ThemeData.MONO_TILE_COLORS[id] if mono else ThemeData.TILE_COLORS[id]
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color("#0d1b2b"))
	image.fill_rect(Rect2(1, 1, size - 2, size - 2), colors[0])
	var inset = 4 if size > ThemeData.LEGEND_CELL else 3
	var line = 2 if size > ThemeData.LEGEND_CELL else 1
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
	if not _in_match():
		return
	var tile = _mouse_tile()
	var attacking = false
	var route = []
	var color = ThemeData.GOLD if walk_blocked else ThemeData.CYAN
	if state.hp > 0 and candidates.empty():
		attacking = not _attack_options(tile).empty()
		if not walk_route.empty():
			route = walk_route
		elif not attacking and _points_to_floor(tile):
			route = _plan_route(tile)
			color = Color(0.38, 0.91, 0.84, 0.64)
	map_renderer.state = state
	map_renderer.board = board
	map_renderer.view = view
	map_renderer.camera = camera
	map_renderer.map_transform = map_transform
	map_renderer.player_facing = player_facing
	map_renderer.draw_board(tile, attacking, route, color, _turn_elapsed(), _sight_window(), log_rows)


# The unmasked part of the board, in the same coordinates as _tile_origin.
func _sight_window() -> Rect2:
	var half = Vector2(view.x / view.y, 1) * (state.sight + 0.5) * ThemeData.CELL
	var center = board + sight_focus + Vector2(ThemeData.CELL, ThemeData.CELL) * 0.5 - camera
	return Rect2(center - half, half * 2)


# Cache wrapped lines when a turn or a chat message arrives.
func _wrap_log() -> void:
	log_rows.clear()
	var font = art.font(15)
	var width = min(480, view.x * ThemeData.CELL - 24)
	for entry in state.log:
		var tint = ThemeData.PLAYER_COLORS[entry.slot] if entry.slot >= 0 else ThemeData.TEXT
		var row = ""
		for ch in entry.text:
			if font.get_string_size(row + ch).x > width:
				log_rows.append([row, tint])
				row = ""
			row += ch
		log_rows.append([row, tint])
	while log_rows.size() > MatchGame.LOG_LINES:
		log_rows.pop_front()


func _turn_elapsed() -> float:
	return float(OS.get_ticks_msec() - received_at + state.turn_ms - state.milliseconds) / 1000.0


# Centers the board on the player, following each step, without scrolling past the edge of the floor.
func _scroll_board() -> void:
	if not _in_match():
		return
	var focus = state.pos * ThemeData.CELL
	var own = _own_actor()
	if not own.empty() and own.motion == Catalog.MOTION_WALK:
		focus += ActorAnimation.player_pose(own, _turn_elapsed(), 2, state.turn, ThemeData.CELL, OS.get_ticks_msec()).offset
	sight_focus = focus
	# Scale terrain and sprites around the board origin, leaving the HUD unchanged. The scale always fits
	# the widest sight, so it stays put as the sight changes; _draw_sight_mask hides what lies beyond.
	map_zoom = min(1.0, view.y / (2 * Dungeon.MAX_SIGHT + 1))
	map_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * map_zoom)
	map_transform.origin = board * (1.0 - map_zoom)
	var span = view / map_zoom
	var limit = (Vector2(Dungeon.WIDTH, Dungeon.HEIGHT) - span) * ThemeData.CELL
	camera = focus - (span - Vector2.ONE) * 0.5 * ThemeData.CELL
	camera = Vector2(clamp(camera.x, 0, limit.x), clamp(camera.y, 0, limit.y))
	tilemap.scale = Vector2.ONE * map_zoom
	tilemap.position = -camera * map_zoom


func _tile_origin(pos: Vector2) -> Vector2:
	return Layout.tile_origin(board, pos, camera)


func _mouse_tile() -> Vector2:
	if not Rect2(board, view * ThemeData.CELL).has_point(pointer):
		return Vector2(-1, -1)
	var point = ((pointer - board) / map_zoom + camera) / ThemeData.CELL
	var tile = Vector2(floor(point.x), floor(point.y))
	# Tiles under the sight mask cannot be pointed at.
	if not _sight_window().has_point(_tile_origin(tile) + Vector2(ThemeData.CELL, ThemeData.CELL) * 0.5):
		return Vector2(-1, -1)
	return tile


func _actor_hitbox(tile: Vector2) -> Rect2:
	return Rect2(_tile_origin(tile), Vector2(ThemeData.CELL, ThemeData.CELL))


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
	return "攻撃　P%d %s" % [actor.id + 1, art.nickname(state, actor.id)]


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
	walk_blocked = _enemy_at(next)
	selection_text = "前方に敵  行動を選択" if walk_blocked else "自動移動  残り%dマス" % walk_route.size()
	if _milliseconds_left() > 0:
		var action = {"kind": "think"} if walk_blocked else {"kind": "move", "pos": next}
		session.send_action(state.number, state.turn, action)


func _stop_walk() -> void:
	walk_route.clear()
	walk_blocked = false


func _milliseconds_left() -> int:
	return int(max(0, state.milliseconds - (OS.get_ticks_msec() - received_at)))


# A match is on the screen: neither the menu nor the results.
func _in_match() -> bool:
	return not state.empty() and not state.finished


# This player's own figure on the map, or an empty dictionary when it is not shown.
func _own_actor() -> Dictionary:
	for actor in state.actors:
		if not actor.npc and actor.id == state.slot:
			return actor
	return {}


func _enemy_at(pos: Vector2) -> bool:
	for actor in state.actors:
		if actor.npc and not actor.dead and actor.pos == pos:
			return true
	return false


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
	var own = _own_actor()
	if not own.empty():
		player_facing = own.facing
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
	depth_field.rect_position.y = ThemeData.LOBBY_DEPTH_TOP + 34 if lobby_host else ThemeData.SOLO_DEPTH_TOP + 34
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
	var show_board = _in_match()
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
	match InputHandler.action(event, chat_panel.visible, state, equip_open):
		Action.RELEASE_KEY:
			if not held_by_pointer and event.scancode == held_key:
				held_step = Vector2.ZERO
		Action.MONOCHROME:
			get_tree().set_input_as_handled()
			_toggle_monochrome()
		Action.CLOSE_CHAT:
			_close_chat()
			get_tree().set_input_as_handled()
		Action.OPEN_CHAT:
			get_tree().set_input_as_handled()
			_open_chat()
		Action.PRESS:
			pointer = get_local_mouse_position()
			_press()
		Action.RELEASE:
			pointer = get_local_mouse_position()
			_release_pointer()
		Action.EQUIPMENT:
			_toggle_equipment()
		Action.COMMAND:
			_command(OS.get_scancode_string(event.scancode).to_upper())
		Action.STEP:
			held_by_pointer = false
			held_step = InputHandler.STEP_KEYS[event.scancode]
			_start_hold()
			held_key = event.scancode
			_step(held_step)
		Action.ATTACK:
			_attack_forward()
		Action.SKILL:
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
	if _enemy_at(dest):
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
	_choose({"kind": "skill", "dir": UiDraw.view(player_facing)}, "スキル  %s" % skill.name)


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
	var intent = InputHandler.button_at(actions, pointer)
	if not intent.empty():
		_on_button(intent)
		get_tree().set_input_as_handled()
		return
	if not _in_match() or state.hp <= 0:
		return
	if not candidates.empty() and _candidate_bounds().has_point(pointer):
		return
	candidates.clear()
	if touch:
		pressed_at = OS.get_ticks_msec()
	else:
		_tap_board()


func _release_pointer() -> void:
	if not held_by_pointer and not touch:
		return
	if held_by_pointer:
		held_step = Vector2.ZERO
		held_by_pointer = false
	if InputHandler.is_tap(pressed_at, OS.get_ticks_msec()):
		_tap_board()
	pressed_at = 0
	if touch:
		pointer = InputHandler.NOWHERE


func _tap_board() -> void:
	if not _in_match() or state.hp <= 0 or equip_open:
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
	if _in_match() and state.hp > 0:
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


# Online the room keeps the setting, through the session's set_<key>; alone the menu keeps it in <key>.
func _set_match_setting(key: String, value: int) -> void:
	if session.mode == "online":
		session.call("set_" + key, value)
	else:
		set(key, value)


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
		_set_match_setting("player_count", int(clamp(current + (1 if intent == "count_up" else -1), MatchGame.MIN_PLAYERS, MatchGame.MAX_PLAYERS)))
		return
	if intent == "turn_down" or intent == "turn_up":
		var step = MatchGame.TURN_STEP_SECONDS * (1 if intent == "turn_up" else -1)
		var current = session.lobby.get("turn_seconds", MatchGame.DEFAULT_TURN_SECONDS) if session.mode == "online" else turn_seconds
		_set_match_setting("turn_seconds", int(clamp(current + step, MatchGame.MIN_TURN_SECONDS, MatchGame.MAX_TURN_SECONDS)))
		return
	if intent.begins_with("cpu_level_"):
		_set_match_setting("cpu_level", int(intent.get_slice("_", 2)))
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
