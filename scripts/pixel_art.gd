extends Reference

# Pixel art defined as text so the sprites stay editable without an image editor.
# "mirror" sprites list only the left half; the right half is mirrored at build time.
# "attack" overrides palette entries for the attack frame.

const OUTLINE = "#160f1f"

const EnemyArt = preload("res://scripts/enemy_art.gd")
const EnemyModel = preload("res://scripts/enemy_model.gd")
const PlayerSprites = preload("res://scripts/player_sprites.gd")

const LIGHT_ARMOR = [
	"......",
	".kkk..",
	"kccck.",
	"kcccck",
	"kkcccc",
	".kcccc",
	".kcdcc",
	".kcccc",
	".kcccc",
	".kcccc",
	".kkkkk",
	"......"]

const HEAVY_ARMOR = [
	"......",
	"kkk...",
	"kddk..",
	"kccckk",
	"kkcccc",
	".kcddc",
	".kcccc",
	".kcddc",
	".kcccc",
	".kcccc",
	".kkkkk",
	"......"]

const ICONS = {
	"snare": {"mirror":true, "rows":["......","k.....","kwk...","kadk..","kaa.k.","kadkwk",".kakaa","..kadd","...kkk","..kwww",".kaadd","..kkkk"],"palette":{"w":"#fff5d5","a":"#ed9149","d":"#903636"}},
	"mine": {"mirror":true, "rows":["......","..k...",".kwk..","..k.kk","...krw","..kddd",".kdddd","kdaada","kddddd",".kkkkk","......","......"],"palette":{"w":"#ffebb2","a":"#ff7734","d":"#7e3965","r":"#ff2020"}},
	"seeker": {"mirror":true, "rows":["..k...",".kwk..","..k.kk","..kkww",".kadrr","kdarww","kdarrw",".kdaaa","kakddd","kk.kkk","..kaak",".kk..k"],"palette":{"w":"#ffffff","a":"#ff7734","d":"#965aa8","r":"#f31a45"}},
	"in": {"rows": [
		"....kkkkkkk.",
		"...kwwwwwwsk",
		"...khsssssdk",
		"...khkddkdsk",
		"...wwkddkdsk",
		"....wwkdkdsk",
		"wwwwwwwkkdsk",
		"....wwkdkdsk",
		"...wwkddkdsk",
		"...khkddkdsk",
		"..kwwwwwwwhk",
		".kssssssssdk"],
		"palette": {"w": "#e2f6ff", "h": "#91bee4", "s": "#5681aa", "d": "#223550"}},
	"up": {"rows": [
		"..ww....kkk.",
		".whhw..kwwhk",
		"whhhhw.khhdk",
		".khhk..kdddk",
		".khhk.kkkhdk",
		".kkkkkwwwhdk",
		"....kddddddk",
		"...kwwwwhddk",
		"...khhhddddk",
		"kkkkdddddddk",
		"kwwwwwhddddk",
		"khhhhssssssk"],
		"palette": {"w": "#d8ffff", "h": "#5cf8e5", "s": "#23969c", "d": "#18546b"}},
	"gate": {"mirror": true, "rows": [
		"....kk",
		"..kkhw",
		".khwhs",
		"khhsdd",
		"kwsddh",
		"khddhw",
		"ksdhww",
		"ksddhw",
		"khdddh",
		"kwdsss",
		"khhwww",
		"ksshhh"],
		"palette": {"w": "#ebffff", "h": "#49ffe2", "s": "#138ba1", "d": "#243473"}},
	"shop": {"rows": [
		".kkkkkkkkkk.",
		".kwwwwwwwyk.",
		".kyrkckgkyk.",
		".kyrkckgkyk.",
		".kyssssssyk.",
		".kygkykrkyk.",
		".kygkykrkyk.",
		".kyyyyyccyk.",
		".kykkkkssyk.",
		".kyssssyyok.",
		".kooooooook.",
		"..kk....kk.."],
		"palette": {"w": "#fff5be", "y": "#ffbf43", "o": "#b25820", "s": "#394561",
			"r": "#ff505f", "c": "#77efff", "g": "#8cff73"}},
	"knife": {"rows": [
		"............",
		".........kk.",
		"........kck.",
		".......kcbk.",
		"......kcbk..",
		".....kcbk...",
		"..k.kcbk....",
		"..kkkbk.....",
		"...khk......",
		"..khkk......",
		".khk........",
		".kk........."],
		"palette": {"b": "#d7e6f5", "c": "#60e8d6", "h": "#6a5a48"}},
	"baton": {"rows": [
		"..........k.",
		".........kyk",
		"........kyyk",
		".......kyyk.",
		"......kggk..",
		".....kggk...",
		"....kggk....",
		"...kggk.....",
		"..khhk......",
		".khhk.......",
		".khk........",
		"..k........."],
		"palette": {"y": "#ffe066", "g": "#7d8ba0", "h": "#3a4252"}},
	"spear": {"rows": [
		".........kk.",
		"........kcck",
		".......kcbk.",
		"......kcbk..",
		".....gkkk...",
		"....g.......",
		"...g........",
		"..g.........",
		".g..........",
		"h...........",
		"............",
		"............"],
		"palette": {"b": "#d7e6f5", "c": "#60e8d6", "g": "#a9bed2", "h": "#6a5a48"}},
	"pistol": {"rows": [
		"............",
		"............",
		"..kkkkkkkkk.",
		".kgggggggcck",
		".kgllllllkk.",
		".kggkkkkkk..",
		".kgghk......",
		"..kghk......",
		"..kghk......",
		"..kkkk......",
		"............",
		"............"],
		"palette": {"g": "#7d8ba0", "l": "#a9bed2", "c": "#60e8d6", "h": "#3a4252"}},
	"hfblade": {"rows": [
		"..........kk",
		".........kck",
		"........kcbk",
		".......kcbk.",
		"......kcbk..",
		".....kcbk...",
		"....kcbk....",
		"..k.kbk.....",
		"..kkkk......",
		"...khk......",
		"..khk.......",
		".kk........."],
		"palette": {"b": "#ffffff", "c": "#8eaaff", "h": "#3a4252"}},
	"plasma": {"rows": [
		".........kkk",
		"........kqpk",
		".......kqppk",
		"......kqpkk.",
		".....gkkk...",
		"....g.......",
		"...g........",
		"..g.........",
		".g..........",
		"h...........",
		"............",
		"............"],
		"palette": {"p": "#ff6ad5", "q": "#ffd0f4", "g": "#a9bed2", "h": "#6a5a48"}},
	"railgun": {"rows": [
		"............",
		"............",
		"............",
		".kkkkkkkkkk.",
		"kgggllllllck",
		"kggggggggkk.",
		"kgghkkkkk...",
		"kghk........",
		"kghk........",
		".kk.........",
		"............",
		"............"],
		"palette": {"g": "#56657a", "l": "#8eaaff", "c": "#e593e1", "h": "#3a4252"}},
	"hammer": {"rows": [
		"..kkkkkkkk..",
		".kooooooook.",
		".koyyyyyyok.",
		".kooooooook.",
		"..kkkhhkkk..",
		".....hh.....",
		".....hh.....",
		".....hh.....",
		".....hh.....",
		"....khhk....",
		"....kkkk....",
		"............"],
		"palette": {"o": "#d9572b", "y": "#ffb347", "h": "#6a5a48"}},
	"suit": {"mirror": true, "rows": LIGHT_ARMOR, "palette": {"c": "#6c7f96", "d": "#ffc978"}},
	"jacket": {"mirror": true, "rows": LIGHT_ARMOR, "palette": {"c": "#3f6f8f", "d": "#a9bed2"}},
	"camo": {"mirror": true, "rows": LIGHT_ARMOR, "palette": {"c": "#3d6b5c", "d": "#8ef0c8"}},
	"ghost": {"mirror": true, "rows": LIGHT_ARMOR, "palette": {"c": "#9aa8d8", "d": "#ffffff"}},
	"exo": {"mirror": true, "rows": HEAVY_ARMOR, "palette": {"c": "#9aa6b6", "d": "#60e8d6"}},
	"riot": {"mirror": true, "rows": HEAVY_ARMOR, "palette": {"c": "#2f4f8f", "d": "#8eaaff"}},
	"plate": {"mirror": true, "rows": HEAVY_ARMOR, "palette": {"c": "#7d8ba0", "d": "#e4eef8"}},
	"nano": {"mirror": true, "rows": HEAVY_ARMOR, "palette": {"c": "#24304a", "d": "#60e8d6"}},
	"pack": {"mirror": true, "rows": [
		"......",
		"..kkkk",
		".kwwww",
		".kwwwr",
		".kwwwr",
		".kwrrr",
		".kwrrr",
		".kwwwr",
		".kwwwr",
		".kwwww",
		"..kkkk",
		"......"],
		"palette": {"w": "#e4eef8", "r": "#ff7588"}},
	"gold": {"rows": [
		"...kkkkkk...",
		"..kwwwwyyk..",
		".kwwooooyyk.",
		"kwwoyyyyoyyk",
		"kwoyywdyyoyk",
		"kwoyywdyyoyk",
		"kwoyywdyyoyk",
		"kyoyywdyyoyk",
		"kyyoyyyyoydk",
		".kyyooooydk.",
		"..kyyyyddk..",
		"...kkkkkk..."],
		"palette": {"y": "#ffc93c", "w": "#fff3b0", "o": "#d98a1f", "d": "#a85f10"}},
	"shock": {"rows": [
		"kkkkkkkkkkkk",
		"kmmmmmmmmmmk",
		"kmkkkkkkkkmk",
		"kmkkkkyykkmk",
		"kmkkkyykkkmk",
		"kmkkyykkkkmk",
		"kmkyyyyyykmk",
		"kmkkkkyykkmk",
		"kmkkkyykkkmk",
		"kmkkyykkkkmk",
		"kmmmmmmmmmmk",
		"kkkkkkkkkkkk"],
		"palette": {"m": "#7d8ba0", "y": "#ffe066"}},
	"net": {"mirror": true, "rows": [
		"g....g",
		".g..g.",
		"..gg..",
		"..gg..",
		".g..g.",
		"g....g",
		"g....g",
		".g..g.",
		"..gg..",
		"..gg..",
		".g..g.",
		"g....g"],
		"palette": {"g": "#8ef0c8"}},
	"warp": {"mirror": true, "rows": [
		"...kkk",
		"..kppp",
		".kpkkk",
		"kpkkqq",
		"kpkqkk",
		"kpkqkw",
		"kpkqkw",
		"kpkqkk",
		"kpkkqq",
		".kpkkk",
		"..kppp",
		"...kkk"],
		"palette": {"p": "#a77ae0", "q": "#ff6ad5", "w": "#ffffff"}},
	# A runaway lift: a platform with hazard stripes that shoots up to the next floor.
	"pit": {"mirror": true, "rows": [
		".....k",
		"....kr",
		"...krr",
		"..krrr",
		".krrrr",
		"..kkkr",
		"....kr",
		"kkkkkk",
		"kggggg",
		"kyykky",
		"kkyykk",
		"kkkkkk"],
		"palette": {"r": "#ff8a4c", "g": "#a9b6c4", "y": "#ffd23f"}},
	# A hole: a dark pit with a cracked rim, dropping to the floor below.
	"hole": {"mirror": true, "rows": [
		"......",
		"....gg",
		"..ggss",
		".gsskk",
		".gskkk",
		"gskkkk",
		"gskkkk",
		".gskkk",
		".gsskk",
		"..ggss",
		"....gg",
		"......"],
		"palette": {"g": "#a9b6c4", "s": "#4a4f63"}}
}


static func rows(spec: Dictionary) -> Array:
	var result = []
	for row in spec.rows:
		var line = row
		if spec.get("mirror", false):
			var half = ""
			for i in range(row.length() - 1, -1, -1):
				half += row[i]
			line = row + half
		result.append(line)
	return result


# Mipmaps preserve detail in small menu and HUD portraits.
static func build(spec: Dictionary, overrides: Dictionary = {}, flash: bool = false, mipmaps: bool = false) -> ImageTexture:
	var lines = rows(spec)
	var image = Image.new()
	image.create(lines[0].length(), lines.size(), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.lock()
	for y in range(lines.size()):
		for x in range(lines[y].length()):
			var key = lines[y][x]
			if key == ".":
				continue
			var hex = spec.palette.get("k", OUTLINE) if key == "k" else overrides.get(key, spec.palette.get(key, "#ff00ff"))
			image.set_pixel(x, y, Color("#ffffff") if flash else Color(hex))
	image.unlock()
	var texture = ImageTexture.new()
	texture.create_from_image(image, Texture.FLAG_MIPMAPS if mipmaps else 0)
	return texture


# Enemy frames for each of the eight facings: {Vector2 direction: [idle, attack, damage flash]}.
static func enemy_views(kind: int) -> Dictionary:
	var sprite = EnemyArt.finished_sprite(kind)
	return shape_views(EnemyArt.Book.info(kind)) if sprite.empty() else sprite_views(sprite)


# An enemy drawn from its shape has one picture for every side.
static func shape_views(info: Dictionary) -> Dictionary:
	var spec = EnemyArt.shape_spec(info)
	return _same_frames([build(spec, {}, false, true), build(spec, spec.attack, false, true), build(spec, {}, true, true)])


# A rendered design or five hand-drawn views give the front, back, right, front right and back right (they
# face screen right; the left-hand views are their mirrors). A single hand-drawn view serves every side.
static func sprite_views(sprite: Dictionary) -> Dictionary:
	var attack = {}
	for key in ["e", "g", "w"]:
		if sprite.palette.has(key):
			attack[key] = "#" + Color(sprite.palette[key]).lightened(0.45).to_html(false)
	if sprite.views.size() == 1:
		return _same_frames(_sprite_frames(sprite.views[0], sprite.palette, attack))
	var rows_by_facing = _facings(sprite.views)
	var result = {}
	for facing in rows_by_facing:
		result[facing] = _sprite_frames(rows_by_facing[facing], sprite.palette, attack)
	return result


static func _sprite_frames(rows: Array, palette: Dictionary, attack: Dictionary) -> Array:
	var spec = {"rows": rows, "palette": palette}
	return [build(spec, {}, false, true), build(spec, attack, false, true), build(spec, {}, true, true)]


static func _same_frames(frames: Array) -> Dictionary:
	var same = {}
	for facing in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT,
			Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		same[facing] = frames
	return same


# Player frames for each of the eight facings: {Vector2 direction: [one texture per pose]}, poses in the
# order of main.gd's Pose enum. name is the character's file name in Catalog.CHARACTERS.
static func player_views(name: String) -> Dictionary:
	var sprite = PlayerSprites.SPRITES[name]
	var result = {}
	for frame in sprite.frames:
		var rows_by_facing = _facings(frame)
		for facing in rows_by_facing:
			if not result.has(facing):
				result[facing] = []
			result[facing].append(build({"rows": rows_by_facing[facing], "palette": sprite.palette}, {}, false, true))
	return result


# Rows for the eight facings from the five rendered views (in EnemyModel.VIEW_ORDER): the views face
# screen right, and the left-hand ones are their mirrors.
static func _facings(views: Array) -> Dictionary:
	return {
		Vector2.DOWN: views[EnemyModel.VIEW_ORDER.find("front")],
		Vector2.UP: views[EnemyModel.VIEW_ORDER.find("back")],
		Vector2.RIGHT: views[EnemyModel.VIEW_ORDER.find("right")],
		Vector2.LEFT: EnemyModel.mirror(views[EnemyModel.VIEW_ORDER.find("right")]),
		Vector2(1, 1): views[EnemyModel.VIEW_ORDER.find("front_right")],
		Vector2(1, -1): views[EnemyModel.VIEW_ORDER.find("back_right")],
		Vector2(-1, -1): EnemyModel.mirror(views[EnemyModel.VIEW_ORDER.find("back_right")]),
		Vector2(-1, 1): EnemyModel.mirror(views[EnemyModel.VIEW_ORDER.find("front_right")])}


static func icon(id: String) -> ImageTexture:
	return build(ICONS[id])
