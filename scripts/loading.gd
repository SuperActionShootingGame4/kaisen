extends Control

# The first scene: makes the sprites a few at a time behind a progress bar, then hands them to main.tscn.
const UiDraw = preload("res://scripts/ui_draw.gd")
const Layout = preload("res://scripts/ui_layout.gd")
# How long to work between two frames. Longer finishes sooner, shorter moves the bar more smoothly.
const WORK_MS = 50
const BAR = Vector2(480, 14)

var art = UiDraw.new()
var total = art.sprites_left()


func _ready() -> void:
	for arg in OS.get_cmdline_args():
		# The dedicated server draws nothing.
		if arg.begins_with("--relay-server"):
			set_process(false)
			call_deferred("_start_game")
			return
	get_tree().set_screen_stretch(SceneTree.STRETCH_MODE_2D, SceneTree.STRETCH_ASPECT_EXPAND, Layout.MENU_SIZE)


func _process(_delta: float) -> void:
	# The first frame only shows the empty bar.
	if Engine.get_frames_drawn() == 0:
		return
	if art.sprites_left() == 0:
		set_process(false)
		_start_game()
		return
	var until = OS.get_ticks_msec() + WORK_MS
	while art.sprites_left() > 0 and OS.get_ticks_msec() < until:
		art.load_sprite()
	update()


func _start_game() -> void:
	var game = load("res://main.tscn").instance()
	game.art = art
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	queue_free()


func _draw() -> void:
	var size = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), UiDraw.BG)
	art.begin(self, [], Vector2.ZERO)
	var at = ((size - BAR) * 0.5).round()
	var done = 1.0 - float(art.sprites_left()) / total
	draw_rect(Rect2(at, BAR), UiDraw.LINE)
	draw_rect(Rect2(at, Vector2(BAR.x * done, BAR.y)), UiDraw.CYAN)
	art.label(at + Vector2(0, 42), "Loading", 18, UiDraw.MUTED, true)
	var percent = "%d%%" % int(done * 100)
	art.label(at + Vector2(BAR.x - art.font(18, true).get_string_size(percent).x, 42), percent, 18, UiDraw.TEXT, true)
