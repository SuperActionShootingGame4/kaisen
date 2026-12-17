# The enemy editor: writing back the data files, the checks before saving, and edits made through its screen.
extends SceneTree

const Store = preload("res://tools/enemy_editor/enemy_store.gd")
const Book = preload("res://scripts/bestiary.gd")
const Art = preload("res://scripts/pixel_art.gd")
const ROOT = "user://editor_test/"


func _init():
	call_deferred("_run")


func read(path: String) -> String:
	var file = File.new()
	assert(file.open(path, File.READ) == OK)
	return file.get_as_text()


func load_table(path: String, constant: String) -> Dictionary:
	var script = GDScript.new()
	script.source_code = read(path)
	assert(script.reload() == OK)
	return script.get_script_constant_map()[constant]


# Lines that differ between two texts of equal length.
func changed_lines(before: String, after: String) -> int:
	var a = before.split("\n")
	var b = after.split("\n")
	assert(a.size() == b.size())
	var count = 0
	for i in range(a.size()):
		count += int(a[i] != b[i])
	return count


func copy_sources() -> void:
	var dir = Directory.new()
	for folder in ["scripts", "document"]:
		dir.make_dir_recursive(ROOT + folder)
	for path in Store.CONSTANTS:
		assert(dir.copy("res://" + path, ROOT + path) == OK)
	var file = File.new()
	file.open(ROOT + Store.BOOK_PATH, File.WRITE)
	file.store_string("[生] 生物 1種、[機] 機械 1種、[電] 電脳 1種。\n| 026 | 旧 | 生 | 1 | 1 | 1 | 1 | x |\n| 027 | 旧 | 生 | 1 | 1 | 1 | 1 | x |\n")
	file.close()


func _run():
	test_unchanged_entries()
	test_save()
	test_problems()
	test_spawning()
	test_screen()
	print("Enemy editor OK")
	quit()


# Writing an entry that did not change must give the same text.
func test_unchanged_entries() -> void:
	var store = Store.new()
	assert(store.problems().empty())
	assert(store.changed_ids().empty())
	var data = {}
	for id in store.enemies:
		data[id] = "\t%d: %s," % [id, Store.literal(store.enemies[id])]
	var text = read("res://" + Store.DATA_PATH)
	assert(Store.replace_entries(text, data) == text)
	var designs = {}
	var sprites = {}
	for id in store.designs:
		designs[id] = Store.design_entry(id, store.designs[id])
		if store.saved_designs[id].has("human"):
			continue
		if sprites.size() < 2:
			sprites[id] = Store.sprite_entry(id, Store.render(store.designs[id]))
	text = read("res://" + Store.DESIGN_PATH)
	assert(Store.replace_entries(text, designs) == text)
	text = read("res://" + Store.SPRITE_PATH)
	assert(Store.replace_entries(text, sprites) == text)


func test_save() -> void:
	copy_sources()
	var store = Store.new()
	store.enemies[27].hp = 4321
	store.enemies[27].name = "試験\"用\\敵|"
	store.enemies[27].boss = true
	store.enemies[30].art = "design"
	store.designs[30] = store.designs[1].duplicate(true)
	store.designs[2].materials[0][0] = "#123456"
	var spec = Art.EnemyArt.shape_spec(store.enemies[40])
	store.enemies[40].art = "pixels"
	store.pixels[40] = {"palette": spec.palette, "views": [spec.rows]}
	store.pixels[12] = {"palette": spec.palette, "views": [spec.rows]}
	assert(store.changed_ids() == [2, 12, 27, 30, 40])
	var before = read(ROOT + Store.DATA_PATH)
	assert(store.save(ROOT).empty())
	assert(store.changed_ids().empty())
	assert(changed_lines(before, read(ROOT + Store.DATA_PATH)) == 3)
	var data = load_table(ROOT + Store.DATA_PATH, "ENEMIES")
	assert(data.size() == 255)
	assert(data[27].hp == 4321 and typeof(data[27].hp) == TYPE_INT)
	assert(data[27].name == "試験\"用\\敵|")
	var designs = load_table(ROOT + Store.DESIGN_PATH, "DESIGNS")
	assert(designs.has(30) and designs[2].materials[0][0] == "#123456")
	var sprites = load_table(ROOT + Store.SPRITE_PATH, "SPRITES")
	assert(sprites[30].views == sprites[1].views and sprites[2].palette["1"] == "#123456")
	var pixels = load_table(ROOT + Store.PIXEL_PATH, "SPRITES")
	assert(pixels.has(12) and pixels[40].views[0] == spec.rows)
	var book = read(ROOT + Store.BOOK_PATH).split("\n")
	assert(book[2].begins_with("| 027 | 【BOSS】試験\"用\\敵｜ | "))
	assert(book[1] == "| 026 | 旧 | 生 | 1 | 1 | 1 | 1 | x |")
	# Removing and adding again in a later save.
	store.pixels.erase(12)
	store.designs[28] = store.designs[3].duplicate(true)
	assert(store.save(ROOT).empty())
	pixels = load_table(ROOT + Store.PIXEL_PATH, "SPRITES")
	assert(pixels.has(40) and not pixels.has(12))
	# Entries stay in order.
	var ids = load_table(ROOT + Store.DESIGN_PATH, "DESIGNS").keys()
	var sorted = ids.duplicate()
	sorted.sort()
	assert(28 in ids and ids == sorted)


func test_problems() -> void:
	copy_sources()
	var store = Store.new()
	var before = read(ROOT + Store.DATA_PATH)
	store.enemies[60].from = 70
	store.enemies[60].to = 65
	assert(store.problems().size() == 1)
	assert(store.save(ROOT).size() == 1)
	assert(read(ROOT + Store.DATA_PATH) == before)
	store.revert(60)
	assert(store.changed_ids().empty())
	store.enemies[1].boss = true
	assert(store.problems().size() == 2)  # No boss on a private floor, and nobody left on 1F.


func test_spawning() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var data = Book.DATA.duplicate(true)
	data[100].boss = false
	data[99].weight = 0
	data[99].fixed = 0
	data[98].weight = 30
	data[97].max = 1
	data[100].fixed = 2
	data[100].max = 2
	var counts = {}
	for _i in range(2000):
		var kinds = Book.draw_kinds(rng, Book.spawn_table(100, data), 10)
		assert(kinds.size() == 10 and kinds.slice(0, 1) == [100, 100])
		assert(kinds.count(100) == 2 and kinds.count(97) <= 1)
		for kind in kinds:
			counts[kind] = counts.get(kind, 0) + 1
	assert(not counts.has(99))
	var ratio = float(counts[98]) / counts[96]
	assert(ratio > 2.7 and ratio < 3.3)
	# Once everyone has reached the maximum, the floor just has fewer enemies.
	assert(Book.draw_kinds(rng, {"fixed": [5], "pool": [[5, 10, 2]]}, 4) == [5, 5])


func test_screen() -> void:
	var editor = load("res://tools/enemy_editor/enemy_editor.tscn").instance()
	root.add_child(editor)
	assert(editor.list.get_item_count() == 255)
	for id in [1, 25, 26, 254, 255]:
		editor.select(id)
	assert(editor.store.changed_ids().empty())
	editor.select(30)
	editor.controls.hp.value = 777
	editor.controls.name.text = "改名"
	editor.controls.name.emit_signal("text_changed", "改名")
	assert(editor.row().hp == 777 and editor.row().name == "改名")
	editor.set_ability(22)
	assert(editor.row().ability == 22 and editor.row().skill == Book.DATA[22].skill)
	for _i in range(3):
		editor.undo()
	assert(editor.store.changed_ids().empty() and editor.controls.name.text == Book.DATA[30].name)
	editor.redo()
	assert(editor.row().hp == 777)
	editor.revert()
	assert(editor.store.changed_ids().empty())
	# A number still being typed belongs to the enemy it was typed for.
	var typed = editor.controls.hp.get_line_edit()
	typed.grab_focus()
	typed.text = "54"
	editor.list.grab_focus()
	editor.select(31)
	assert(editor.store.enemies[30].hp == 54 and not editor.store.is_changed(31))
	editor.undo()
	assert(editor.id == 30 and editor.store.changed_ids().empty() and editor.changed.empty())
	var panel = editor.art_panel
	# Every way to draw, and back without losing anything.
	panel._shape_color(Color.red, "a")
	assert(Art.EnemyArt.shape_spec(editor.row()).palette.a == "#ff0000")
	panel.set_mode("design")
	panel._part_add()
	panel._part_number(3.5, 1, 0)
	panel._part_mirror()
	assert(editor.store.designs[30].parts[panel.part][1][0] == -3.5)
	panel._glow_toggled(false, "e")
	for part in editor.store.designs[30].parts:
		assert(typeof(part[3]) == TYPE_INT)
	panel._human_toggled(true)
	while not editor.waiting_views.empty():
		editor._process(0)
	panel.set_mode("pixels")
	assert(editor.store.pixels[30].views.size() == 5)
	panel._mirror_toggled(true)
	panel._stroke_started()
	panel._painted(Vector2(0, 0), false)
	assert(editor.store.pixels[30].views[0][0][0] == "k" and editor.store.pixels[30].views[0][0][45] == "k")
	assert(editor.store.pixels[30].views[1][0][0] == ".")
	editor.undo()
	assert(editor.store.pixels[30].views[0][0][0] == ".")
	panel._ink_add()
	var added = panel.ink
	assert(added != "k")
	panel._painted(Vector2(3, 3), false)
	panel._ink_remove()
	assert(editor.store.pixels[30].views[0][3][3] == "k" and not editor.store.pixels[30].palette.has(added))
	panel._split_views()
	assert(editor.store.pixels[30].views.size() == 1)
	panel.copy_art(1)
	assert(editor.row().art == "design" and editor.store.designs[30].parts.size() == editor.store.designs[1].parts.size())
	panel.set_mode("shape")
	assert(editor.store.problems().empty())
	for id in [2, 3]:
		editor.select(id)
		assert(not editor.store.is_changed(id))
	editor.free()
