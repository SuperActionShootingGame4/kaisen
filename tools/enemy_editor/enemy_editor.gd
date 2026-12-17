extends Panel

# The enemy editor: a list of all enemies, their parameters in tabs and a preview. Start it with
# ./run.sh --enemy-editor. It changes the source files of the game, which shows the result at its next start.

const Store = preload("res://tools/enemy_editor/enemy_store.gd")
const ArtPanel = preload("res://tools/enemy_editor/art_panel.gd")
const ABILITIES = preload("res://tools/enemy_editor/abilities.gd").ABILITIES
const Picker = preload("res://tools/enemy_editor/picker.gd")
const Art = preload("res://scripts/pixel_art.gd")
const ThemeData = preload("res://scripts/ui_theme.gd")
const Model = preload("res://scripts/enemy_model.gd")

const TYPES = [["生", "生物"], ["機", "機械"], ["電", "電脳"]]
# Number fields: key, label, lowest, highest, explanation.
const STATS = [
	["hp", "HP", 1, 99999, "最大HP"],
	["power", "攻撃力", 0, 9999, "ATK"],
	["def", "防御力", 0, 9999, "DEF　受けるダメージを減らす"],
	["agi", "素早さ", 0, 999, "AGI　攻撃の避けやすさ。20で約10%"],
	["range", "射程", 1, 90, "攻撃が届くマス数。1は隣接だけ"],
	["move", "移動力", 0, 5, "1ターンに動くマス数。0は動かない"]]
const SPAWN = [
	["from", "出現階（開始）", 1, 255, "この階から出現する"],
	["to", "出現階（終了）", 1, 255, "この階まで出現する"],
	["weight", "出現率の重み", 0, 1000, "ほかの敵との比率。標準は10、20なら2倍、0なら抽選に出ない"],
	["fixed", "固定出現数", 0, 10, "開始階に必ず置かれる数"],
	["max", "1階あたりの上限", 0, 10, "固定分を含む最大数。0は上限なし"]]
const DROPS = [
	["xp", "経験値", 0, 99999, "倒した人が得る経験値。召喚された敵は0"],
	["gold_rate", "Gのドロップ率", 0, 100, "%"],
	["gold", "Gの量", 0, 99999, "落とす金額。盗まれたGは率に関係なく全額戻る"],
	["gear", "装備のドロップ率", 0, 100, "%　装備の種類は階層で決まる"]]
const FILTERS = [["all", "すべて"], ["生", "生物"], ["機", "機械"], ["電", "電脳"], ["boss", "ボス"], ["changed", "未保存の変更"]]
const FACINGS = [Vector2(-1, -1), Vector2.UP, Vector2(1, -1), Vector2.LEFT, Vector2.RIGHT, Vector2(-1, 1), Vector2.DOWN, Vector2(1, 1)]
const UNDO_LIMIT = 200
# Changes of one control within this time are undone together.
const UNDO_MERGE_MS = 800

var store = Store.new()
var id = 1
var loading = false
var search = LineEdit.new()
var filter = OptionButton.new()
var list = ItemList.new()
var controls = {}
var ability_button = Button.new()
var spawn_note = Label.new()
var spawn_floor = SpinBox.new()
var spawn_table = Label.new()
var art_panel = ArtPanel.new()
var status = Label.new()
var title = Label.new()
var big = TextureRect.new()
var thumbnails = {}
var poses = []
var facing = Vector2.DOWN
var picker = Picker.new()
var message = AcceptDialog.new()
var quit_dialog = ConfirmationDialog.new()
var pick_target = null
var pick_method = ""
# Undo and redo: copies of one enemy as it was before a change.
var undo_stack = []
var redo_stack = []
var last_tag = ""
var last_edit = 0
# Rendered designs by enemy, and the views of the selected one that still have to be rendered.
var rendered = {}
var waiting_views = []
var preview_stale = false
# Enemies with unsaved changes, kept up to date for the selected one only.
var changed = {}


func _ready():
	OS.set_window_title("Kaisen 敵キャラエディタ")
	get_tree().set_screen_stretch(SceneTree.STRETCH_MODE_DISABLED, SceneTree.STRETCH_ASPECT_IGNORE, Vector2.ZERO)
	get_tree().set_auto_accept_quit(false)
	for key in Art.EnemyArt.Sprites.SPRITES:
		rendered[key] = Art.EnemyArt.Sprites.SPRITES[key]
	_build()
	_fill_list()
	select(1)


func _build() -> void:
	theme = Theme.new()
	var font = DynamicFont.new()
	font.font_data = ThemeData.JP_FONT
	font.size = 15
	theme.default_font = font
	var back = StyleBoxFlat.new()
	back.bg_color = Color("#1b2433")
	add_stylebox_override("panel", back)
	var root = VBoxContainer.new()
	root.set_anchors_and_margins_preset(Control.PRESET_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	add_child(root)
	var bar = HBoxContainer.new()
	root.add_child(bar)
	for item in [["保存 (Ctrl+S)", "save"], ["元に戻す (Ctrl+Z)", "undo"], ["やり直す (Ctrl+Y)", "redo"],
			["この敵を保存時の状態に戻す", "revert"], ["他の敵の値をコピー…", "_copy_values"]]:
		var button = Button.new()
		button.text = item[0]
		button.focus_mode = FOCUS_NONE
		button.connect("pressed", self, item[1])
		bar.add_child(button)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.align = Label.ALIGN_RIGHT
	status.clip_text = true
	bar.add_child(status)
	var columns = HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(columns)
	columns.add_child(_list_column())
	var tabs = TabContainer.new()
	tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	tabs.tab_align = TabContainer.ALIGN_LEFT
	columns.add_child(tabs)
	tabs.add_child(_stats_tab())
	tabs.add_child(_spawn_tab())
	tabs.add_child(_form("ドロップ", DROPS))
	tabs.add_child(art_panel)
	art_panel.setup(self)
	columns.add_child(_preview_column())
	picker.connect("picked", self, "_picked")
	add_child(picker)
	message.window_title = "保存できません"
	add_child(message)
	quit_dialog.window_title = "終了"
	quit_dialog.dialog_text = "保存していない変更があります。"
	quit_dialog.get_ok().text = "保存して終了"
	quit_dialog.get_cancel().text = "編集に戻る"
	quit_dialog.add_button("保存しないで終了", true, "discard")
	quit_dialog.connect("confirmed", self, "_save_and_quit")
	quit_dialog.connect("custom_action", self, "_discard_and_quit")
	add_child(quit_dialog)


func _list_column() -> Control:
	var box = VBoxContainer.new()
	box.rect_min_size.x = 260
	search.placeholder_text = "番号・名前・技で検索"
	search.clear_button_enabled = true
	search.connect("text_changed", self, "_filter_changed")
	box.add_child(search)
	for item in FILTERS:
		filter.add_item(item[1])
	filter.connect("item_selected", self, "_filter_changed")
	box.add_child(filter)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2(32, 32)
	list.connect("item_selected", self, "_list_selected")
	box.add_child(list)
	return box


func _preview_column() -> Control:
	var box = VBoxContainer.new()
	box.rect_min_size.x = 190
	title.autowrap = true
	title.rect_min_size = Vector2(190, 44)
	box.add_child(title)
	big.rect_min_size = Vector2(184, 184)
	big.expand = true
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(big)
	var caption = Label.new()
	caption.text = "向き（押すと拡大）"
	box.add_child(caption)
	var grid = GridContainer.new()
	grid.columns = 3
	for direction in FACINGS:
		if direction == Vector2.RIGHT:
			grid.add_child(Control.new())
		var button = Button.new()
		button.rect_min_size = Vector2(58, 54)
		button.focus_mode = FOCUS_NONE
		button.connect("pressed", self, "_facing_selected", [direction])
		thumbnails[direction] = button
		grid.add_child(button)
	box.add_child(grid)
	caption = Label.new()
	caption.text = "攻撃時　／　被弾時"
	box.add_child(caption)
	var row = HBoxContainer.new()
	for _i in range(2):
		var picture = TextureRect.new()
		picture.rect_min_size = Vector2(92, 92)
		picture.expand = true
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		poses.append(picture)
		row.add_child(picture)
	box.add_child(row)
	return box


func _form(tab_name: String, fields: Array) -> VBoxContainer:
	var page = VBoxContainer.new()
	page.name = tab_name
	var grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = 3
	grid.add_constant_override("hseparation", 14)
	grid.add_constant_override("vseparation", 8)
	page.add_child(grid)
	for field in fields:
		var box = SpinBox.new()
		box.min_value = field[2]
		box.max_value = field[3]
		box.connect("value_changed", self, "_number_changed", [field[0]])
		# A SpinBox takes over typed text one frame after losing the focus, when another enemy may be shown.
		box.get_line_edit().connect("focus_exited", box, "apply")
		_add_field(grid, field[0], field[1], box, field[4])
	return page


func _add_field(grid: Control, key: String, label: String, control: Control, hint: String) -> void:
	var name_label = Label.new()
	name_label.text = label
	grid.add_child(name_label)
	control.rect_min_size.x = max(control.rect_min_size.x, 130)
	grid.add_child(control)
	var hint_label = Label.new()
	hint_label.text = hint
	hint_label.add_color_override("font_color", ThemeData.MUTED)
	grid.add_child(hint_label)
	controls[key] = control


func _text_field(grid: Control, key: String, label: String, hint: String) -> void:
	var box = LineEdit.new()
	box.rect_min_size.x = 400
	box.connect("text_changed", self, "_text_changed", [key])
	_add_field(grid, key, label, box, hint)


func _check_field(grid: Control, key: String, label: String, hint: String) -> void:
	var box = CheckBox.new()
	box.connect("toggled", self, "_check_changed", [key])
	_add_field(grid, key, label, box, hint)


func _stats_tab() -> Control:
	var page = VBoxContainer.new()
	page.name = "ステータス"
	var names = GridContainer.new()
	names.columns = 3
	page.add_child(names)
	_text_field(names, "name", "名前", "")
	var species = OptionButton.new()
	for item in TYPES:
		species.add_item(item[1])
	species.connect("item_selected", self, "_type_changed")
	_add_field(names, "type", "種別", species, "")
	var numbers = _form("能力", STATS)
	page.add_child(numbers)
	var grid = numbers.get_node("Grid")
	_check_field(grid, "hidden", "最初は見えない", "近づくか発見されるまで姿を隠す")
	_check_field(grid, "boss", "ボス", "自分の番号と同じ階の出口を守る")
	page.add_child(HSeparator.new())
	var skill = GridContainer.new()
	skill.columns = 3
	page.add_child(skill)
	ability_button.clip_text = true
	ability_button.rect_min_size.x = 400
	ability_button.align = Button.ALIGN_LEFT
	ability_button.connect("pressed", self, "_choose_ability")
	_add_field(skill, "ability", "特殊能力", ability_button, "")
	_text_field(skill, "skill", "技の表示名", "")
	_text_field(skill, "desc", "技の説明文", "")
	return page


func _spawn_tab() -> Control:
	var page = _form("出現", SPAWN)
	spawn_note.autowrap = true
	page.add_child(spawn_note)
	page.add_child(HSeparator.new())
	var row = HBoxContainer.new()
	var label = Label.new()
	label.text = "階を指定して構成を確認"
	row.add_child(label)
	spawn_floor.min_value = 1
	spawn_floor.max_value = 255
	spawn_floor.suffix = "F"
	spawn_floor.connect("value_changed", self, "_spawn_floor_changed")
	row.add_child(spawn_floor)
	page.add_child(row)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(spawn_table)
	page.add_child(scroll)
	return page


# ---- the list ----

func row() -> Dictionary:
	return store.enemies[id]


func _fill_list() -> void:
	var kind = FILTERS[filter.selected][0]
	list.clear()
	for number in store.enemies:
		var data = store.enemies[number]
		if kind in ["生", "機", "電"] and data.type != kind or kind == "boss" and not data.boss \
				or kind == "changed" and not changed.has(number):
			continue
		var text = "%03d %s %s" % [number, data.name, data.skill]
		if not search.text.empty() and text.findn(search.text) < 0:
			continue
		list.add_item("", _icon(number))
		var index = list.get_item_count() - 1
		list.set_item_metadata(index, number)
		_mark(index, number)
		if number == id:
			list.select(index)
			list.ensure_current_is_visible()


func _mark(index: int, number: int) -> void:
	var data = store.enemies[number]
	list.set_item_text(index, "%s%03d %s%s" % ["● " if changed.has(number) else "", number, "★" if data.boss else "", data.name])
	list.set_item_tooltip(index, "%s　%s" % [data.skill, data.desc])
	list.set_item_custom_fg_color(index, ThemeData.GOLD if changed.has(number) else ThemeData.TEXT)


func _icon(number: int) -> Texture:
	var picture = sprite(number)
	if picture.empty():
		return Art.build(Art.EnemyArt.shape_spec(store.enemies[number]))
	return Art.build({"rows": picture.views[0], "palette": picture.palette})


func _filter_changed(_value) -> void:
	_fill_list()


func _list_selected(index: int) -> void:
	select(list.get_item_metadata(index))


func select(number: int) -> void:
	id = number
	last_tag = ""
	waiting_views = []
	spawn_floor.value = row().from
	_refresh()


# Shows the selected enemy in every control.
func _refresh() -> void:
	loading = true
	var data = row()
	for key in controls:
		var control = controls[key]
		if control is SpinBox:
			control.value = data[key]
		elif control is LineEdit:
			# Setting the text would move the caret while typing.
			if control.text != data[key]:
				control.text = data[key]
		elif control is CheckBox:
			control.pressed = data[key]
	for i in range(TYPES.size()):
		if TYPES[i][0] == data.type:
			controls.type.select(i)
	ability_button.text = _ability_text(data.ability)
	loading = false
	if data.art == "design" and not rendered.has(id):
		waiting_views = Model.VIEW_ORDER.duplicate()
	art_panel.refresh()
	_refresh_spawn()
	_refresh_preview()
	_refresh_status()


func _refresh_status(text: String = "") -> void:
	title.text = "%03d %s" % [id, row().name]
	if store.is_changed(id):
		changed[id] = true
	else:
		changed.erase(id)
	for i in range(list.get_item_count()):
		if list.get_item_metadata(i) == id:
			_mark(i, id)
	status.text = text if text != "" else ("" if changed.empty() else "未保存 %d体" % changed.size())


# ---- changes and undo ----

func _snapshot(number: int) -> Dictionary:
	return {"id": number, "enemy": store.enemies[number].duplicate(true),
		"design": store.designs[number].duplicate(true) if store.designs.has(number) else null,
		"pixels": store.pixels[number].duplicate(true) if store.pixels.has(number) else null,
		"rendered": rendered.get(number)}


# Call before a change. tag names the control: a series of quick changes of one control is one step.
func edit(tag: String, separate: bool = false) -> void:
	var now = OS.get_ticks_msec()
	if separate or tag != last_tag or now - last_edit > UNDO_MERGE_MS:
		undo_stack.append(_snapshot(id))
		if undo_stack.size() > UNDO_LIMIT:
			undo_stack.pop_front()
	redo_stack.clear()
	last_tag = tag
	last_edit = now


# A number being typed counts once its box loses the focus.
func _finish_typing() -> void:
	var focus = get_focus_owner()
	if focus is LineEdit:
		focus.release_focus()


func undo() -> void:
	_finish_typing()
	_step(undo_stack, redo_stack)


func redo() -> void:
	_step(redo_stack, undo_stack)


func _step(from: Array, to: Array) -> void:
	if from.empty():
		return
	var state = from.pop_back()
	to.append(_snapshot(state.id))
	store.enemies[state.id] = state.enemy
	for pair in [[store.designs, state.design], [store.pixels, state.pixels], [rendered, state.rendered]]:
		if pair[1] == null:
			pair[0].erase(state.id)
		else:
			pair[0][state.id] = pair[1]
	select(state.id)
	_fill_list()


func revert() -> void:
	_finish_typing()
	if store.is_changed(id):
		edit("revert", true)
		store.revert(id)
		rendered.erase(id)
		select(id)
		_fill_list()


func _number_changed(value: float, key: String) -> void:
	if loading:
		return
	edit(key)
	row()[key] = int(value)
	_after_value()


func _text_changed(text: String, key: String) -> void:
	if loading:
		return
	edit(key)
	row()[key] = text
	if key == "name" and store.designs.has(id):
		store.designs[id].name = text
	_after_value()


func _check_changed(on: bool, key: String) -> void:
	if loading:
		return
	edit(key)
	row()[key] = on
	_after_value()
	if key == "boss":
		# A shape picture carries extra marks for a boss.
		art_changed()


func _type_changed(index: int) -> void:
	edit("type")
	row().type = TYPES[index][0]
	_after_value()


func _after_value() -> void:
	_refresh_spawn()
	_refresh_status()


# ---- special abilities and copying ----

func _ability_text(number: int) -> String:
	return "%03d %s　%s" % ([number] + ABILITIES[number]) if ABILITIES.has(number) else "なし"


func _choose_ability() -> void:
	var items = [[0, "なし"]]
	for number in ABILITIES:
		items.append([number, _ability_text(number)])
	_ask("特殊能力を選ぶ", items, row().ability, self, "set_ability")


# The shown name and text follow the effect; they can be rewritten afterwards.
func set_ability(number: int) -> void:
	edit("ability", true)
	row().ability = number
	row().skill = ABILITIES[number][0] if number > 0 else ""
	row().desc = ABILITIES[number][1] if number > 0 else ""
	_refresh()


func pick_enemy(caption: String, target: Object, method: String) -> void:
	var items = []
	for number in store.enemies:
		items.append([number, "%03d %s" % [number, store.enemies[number].name]])
	_ask(caption, items, -1, target, method)


func _ask(caption: String, items: Array, current: int, target: Object, method: String) -> void:
	pick_target = target
	pick_method = method
	picker.ask(caption, items, current)


func _picked(number: int) -> void:
	pick_target.call(pick_method, number)


func _copy_values() -> void:
	pick_enemy("ステータスとドロップをコピーする敵を選ぶ", self, "copy_values")


func copy_values(source: int) -> void:
	edit("copy_values", true)
	for key in ["type", "hidden", "ability", "skill", "desc"]:
		row()[key] = store.enemies[source][key]
	for field in STATS + DROPS:
		row()[field[0]] = store.enemies[source][field[0]]
	_refresh()


# ---- appearance ----

func _refresh_spawn() -> void:
	var data = row()
	for field in SPAWN:
		controls[field[0]].editable = not data.boss
	var lines = []
	if data.boss:
		lines.append("ボスは%dFの出口に1体だけ出現します。下の欄の値は使いません。" % id)
	else:
		var last = int(min(data.to, data.from + 23))
		for number in range(data.from, last + 1):
			lines.append("%dF %.2f" % [number, store.expected(id, number)])
		if data.to > last:
			lines.append("…")
		lines = ["1階あたりの平均出現数（ボスを除く）\n" + PoolStringArray(lines).join("　")] if not lines.empty() else []
	if id == 254:
		lines.append("254Fでは設定に関係なく、出口に2体出現します。")
	lines.append("試合の最上階では、その階と同じ番号の敵が出口を守ります。")
	spawn_note.text = PoolStringArray(lines).join("\n")
	_spawn_floor_changed(spawn_floor.value)


func _spawn_floor_changed(value: float) -> void:
	var number = int(value)
	var table = Store.Book.spawn_table(number, store.enemies)
	var lines = ["%dF　合計%d体%s" % [number, Store.floor_count(number), "　＋ボス" if store.enemies[number].boss else ""]]
	for entry in table.pool:
		lines.append("%03d %s　平均%.2f体%s" % [entry[0], store.enemies[entry[0]].name, store.expected(entry[0], number),
			"（固定%d）" % table.fixed.count(entry[0]) if entry[0] in table.fixed else ""])
	spawn_table.text = PoolStringArray(lines).join("\n")


# ---- the picture ----

# The finished picture of an enemy with its unsaved changes; empty for a shape. complete renders what is missing.
func sprite(number: int, complete: bool = false) -> Dictionary:
	match store.enemies[number].art:
		"pixels":
			return store.pixels[number]
		"design":
			if not rendered.has(number) or (complete and number == id and not waiting_views.empty()):
				rendered[number] = Store.render(store.designs[number])
				if number == id:
					waiting_views = []
			return rendered[number]
	return {}


# Call after a change to the picture. model tells that the parts of the design have to be rendered again.
func art_changed(model: bool = false) -> void:
	if model and row().art == "design":
		if not rendered.has(id):
			rendered[id] = Store.render(store.designs[id])
		# The view on display first; the others follow, one per frame.
		waiting_views = Model.VIEW_ORDER.duplicate()
		var shown = _view_of(facing)
		waiting_views.erase(shown)
		waiting_views.push_front(shown)
	else:
		preview_stale = true
	_refresh_status()


static func _view_of(direction: Vector2) -> String:
	return {Vector2(0, 1): "front", Vector2(1, 1): "front_right", Vector2(1, 0): "right", Vector2(1, -1): "back_right",
		Vector2(0, -1): "back"}[Vector2(abs(direction.x), direction.y)]


func _process(_delta):
	if not waiting_views.empty() and row().art == "design":
		var name_of_view = waiting_views.pop_front()
		# A new dictionary: the old one may belong to an undo step.
		var design = store.designs[id]
		var views = rendered[id].views.duplicate()
		views[Model.VIEW_ORDER.find(name_of_view)] = Model.render(design, name_of_view)
		rendered[id] = {"palette": Model.palette(design), "views": views}
		preview_stale = true
	if preview_stale:
		preview_stale = false
		_refresh_preview()
		for i in range(list.get_item_count()):
			if list.get_item_metadata(i) == id:
				list.set_item_icon(i, _icon(id))


func _refresh_preview() -> void:
	var picture = sprite(id)
	var views = Art.shape_views(row()) if picture.empty() else Art.sprite_views(picture)
	for direction in thumbnails:
		thumbnails[direction].icon = views[direction][0]
	big.texture = _sharp(views[facing][0])
	for i in range(poses.size()):
		poses[i].texture = _sharp(views[facing][i + 1])


# The game's textures have mipmaps; enlarged pixels look cleaner without any filter.
static func _sharp(texture: ImageTexture) -> ImageTexture:
	var image = texture.get_data()
	image.clear_mipmaps()
	var result = ImageTexture.new()
	result.create_from_image(image, 0)
	return result


func _facing_selected(direction: Vector2) -> void:
	facing = direction
	_refresh_preview()


# ---- saving ----

func save() -> bool:
	_finish_typing()
	var count = changed.size()
	if count == 0:
		_refresh_status("変更はありません")
		return true
	var errors = store.save()
	if not errors.empty():
		if errors.size() > 12:
			errors = errors.slice(0, 11) + ["ほか%d件" % (errors.size() - 12)]
		message.dialog_text = PoolStringArray(errors).join("\n")
		message.popup_centered()
		return false
	last_tag = ""
	changed = {}
	_fill_list()
	_refresh_status("%d体を保存しました。次にゲームを起動すると反映されます" % count)
	return true


func _unhandled_key_input(event):
	if not event.pressed or not event.command:
		return
	match event.scancode:
		KEY_S:
			save()
		KEY_Z:
			if event.shift:
				redo()
			else:
				undo()
		KEY_Y:
			redo()


func _notification(what):
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		_finish_typing()
		if changed.empty():
			get_tree().quit()
		else:
			quit_dialog.popup_centered()


func _save_and_quit() -> void:
	if save():
		get_tree().quit()


func _discard_and_quit(_action: String) -> void:
	get_tree().quit()
