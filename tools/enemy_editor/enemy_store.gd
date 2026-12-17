extends Reference

# The enemy editor's working copy of every enemy, and the code that checks it and writes it back.
# Only the entries that changed are replaced in the files, so comments and all other lines stay as they are.

const Book = preload("res://scripts/bestiary.gd")
const Designs = preload("res://scripts/enemy_designs.gd")
const Model = preload("res://scripts/enemy_model.gd")
const EnemyArt = preload("res://scripts/enemy_art.gd")

const DATA_PATH = "scripts/enemy_data.gd"
const DESIGN_PATH = "scripts/enemy_designs.gd"
const SPRITE_PATH = "scripts/enemy_sprites.gd"
const PIXEL_PATH = "scripts/enemy_pixels.gd"
const BOOK_PATH = "document/bestiary.md"
const CONSTANTS = {DATA_PATH: "ENEMIES", DESIGN_PATH: "DESIGNS", SPRITE_PATH: "SPRITES", PIXEL_PATH: "SPRITES"}
const FLOORS = 255
# Enemies guard a gate from the first shared floor on.
const FIRST_BOSS_FLOOR = 5

# Working copies by enemy number: parameters, rendered designs and hand-drawn pictures.
var enemies = Book.DATA.duplicate(true)
var designs = Designs.DESIGNS.duplicate(true)
var pixels = EnemyArt.Pixels.SPRITES.duplicate(true)
var saved_enemies = enemies.duplicate(true)
var saved_designs = designs.duplicate(true)
var saved_pixels = pixels.duplicate(true)


func is_changed(id: int) -> bool:
	return _differs(enemies, saved_enemies, id) or _differs(designs, saved_designs, id) or _differs(pixels, saved_pixels, id)


func changed_ids() -> Array:
	var result = []
	for id in enemies:
		if is_changed(id):
			result.append(id)
	return result


func revert(id: int) -> void:
	enemies[id] = saved_enemies[id].duplicate(true)
	for pair in [[designs, saved_designs], [pixels, saved_pixels]]:
		if pair[1].has(id):
			pair[0][id] = pair[1][id].duplicate(true)
		else:
			pair[0].erase(id)


# Compared as text: two dictionaries are only equal in Godot 3 when they are the same object.
static func _differs(now: Dictionary, before: Dictionary, id: int) -> bool:
	if now.has(id) != before.has(id):
		return true
	return now.has(id) and literal(now[id]) != literal(before[id])


# Problems that would break the game, as messages for the user.
func problems() -> Array:
	var result = []
	for id in enemies:
		var row = enemies[id]
		var label = "No.%03d %s： " % [id, row.name]
		if row.name.strip_edges().empty():
			result.append(label + "名前が空です")
		if row.from > row.to:
			result.append(label + "出現階の開始が終了より後です")
		if row.max > 0 and row.fixed > row.max:
			result.append(label + "固定出現数が1階あたりの上限を超えています")
		if row.boss and id < FIRST_BOSS_FLOOR:
			result.append(label + "ボスにできるのはNo.%d以降です（1〜4Fは個人区画）" % FIRST_BOSS_FLOOR)
		if row.art == "design" and (not designs.has(id) or (designs[id].parts.empty() and not designs[id].has("human"))):
			result.append(label + "立体デザインのパーツがありません")
		if row.art == "pixels" and not pixels.has(id):
			result.append(label + "ドット絵がありません")
	var empty = []
	for number in range(1, FLOORS + 1):
		var table = Book.spawn_table(number, enemies)
		var ready = not table.fixed.empty()
		for entry in table.pool:
			ready = ready or entry[1] > 0
		if not ready:
			empty.append("%dF" % number)
	if not empty.empty():
		result.append("出現する敵がいない階があります： " + PoolStringArray(empty.slice(0, 9)).join(", ") + (" ほか" if empty.size() > 10 else ""))
	return result


# Enemies the game places on a floor besides a boss.
static func floor_count(number: int) -> int:
	return 4 if number <= 4 else int(min(10, 3 + (number - 1) / 4))


# The average number of one enemy on a floor. Maxima are ignored, except that they cap the result.
func expected(id: int, number: int) -> float:
	var table = Book.spawn_table(number, enemies)
	var count = floor_count(number)
	var fixed = table.fixed.slice(0, count - 1) if not table.fixed.empty() else []
	var total = 0
	var own = 0
	for entry in table.pool:
		total += entry[1]
		if entry[0] == id:
			own = entry[1]
	var result = float(fixed.count(id))
	if total > 0:
		result += (count - fixed.size()) * float(own) / total
	return min(result, enemies[id].max) if enemies[id].max > 0 else result


# Writes all changes below root and returns what went wrong; nothing is written unless all of it is sound.
func save(root: String = "res://") -> Array:
	var errors = problems()
	if not errors.empty():
		return errors
	var entries = {DATA_PATH: {}, DESIGN_PATH: {}, SPRITE_PATH: {}, PIXEL_PATH: {}}
	for id in enemies:
		if _differs(enemies, saved_enemies, id):
			entries[DATA_PATH][id] = "\t%d: %s," % [id, literal(enemies[id])]
		if _differs(designs, saved_designs, id):
			entries[DESIGN_PATH][id] = design_entry(id, designs[id])
			entries[SPRITE_PATH][id] = sprite_entry(id, render(designs[id]))
		if _differs(pixels, saved_pixels, id):
			entries[PIXEL_PATH][id] = sprite_entry(id, pixels[id]) if pixels.has(id) else ""
	var texts = {}
	for path in entries:
		if entries[path].empty():
			continue
		var text = _read(root + path)
		if text.empty():
			return ["%s を読み込めません" % path]
		text = replace_entries(text, entries[path])
		if not _loads(text, CONSTANTS[path], entries[path]):
			return ["%s の内容を正しく作れませんでした。保存を中止しました" % path]
		texts[path] = text
	if not entries[DATA_PATH].empty():
		var book = _read(root + BOOK_PATH)
		if not book.empty():
			texts[BOOK_PATH] = _update_book(book, entries[DATA_PATH].keys())
	for path in texts:
		if not _write(root + path, texts[path]):
			return ["%s に書き込めません" % path]
	saved_enemies = enemies.duplicate(true)
	saved_designs = designs.duplicate(true)
	saved_pixels = pixels.duplicate(true)
	return []


# A design as the game stores it: every view, finished.
static func render(design: Dictionary) -> Dictionary:
	var views = []
	for view in Model.VIEW_ORDER:
		views.append(Model.render(design, view))
	return {"palette": Model.palette(design), "views": views}


# Replaces, adds or (with empty text) removes numbered entries of the one dictionary in a data file.
# An entry starts with a tab and its number and ends with a comma; a comment line or the closing brace ends it.
static func replace_entries(text: String, entries: Dictionary) -> String:
	var start = RegEx.new()
	start.compile("^\\t(\\d+): ")
	var pending = entries.keys()
	pending.sort()
	var out = PoolStringArray()
	var skipping = false
	var inside = false
	for line in text.split("\n"):
		var found = start.search(line)
		if inside and (found or line == "}"):
			var id = int(found.get_string(1)) if found else INF
			# New entries go in front of the first larger number.
			while not pending.empty() and pending[0] <= id:
				var next = pending.pop_front()
				if entries[next] != "":
					out.append(entries[next])
			skipping = found and entries.has(id)
			if line == "}":
				inside = false
		elif line.begins_with("\t#") or not inside:
			skipping = false
		if line.begins_with("const ") and line.ends_with("= {"):
			inside = true
		if not skipping:
			out.append(line)
	return out.join("\n")


static func design_entry(id: int, design: Dictionary) -> String:
	var fields = PoolStringArray()
	for key in design:
		if key == "parts":
			var parts = PoolStringArray()
			for part in design.parts:
				parts.append("\t\t\t" + literal(part))
			fields.append("\"parts\": [\n%s]" % parts.join(",\n") if parts.size() > 0 else "\"parts\": []")
		else:
			fields.append("\"%s\": %s" % [key, literal(design[key])])
	return "\t%d: {%s}," % [id, fields.join(",\n\t\t")]


# Same layout as tests/render_enemies.gd writes.
static func sprite_entry(id: int, sprite: Dictionary) -> String:
	var lines = PoolStringArray()
	for rows in sprite.views:
		lines.append("[\"" + PoolStringArray(rows).join("\", \"") + "\"]")
	return "\t%d: {\"palette\": %s,\n\t\t\"views\": [\n\t\t\t%s]}," % [id, to_json(sprite.palette), lines.join(",\n\t\t\t")]


# A value as GDScript source.
static func literal(value) -> String:
	match typeof(value):
		TYPE_STRING:
			return "\"%s\"" % value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", " ")
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_ARRAY:
			var items = PoolStringArray()
			for item in value:
				items.append(literal(item))
			return "[%s]" % items.join(", ")
		TYPE_DICTIONARY:
			var pairs = PoolStringArray()
			for key in value:
				pairs.append("%s: %s" % [literal(key), literal(value[key])])
			return "{%s}" % pairs.join(", ")
	return var2str(value)


# Compiles the new file and checks that the changed entries are in it.
static func _loads(text: String, constant: String, entries: Dictionary) -> bool:
	var script = GDScript.new()
	script.source_code = text
	if script.reload() != OK:
		return false
	var table = script.get_script_constant_map().get(constant, {})
	for id in entries:
		if table.has(id) != (entries[id] != ""):
			return false
	return true


func _update_book(text: String, ids: Array) -> String:
	var lines = text.split("\n")
	for i in range(lines.size()):
		if not lines[i].begins_with("| ") or not lines[i].substr(2, 3).is_valid_integer():
			continue
		var id = int(lines[i].substr(2, 3))
		if not id in ids:
			continue
		var row = enemies[id]
		var title = "【中BOSS】" if lines[i].find("【中BOSS】") >= 0 else "【BOSS】"
		lines[i] = "| %03d | %s%s | %s | %d | %d | %d | %d | %s |" % [id, title if row.boss else "", _cell(row.name),
			row.type, row.hp, row.power, row.def, row.agi,
			("**%s**　" % _cell(row.skill) if row.skill != "" else "") + _cell(row.desc)]
	var result = lines.join("\n")
	var counts = {}
	for id in enemies:
		counts[enemies[id].type] = counts.get(enemies[id].type, 0) + 1
	for type in Book.SPECIES:
		var pattern = RegEx.new()
		pattern.compile("\\[%s\\] %s \\d+種" % [type, Book.SPECIES[type]])
		result = pattern.sub(result, "[%s] %s %d種" % [type, Book.SPECIES[type], counts.get(type, 0)])
	return result


static func _cell(text: String) -> String:
	return text.replace("|", "｜")


static func _read(path: String) -> String:
	var file = File.new()
	if file.open(path, File.READ) != OK:
		return ""
	var text = file.get_as_text()
	file.close()
	return text


# Written beside the target first, so that a full disk never leaves half a file.
static func _write(path: String, text: String) -> bool:
	var file = File.new()
	if file.open(path + ".tmp", File.WRITE) != OK:
		return false
	file.store_string(text)
	var status = file.get_error()
	file.close()
	if status != OK:
		return false
	return Directory.new().rename(path + ".tmp", path) == OK
