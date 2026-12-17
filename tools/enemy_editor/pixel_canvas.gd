extends Control

# The enlarged picture of one view that is drawn on with the mouse. It only reports strokes; the art panel
# changes the rows. Left button uses the current tool, right button erases.

signal stroke_started
signal painted(cell, erase)

const SIZE = preload("res://scripts/enemy_model.gd").SIZE
const ZOOM = 9

var rows = []
var palette = {}
var mirrored = false
var button = 0
var last = Vector2(-1, -1)


func _init():
	rect_min_size = Vector2.ONE * SIZE * ZOOM
	mouse_default_cursor_shape = CURSOR_CROSS


func show_rows(new_rows: Array, colors: Dictionary) -> void:
	rows = new_rows
	palette = colors
	update()


func _draw():
	draw_rect(Rect2(Vector2.ZERO, rect_min_size), Color("#101524"))
	for y in range(rows.size()):
		for x in range(SIZE):
			var key = rows[y][x]
			var area = Rect2(x * ZOOM, y * ZOOM, ZOOM, ZOOM)
			if key != ".":
				draw_rect(area, Color(palette.get(key, "#ff00ff")))
			elif (x + y) % 2 == 0:
				draw_rect(area, Color("#182033"))
	for i in range(0, SIZE + 1, 2):
		var shade = Color(1, 1, 1, 0.05)
		draw_line(Vector2(i * ZOOM, 0), Vector2(i * ZOOM, SIZE * ZOOM), shade)
		draw_line(Vector2(0, i * ZOOM), Vector2(SIZE * ZOOM, i * ZOOM), shade)
	var middle = Color(0.38, 0.91, 0.84, 0.7 if mirrored else 0.2)
	draw_line(Vector2(SIZE * ZOOM / 2, 0), Vector2(SIZE * ZOOM / 2, SIZE * ZOOM), middle)


func _gui_input(event):
	if event is InputEventMouseButton and event.button_index in [BUTTON_LEFT, BUTTON_RIGHT]:
		if event.pressed and button == 0:
			button = event.button_index
			last = (event.position / ZOOM).floor()
			emit_signal("stroke_started")
			_paint(last)
		elif not event.pressed and event.button_index == button:
			button = 0
		accept_event()
	elif event is InputEventMouseMotion and button != 0:
		# Fast movement skips cells, so the line between two events is filled in.
		var cell = (event.position / ZOOM).floor()
		var steps = int(max(abs(cell.x - last.x), abs(cell.y - last.y)))
		for i in range(1, steps + 1):
			_paint(last.linear_interpolate(cell, float(i) / steps).round())
		last = cell


func _paint(cell: Vector2) -> void:
	if Rect2(0, 0, SIZE, SIZE).has_point(cell):
		emit_signal("painted", cell, button == BUTTON_RIGHT)
