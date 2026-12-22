extends Control

const ThemeData = preload("res://scripts/ui_theme.gd")
const UiDraw = preload("res://scripts/ui_draw.gd")
const HudRenderer = preload("res://scripts/hud_renderer.gd")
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
const STAT_CHART = HudRenderer.STAT_CHART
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
var hud = HudRenderer.new()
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
	hud.setup(art, touch)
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
	depth_field = _field(Rect2(371, ThemeData.SOLO_DEPTH_TOP - 5, 70, 28), str(local_depth), 3)
	depth_field.add_font_override("font", art.font(16, true))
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
	if menu.sliding.empty():
		return
	if not state.empty():
		menu.sliding = {}
	elif Input.is_mouse_button_pressed(BUTTON_LEFT):
		_move_slide()
	else:
		_end_slide()


func _update_pointer(playing: bool) -> void:
	# A finger only points at something while it is down.
	pointer = get_local_mouse_position() if not touch or Input.is_mouse_button_pressed(BUTTON_LEFT) else InputHandler.NOWHERE
	if not playing or equip_open:
		target_info = []
	elif not touch or (pressed_at > 0 and OS.get_ticks_msec() - pressed_at >= InputHandler.LONG_PRESS_MS):
		target_info = hud.hover_info(state, _mouse_tile())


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
	_sync_board()
	update()


func _update_chat_count(text: String) -> void:
	chat_count.text = "%d / %d文字" % [text.length(), Session.CHAT_LIMIT]


func _open_chat() -> void:
	pressed_at = 0
	held_step = Vector2.ZERO
	_update_chat_count(chat_field.text)
	# Below the turn order.
	chat_panel.rect_position = Vector2(board.x + (view.x * ThemeData.CELL - chat_panel.rect_size.x) / 2,
		hud.standings_bounds(board).end.y + 8)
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
	hud.state = state
	map_renderer.state = state
	map_renderer.player_facing = player_facing
	var own = _own_actor()
	hud.portrait = {} if own.empty() else map_renderer.portrait(own, _turn_elapsed())
	var has_adjacent_trap = not _adjacent_traps().empty()
	hud.draw_status(Layout.status_bounds(board, safe, view * ThemeData.CELL), equip_open)
	hud.draw_messages(Layout.status_bounds(board, safe, view * ThemeData.CELL),
			Layout.controls_bounds(screen, board, safe, view * ThemeData.CELL), selection_text, target_info, has_adjacent_trap)
	if equip_open:
		# Covers the map and the buttons, but not the health on the left or the time.
		hud.draw_turn(_turn_bounds(), _milliseconds_left())
		hud.draw_equipment(Layout.equipment_origin(screen, safe))
		return
	var target_count = _targets_in_reach().size() if state.hp > 0 else 0
	hud.draw_buttons(Layout.controls_bounds(screen, board, safe, view * ThemeData.CELL),
			leave_until, target_count, candidates.empty(), has_adjacent_trap)
	if _choosing_growth():
		for i in range(GROWTH_STEPS.size()):
			actions.append({"bounds": _growth_cell(GROWTH_STEPS[i]), "intent": "grow_%d" % i})
	elif not candidates.empty():
		_register_candidates()
	popup_layer.update()


# The floor, the time and the turn, right under the minimap. The equipment screen ends above them.
func _turn_bounds() -> Rect2:
	map_renderer.board = board
	map_renderer.view = view
	var frame = map_renderer.minimap_frame()
	return Rect2(frame.position.x, frame.end.y, frame.size.x, ThemeData.TURN_HEIGHT)


func _lobby_count() -> int:
	return session.lobby.get("count", MatchGame.DEFAULT_PLAYERS)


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
	art.begin_popup(overlay, pointer)
	hud.state = state
	hud.draw_standings(board)
	hud.draw_turn(_turn_bounds(), _milliseconds_left())
	art.begin(self, actions, pointer)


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


# Keeps the player at the center of the board, following each step, even at the edge of the floor.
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
	camera = focus - (span - Vector2.ONE) * 0.5 * ThemeData.CELL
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
	depth_field.rect_position.y = (ThemeData.LOBBY_DEPTH_TOP if lobby_host else ThemeData.SOLO_DEPTH_TOP) - 5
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
	map_renderer.update_minimap(state.cells, session.monochrome)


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
	hud.touched = pointer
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
					items.append({"action": {"kind": "pickup", "id": item.id}, "label": HudRenderer.loot_name(item)})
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
func _start_slide(key: String) -> void:
	for button in actions:
		if button.intent == "slide_" + key:
			menu.sliding = {"key": key, "bounds": button.bounds, "value": 0}
			_move_slide()
	# The typed height would otherwise stay as it is while its field has the focus.
	if get_focus_owner() is LineEdit:
		get_focus_owner().release_focus()


func _move_slide() -> void:
	menu.sliding.value = MenuRenderer.slider_value(menu.sliding.key, menu.sliding.bounds, pointer.x)
	if menu.sliding.key == "depth":
		depth_field.text = str(menu.sliding.value)


# Set once, on release: online every change goes to the server and out to the whole room.
func _end_slide() -> void:
	var slide = menu.sliding
	menu.sliding = {}
	if slide.key == "depth":
		# A lobby update may have put the old height back into the field.
		depth_field.text = str(slide.value)
		_commit_depth()
	else:
		_set_match_setting(slide.key, slide.value)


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
	if intent.begins_with("slide_"):
		_start_slide(intent.substr(6))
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
