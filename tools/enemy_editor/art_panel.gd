extends VBoxContainer

# The graphics tab: one page for each of the three ways to draw an enemy. Every change goes through
# editor.edit() first, which records the state for undo, and editor.art_changed() afterwards.

const Art = preload("res://scripts/pixel_art.gd")
const Model = preload("res://scripts/enemy_model.gd")
const Canvas = preload("res://tools/enemy_editor/pixel_canvas.gd")
const MODES = [["shape", "形状（自動で描く）"], ["design", "立体デザイン（8方向）"], ["pixels", "ドット絵（手描き）"]]
const SHAPE_KEYS = [["a", "本体"], ["d", "影"], ["h", "明るい面"], ["b", "飾り"], ["e", "目・光"]]
const VIEW_NAMES = ["正面", "右斜め前", "右", "右斜め後ろ", "後ろ"]
const PART_SHAPES = [["box", "箱"], ["ball", "球"], ["cylx", "円柱 左右"], ["cyly", "円柱 上下"],
	["cylz", "円柱 前後"], ["cone", "円すい 上向き"], ["cup", "円すい 下向き"]]
const TONES = ["暗", "中", "明"]
const GLOWS = [["e", "光 e"], ["g", "光 g"], ["w", "光 w"]]
const HUMAN_MATERIALS = [["skin", "肌"], ["top", "胴"], ["arms", "腕"], ["legs", "脚"], ["shoes", "靴"]]
const TOOLS = [["pen", "ペン"], ["erase", "消しゴム"], ["fill", "塗りつぶし"], ["pick", "スポイト"]]
const KEY_POOL = "123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdfhijlmnopqrstuvxyz"
const STARTER = {"name": "", "note": "",
	"materials": [["#2b2f3d", "#6f7787", "#c9d0da"], ["#6b3a12", "#d9822b", "#ffc46b"]],
	"glow": {"e": "#ff3b3b"},
	"parts": [["ball", [0, 5.0, 0], [4.0, 4.0, 4.0], 0], ["box", [1.4, 6.0, 3.6], [0.6, 0.6, 0.4], "e"],
		["box", [-1.4, 6.0, 3.6], [0.6, 0.6, 0.4], "e"], ["box", [0, 0.5, 0], [3.0, 0.5, 3.0], 1]]}

var editor
var mode = OptionButton.new()
var pages = {}
# True while controls are filled in, so that their signals do not count as edits.
var loading = false
# Shape page
var shape = OptionButton.new()
var look = SpinBox.new()
var shape_colors = {}
# Design page
var materials = VBoxContainer.new()
var human = VBoxContainer.new()
var parts = ItemList.new()
var part_form = GridContainer.new()
var part = 0
# Pixel page
var canvas = Canvas.new()
var view = OptionButton.new()
var split_button = Button.new()
var swatches = GridContainer.new()
var ink_picker = ColorPickerButton.new()
var tool_name = "pen"
var ink = "k"


func setup(owner_editor) -> void:
	editor = owner_editor
	name = "グラフィック"
	var row = HBoxContainer.new()
	add_child(row)
	row.add_child(_label("描き方"))
	for item in MODES:
		mode.add_item(item[1])
	mode.connect("item_selected", self, "_mode_selected")
	row.add_child(mode)
	row.add_child(_button("他の敵の絵をコピー…", "_copy_art"))
	pages = {"shape": _shape_page(), "design": _design_page(), "pixels": _pixel_page()}
	for key in pages:
		pages[key].size_flags_vertical = SIZE_EXPAND_FILL
		add_child(pages[key])


# Fills every control in from the selected enemy.
func refresh() -> void:
	loading = true
	var row = editor.row()
	for i in range(MODES.size()):
		pages[MODES[i][0]].visible = row.art == MODES[i][0]
		if row.art == MODES[i][0]:
			mode.select(i)
	match row.art:
		"shape":
			_select(shape, row.shape)
			look.value = row.look
			var palette = Art.EnemyArt.shape_spec(row).palette
			for key in shape_colors:
				shape_colors[key].color = Color(palette[key])
		"design":
			_refresh_design()
		"pixels":
			_refresh_pixels()
	loading = false


# ---- helpers ----

func _label(text: String) -> Label:
	var label = Label.new()
	label.text = text
	return label


func _button(text: String, method: String, binds: Array = []) -> Button:
	var button = Button.new()
	button.text = text
	button.connect("pressed", self, method, binds)
	return button


func _number(low: float, high: float, step: float, method: String, binds: Array) -> SpinBox:
	var box = SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = step
	box.allow_greater = true
	box.allow_lesser = true
	box.connect("value_changed", self, method, binds)
	box.get_line_edit().connect("focus_exited", box, "apply")
	return box


func _color(method: String, binds: Array, color: Color = Color.white) -> ColorPickerButton:
	var button = ColorPickerButton.new()
	button.rect_min_size = Vector2(48, 26)
	button.edit_alpha = false
	button.color = color
	button.connect("color_changed", self, method, binds)
	return button


# Options whose metadata is the value they stand for.
func _options(items: Array, method: String, binds: Array = [], current = null) -> OptionButton:
	var box = OptionButton.new()
	_fill(box, items)
	if current != null:
		_select(box, current)
	box.connect("item_selected", self, method, binds)
	return box


static func _fill(box: OptionButton, items: Array) -> void:
	for item in items:
		box.add_item(item[1])
		box.set_item_metadata(box.get_item_count() - 1, item[0])


static func _select(box: OptionButton, value) -> void:
	for i in range(box.get_item_count()):
		var item = box.get_item_metadata(i)
		if typeof(item) == typeof(value) and item == value:
			box.select(i)
			return


static func _hex(color: Color) -> String:
	return "#" + color.to_html(false)


static func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _scroll(content: Control, width: int = 0) -> ScrollContainer:
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.rect_min_size.x = width
	scroll.scroll_horizontal_enabled = false
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


# ---- choosing how to draw ----

func _mode_selected(index: int) -> void:
	set_mode(MODES[index][0])


# The other pictures of an enemy are kept, so switching back loses nothing.
func set_mode(art: String) -> void:
	if editor.row().art == art:
		return
	editor.edit("art")
	if art == "design" and not editor.store.designs.has(editor.id):
		var design = STARTER.duplicate(true)
		design.name = editor.row().name
		editor.store.designs[editor.id] = design
	elif art == "pixels" and not editor.store.pixels.has(editor.id):
		editor.store.pixels[editor.id] = _current_sprite()
	editor.row().art = art
	part = 0
	editor.art_changed(true)
	refresh()


# The picture as it is now, as the start of a hand-drawn one.
func _current_sprite() -> Dictionary:
	var sprite = editor.sprite(editor.id, true)
	if sprite.empty():
		var spec = Art.EnemyArt.shape_spec(editor.row())
		sprite = {"palette": spec.palette, "views": [spec.rows]}
	sprite = sprite.duplicate(true)
	if not sprite.palette.has("k"):
		sprite.palette["k"] = _hex(Color(Art.OUTLINE))
	return sprite


func _copy_art() -> void:
	editor.pick_enemy("絵をコピーする敵を選ぶ", self, "copy_art")


func copy_art(source: int) -> void:
	if source == editor.id:
		return
	editor.edit("copy_art")
	var from = editor.store.enemies[source]
	for key in ["art", "shape", "look", "colors"]:
		editor.row()[key] = from[key].duplicate() if key == "colors" else from[key]
	if from.art == "design":
		var design = editor.store.designs[source].duplicate(true)
		design.name = editor.row().name
		editor.store.designs[editor.id] = design
	elif from.art == "pixels":
		editor.store.pixels[editor.id] = editor.store.pixels[source].duplicate(true)
	part = 0
	editor.art_changed(true)
	refresh()


# ---- shape ----

func _shape_page() -> Control:
	var page = VBoxContainer.new()
	var grid = GridContainer.new()
	grid.columns = 2
	page.add_child(grid)
	var names = {}
	for id in editor.store.enemies:
		names[editor.store.enemies[id].shape] = true
	var sorted = names.keys()
	sorted.sort()
	var items = []
	for key in sorted:
		items.append([key, key])
	_fill(shape, items)
	shape.connect("item_selected", self, "_shape_selected")
	grid.add_child(_label("形状"))
	grid.add_child(shape)
	look.min_value = 1
	look.max_value = 255
	look.connect("value_changed", self, "_look_changed")
	look.get_line_edit().connect("focus_exited", look, "apply")
	grid.add_child(_label("模様番号"))
	grid.add_child(look)
	for item in SHAPE_KEYS:
		grid.add_child(_label(item[1]))
		var line = HBoxContainer.new()
		shape_colors[item[0]] = _color("_shape_color", [item[0]])
		line.add_child(shape_colors[item[0]])
		line.add_child(_button("自動", "_shape_color_auto", [item[0]]))
		grid.add_child(line)
	page.add_child(_label("模様番号は細部の模様と自動配色を決めます。全方向で同じ絵になります。"))
	return page


func _shape_selected(index: int) -> void:
	editor.edit("shape")
	editor.row().shape = shape.get_item_metadata(index)
	editor.art_changed()


func _look_changed(value: float) -> void:
	if loading:
		return
	editor.edit("look")
	editor.row().look = int(value)
	editor.art_changed()
	refresh()


func _shape_color(color: Color, key: String) -> void:
	editor.edit("color" + key)
	editor.row().colors[key] = _hex(color)
	editor.art_changed()


func _shape_color_auto(key: String) -> void:
	editor.edit("auto" + key)
	editor.row().colors.erase(key)
	editor.art_changed()
	refresh()


# ---- rendered design ----

func _design_page() -> Control:
	var page = HBoxContainer.new()
	var left = VBoxContainer.new()
	left.add_child(_label("材質（番号ごとに暗・中・明の3色）"))
	left.add_child(materials)
	left.add_child(HSeparator.new())
	left.add_child(human)
	page.add_child(_scroll(left, 270))
	var right = VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(_label("パーツ"))
	parts.size_flags_vertical = SIZE_EXPAND_FILL
	parts.connect("item_selected", self, "_part_selected")
	right.add_child(parts)
	var row = HBoxContainer.new()
	for item in [["追加", "_part_add"], ["複製", "_part_copy"], ["左右反転で複製", "_part_mirror"], ["削除", "_part_remove"]]:
		row.add_child(_button(item[0], item[1]))
	right.add_child(row)
	part_form.columns = 4
	right.add_child(part_form)
	var hint = _label("横＝敵から見て左が＋　縦＝足元が0　奥行＝正面が＋　全体で約16")
	hint.autowrap = true
	right.add_child(hint)
	page.add_child(right)
	return page


func _design() -> Dictionary:
	return editor.store.designs[editor.id]


func _material_items(design: Dictionary) -> Array:
	var items = []
	for i in range(design.materials.size()):
		items.append([i, "材質 %d" % (i + 1)])
	for item in GLOWS:
		if design.get("glow", {}).has(item[0]):
			items.append(item)
	return items


func _refresh_design() -> void:
	var design = _design()
	_clear(materials)
	for i in range(design.materials.size()):
		var row = HBoxContainer.new()
		row.add_child(_label("%d" % (i + 1)))
		for j in range(3):
			var button = _color("_material_color", [i, j], Color(design.materials[i][j]))
			button.hint_tooltip = TONES[j]
			row.add_child(button)
		materials.add_child(row)
	var buttons = HBoxContainer.new()
	var add = _button("材質を追加", "_material_add")
	add.disabled = design.materials.size() >= Model.MATERIAL_KEYS.size()
	buttons.add_child(add)
	var remove = _button("最後を削除", "_material_remove")
	remove.disabled = design.materials.size() <= 1
	remove.hint_tooltip = "削除した材質のパーツは材質1になります"
	buttons.add_child(remove)
	materials.add_child(buttons)
	for item in GLOWS:
		var row = HBoxContainer.new()
		var used = design.get("glow", {}).has(item[0])
		var check = CheckBox.new()
		check.text = item[1]
		check.pressed = used
		check.connect("toggled", self, "_glow_toggled", [item[0]])
		row.add_child(check)
		if used:
			row.add_child(_color("_glow_color", [item[0]], Color(design.glow[item[0]])))
		materials.add_child(row)
	_refresh_human(design)
	_refresh_parts(design)


func _refresh_human(design: Dictionary) -> void:
	_clear(human)
	var check = CheckBox.new()
	check.text = "人型の体を使う"
	check.pressed = design.has("human")
	check.connect("toggled", self, "_human_toggled")
	human.add_child(check)
	if not design.has("human"):
		return
	var body = design.human
	var grid = GridContainer.new()
	grid.columns = 2
	human.add_child(grid)
	var defaults = {"arms": body.top, "shoes": body.legs}
	for item in HUMAN_MATERIALS:
		grid.add_child(_label(item[1]))
		grid.add_child(_options(_material_items(design), "_human_option", [grid.get_child_count(), item[0]],
			body.get(item[0], defaults.get(item[0], 0))))
	grid.add_child(_label("目"))
	var eyes = [["", "なし"]]
	for item in GLOWS:
		if design.get("glow", {}).has(item[0]):
			eyes.append(item)
	grid.add_child(_options(eyes, "_human_option", [grid.get_child_count(), "eyes"], body.get("eyes", "w")))
	for item in [["width", "体の幅"], ["height", "身長"], ["head", "頭の大きさ"]]:
		grid.add_child(_label(item[1]))
		var box = _number(0.3, 2.5, 0.05, "_human_number", [item[0]])
		box.value = body.get(item[0], 1.0)
		grid.add_child(box)


func _refresh_parts(design: Dictionary) -> void:
	parts.clear()
	for item in design.parts:
		parts.add_item(_part_text(item))
	part = int(clamp(part, 0, max(0, design.parts.size() - 1)))
	if not design.parts.empty():
		parts.select(part)
		parts.ensure_current_is_visible()
	_refresh_part_form(design)


static func _part_text(item: Array) -> String:
	var title = item[0]
	for option in PART_SHAPES:
		if option[0] == item[0]:
			title = option[1]
	return "%s　位置 %s　大きさ %s　%s" % [title, PoolStringArray(item[1]).join(","), PoolStringArray(item[2]).join(","),
		"光 " + item[3] if typeof(item[3]) == TYPE_STRING else "材質 %d" % (item[3] + 1)]


func _refresh_part_form(design: Dictionary) -> void:
	_clear(part_form)
	if design.parts.empty():
		return
	var was = loading
	loading = true
	var item = design.parts[part]
	part_form.add_child(_label("形"))
	part_form.add_child(_options(PART_SHAPES, "_part_option", [1, 0], item[0]))
	part_form.add_child(_label("材質"))
	part_form.add_child(_options(_material_items(design), "_part_option", [3, 3], item[3]))
	for line in [[1, "位置"], [2, "半径"]]:
		part_form.add_child(_label(line[1] + " 横・縦・奥"))
		for axis in range(3):
			var box = _number(-16.0 if line[0] == 1 else 0.05, 16.0, 0.05, "_part_number", [line[0], axis])
			box.allow_lesser = false
			box.value = item[line[0]][axis]
			part_form.add_child(box)
	loading = was


func _redraw_design() -> void:
	editor.art_changed(true)
	loading = true
	_refresh_design()
	loading = false


func _material_color(color: Color, index: int, tone: int) -> void:
	editor.edit("material%d%d" % [index, tone])
	_design().materials[index][tone] = _hex(color)
	editor.art_changed(true)


func _material_add() -> void:
	editor.edit("material")
	_design().materials.append(_design().materials.back().duplicate())
	_redraw_design()


func _material_remove() -> void:
	editor.edit("material")
	var design = _design()
	design.materials.pop_back()
	_replace_material(design, design.materials.size())
	_redraw_design()


# Parts must not keep a material that is gone.
func _replace_material(design: Dictionary, gone) -> void:
	for item in design.parts:
		if typeof(item[3]) == typeof(gone) and item[3] == gone:
			item[3] = 0
	if design.has("human"):
		for key in ["skin", "top", "arms", "legs", "shoes", "eyes"]:
			if design.human.has(key) and typeof(design.human[key]) == typeof(gone) and design.human[key] == gone:
				design.human[key] = "" if key == "eyes" else 0
		if typeof(gone) == TYPE_STRING and gone == "w" and not design.human.has("eyes"):
			design.human.eyes = ""


func _glow_toggled(on: bool, key: String) -> void:
	if loading:
		return
	editor.edit("glow")
	var design = _design()
	if not design.has("glow"):
		design.glow = {}
	if on:
		design.glow[key] = "#ffffff"
	else:
		design.glow.erase(key)
		_replace_material(design, key)
	_redraw_design()


func _glow_color(color: Color, key: String) -> void:
	editor.edit("glow" + key)
	_design().glow[key] = _hex(color)
	editor.art_changed(true)


func _human_toggled(on: bool) -> void:
	if loading:
		return
	editor.edit("human")
	if on:
		var glow = _design().get("glow", {}).keys()
		_design().human = {"skin": 0, "top": 0, "legs": 0, "eyes": "" if glow.empty() else glow[0]}
	else:
		_design().erase("human")
	_redraw_design()


func _human_option(index: int, child: int, key: String) -> void:
	editor.edit("human" + key)
	var box = human.get_child(1).get_child(child)
	_design().human[key] = box.get_item_metadata(index)
	editor.art_changed(true)


func _human_number(value: float, key: String) -> void:
	if loading:
		return
	editor.edit("human" + key)
	_design().human[key] = value
	editor.art_changed(true)


func _part_selected(index: int) -> void:
	part = index
	_refresh_part_form(_design())


func _part_option(index: int, child: int, field: int) -> void:
	editor.edit("part%d%d" % [part, field])
	_design().parts[part][field] = part_form.get_child(child).get_item_metadata(index)
	_part_changed()


func _part_number(value: float, field: int, axis: int) -> void:
	if loading:
		return
	editor.edit("part%d%d%d" % [part, field, axis])
	_design().parts[part][field][axis] = value
	_part_changed()


func _part_changed() -> void:
	parts.set_item_text(part, _part_text(_design().parts[part]))
	editor.art_changed(true)


func _part_insert(item: Array) -> void:
	var list = _design().parts
	part = int(min(part + 1, list.size()))
	list.insert(part, item)
	_redraw_design()


func _part_add() -> void:
	editor.edit("part")
	_part_insert(["box", [0, 6.0, 0], [1.0, 1.0, 1.0], 0])


func _part_copy() -> void:
	if not _design().parts.empty():
		editor.edit("part")
		_part_insert(_design().parts[part].duplicate(true))


func _part_mirror() -> void:
	if not _design().parts.empty():
		editor.edit("part")
		var item = _design().parts[part].duplicate(true)
		item[1][0] = -item[1][0]
		_part_insert(item)


func _part_remove() -> void:
	if not _design().parts.empty():
		editor.edit("part")
		_design().parts.remove(part)
		_redraw_design()


# ---- hand-drawn pixels ----

func _pixel_page() -> Control:
	var page = HBoxContainer.new()
	page.add_child(canvas)
	canvas.size_flags_vertical = 0
	canvas.connect("stroke_started", self, "_stroke_started")
	canvas.connect("painted", self, "_painted")
	var side = VBoxContainer.new()
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_child(side)
	side.add_child(_label("向き"))
	view.connect("item_selected", self, "_view_selected")
	side.add_child(view)
	split_button.connect("pressed", self, "_split_views")
	side.add_child(split_button)
	var tools = GridContainer.new()
	tools.columns = 2
	var group = ButtonGroup.new()
	for item in TOOLS:
		var button = _button(item[1], "_tool_selected", [item[0]])
		button.toggle_mode = true
		button.group = group
		button.pressed = item[0] == tool_name
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		tools.add_child(button)
	side.add_child(tools)
	var check = CheckBox.new()
	check.text = "左右対称に描く"
	check.connect("toggled", self, "_mirror_toggled")
	side.add_child(check)
	side.add_child(_label("色（e・g・wは攻撃時に光る）"))
	swatches.columns = 6
	side.add_child(_scroll(swatches))
	var row = HBoxContainer.new()
	ink_picker.rect_min_size = Vector2(48, 26)
	ink_picker.edit_alpha = false
	ink_picker.connect("color_changed", self, "_ink_color")
	row.add_child(ink_picker)
	row.add_child(_button("色を追加", "_ink_add"))
	side.add_child(row)
	side.add_child(_button("この色を削除", "_ink_remove"))
	side.add_child(_button("形状・立体から作り直す", "_pixels_reset"))
	return page


func _pixels() -> Dictionary:
	return editor.store.pixels[editor.id]


func _rows() -> Array:
	return _pixels().views[_view_index()]


func _view_index() -> int:
	return int(clamp(view.selected, 0, _pixels().views.size() - 1))


func _refresh_pixels() -> void:
	var sprite = _pixels()
	var index = _view_index()
	view.clear()
	if sprite.views.size() == 1:
		view.add_item("全方向共通")
	else:
		for title in VIEW_NAMES:
			view.add_item(title)
	view.select(int(min(index, view.get_item_count() - 1)))
	split_button.text = "向きごとに描き分ける" if sprite.views.size() == 1 else "正面の絵だけにする"
	if not sprite.palette.has(ink):
		ink = "k"
	_clear(swatches)
	var keys = sprite.palette.keys()
	keys.sort()
	for key in keys:
		var button = Button.new()
		button.rect_min_size = Vector2(30, 28)
		button.text = key
		button.hint_tooltip = "輪郭" if key == "k" else sprite.palette[key]
		var color = Color(sprite.palette[key])
		for state in ["normal", "hover", "pressed"]:
			var style = StyleBoxFlat.new()
			style.bg_color = color
			style.set_border_width_all(3 if key == ink else 0)
			style.border_color = Color("#60e8d6")
			button.add_stylebox_override(state, style)
		for state in ["font_color", "font_color_hover", "font_color_pressed"]:
			button.add_color_override(state, Color.black if color.v > 0.6 else Color.white)
		button.connect("pressed", self, "_ink_selected", [key])
		swatches.add_child(button)
	ink_picker.color = Color(sprite.palette[ink])
	_redraw_canvas()


func _redraw_canvas() -> void:
	canvas.show_rows(_rows(), _pixels().palette)


func _refresh_pixels_silently() -> void:
	loading = true
	_refresh_pixels()
	loading = false


func _view_selected(_index: int) -> void:
	_redraw_canvas()


func _split_views() -> void:
	editor.edit("views")
	var views = _pixels().views
	if views.size() == 1:
		for _i in range(Model.VIEW_ORDER.size() - 1):
			views.append(views[0].duplicate())
	else:
		_pixels().views = [views[0]]
	editor.art_changed()
	_refresh_pixels_silently()


func _tool_selected(key: String) -> void:
	tool_name = key


func _mirror_toggled(on: bool) -> void:
	canvas.mirrored = on
	canvas.update()


func _stroke_started() -> void:
	if tool_name != "pick":
		editor.edit("stroke", true)


func _painted(cell: Vector2, erase: bool) -> void:
	var rows = _rows()
	if tool_name == "pick" and not erase:
		var key = rows[cell.y][cell.x]
		if key != "." and key != ink:
			_ink_selected(key)
		return
	var key = "." if erase or tool_name == "erase" else ink
	var cells = [cell]
	if canvas.mirrored:
		cells.append(Vector2(Model.SIZE - 1 - cell.x, cell.y))
	for target in cells:
		if tool_name == "fill" and not erase:
			_flood(rows, target, key)
		else:
			_put(rows, target, key)
	_redraw_canvas()
	editor.art_changed()


static func _put(rows: Array, cell: Vector2, key: String) -> void:
	var line = rows[cell.y]
	rows[cell.y] = line.substr(0, int(cell.x)) + key + line.substr(int(cell.x) + 1)


static func _flood(rows: Array, start: Vector2, key: String) -> void:
	var old = rows[start.y][start.x]
	if old == key:
		return
	var queue = [start]
	while not queue.empty():
		var cell = queue.pop_back()
		if cell.x < 0 or cell.y < 0 or cell.x >= Model.SIZE or cell.y >= Model.SIZE or rows[cell.y][cell.x] != old:
			continue
		_put(rows, cell, key)
		for step in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			queue.append(cell + step)


func _ink_selected(key: String) -> void:
	ink = key
	# The pressed swatch is rebuilt, so wait until its signal is over.
	call_deferred("_refresh_pixels_silently")


func _ink_color(color: Color) -> void:
	editor.edit("ink" + ink)
	_pixels().palette[ink] = _hex(color)
	editor.art_changed()
	_redraw_canvas()


func _ink_add() -> void:
	for key in KEY_POOL:
		if not _pixels().palette.has(key):
			editor.edit("palette")
			_pixels().palette[key] = _hex(ink_picker.color)
			ink = key
			editor.art_changed()
			_refresh_pixels_silently()
			return


# Pixels of a removed color become the outline color, which always exists.
func _ink_remove() -> void:
	if ink == "k":
		return
	editor.edit("palette")
	for rows in _pixels().views:
		for y in range(rows.size()):
			rows[y] = rows[y].replace(ink, "k")
	_pixels().palette.erase(ink)
	editor.art_changed()
	_refresh_pixels_silently()


func _pixels_reset() -> void:
	editor.edit("reset")
	editor.store.pixels.erase(editor.id)
	var row = editor.row()
	row.art = "design" if editor.store.designs.has(editor.id) else "shape"
	var sprite = _current_sprite()
	row.art = "pixels"
	editor.store.pixels[editor.id] = sprite
	editor.art_changed()
	_refresh_pixels_silently()
