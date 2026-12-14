extends Reference

# Pixel art defined as text so the sprites stay editable without an image editor.
# "mirror" sprites list only the left half; the right half is mirrored at build time.
# "attack" overrides palette entries for the attack frame.

const OUTLINE = "#160f1f"

const ENEMIES = {
	"drone": {"mirror": true, "rows": [
		".......",
		"kkkk...",
		".kk....",
		"..k..kk",
		"..kkkmm",
		"...kmll",
		"..kmlkk",
		"..kmkrw",
		"..kmkrr",
		"..kmlkk",
		"...kmmm",
		"....kkm",
		".....k.",
		"......."],
		"palette": {"m": "#56657a", "l": "#a9bed2", "r": "#ff4d6d", "w": "#ffd0d8"},
		"attack": {"r": "#fff3a0", "w": "#ffffff", "l": "#ffd6dc"}},
	"spider": {"mirror": true, "rows": [
		".......",
		".k.....",
		"..k....",
		"k..k.kk",
		".kkkkoo",
		"...kdoy",
		"kkkdooo",
		"...kdro",
		"kkkdooo",
		"...kddo",
		".kkkkdd",
		"k..k.kk",
		"..k....",
		".k....."],
		"palette": {"o": "#e08a3c", "d": "#8a4a1e", "y": "#ffd9a0", "r": "#ff4d6d"},
		"attack": {"r": "#fff3a0", "o": "#ffb066"}},
	"sentry": {"mirror": true, "rows": [
		".......",
		"....kkk",
		"...kbbb",
		"...kyyy",
		"...kaaa",
		".kkkkkk",
		"kbbkbbb",
		"kbakbab",
		"kaakaaa",
		"kmk.kaa",
		".k..kak",
		"....kmk",
		"...kkkk",
		"......."],
		"palette": {"b": "#e05a70", "a": "#8f2f47", "y": "#ffc978", "m": "#7d8ba0"},
		"attack": {"y": "#ffffff", "b": "#ff8a9c"}},
	"turret": {"mirror": true, "rows": [
		".......",
		".....kk",
		".....kg",
		".....kg",
		"...kkkg",
		"..kmmmm",
		".kmllkk",
		".kmlkrr",
		".kmlkrw",
		".kmmmkk",
		"kkkkkkk",
		"kdmdmdm",
		"kkkkkkk",
		"......."],
		"palette": {"g": "#9aa6b6", "m": "#56657a", "l": "#a9bed2", "d": "#2a3444", "r": "#ff4d6d", "w": "#ffd0d8"},
		"attack": {"r": "#fff3a0", "w": "#ffffff", "g": "#ffd6dc"}},
	"thief": {"mirror": true, "rows": [
		".......",
		"....kkk",
		"...kggg",
		"..kgggg",
		"..kgkkk",
		"..kgkyy",
		"..kgkkk",
		"...kggg",
		"..kkddd",
		".kddddd",
		".kdkddd",
		".kk.kdd",
		"....kkk",
		"......."],
		"palette": {"g": "#4fae6a", "d": "#2f6b45", "y": "#ffe066"},
		"attack": {"y": "#ffffff", "g": "#7fdc96"}},
	"heavy": {"mirror": true, "rows": [
		"...kkkk",
		"..kpppp",
		".kppkkk",
		".kpkrrr",
		".kppkkk",
		"kkkkkkk",
		"kqqkppp",
		"kqqkpqp",
		"kqqkppp",
		"kmmkqqq",
		".kk.kpk",
		"...kqqk",
		"..kkkkk",
		"......."],
		"palette": {"p": "#7a4fb0", "q": "#4a2d73", "r": "#ff4d6d", "m": "#9aa6b6"},
		"attack": {"r": "#fff3a0", "p": "#a77ae0"}},
	"boss": {"mirror": true, "rows": [
		".........kk",
		"........kyy",
		"..kk...kkyy",
		"..kykkkkrrr",
		"..kyyrrrrrr",
		"...kkrrrrrr",
		"....krkkkkk",
		"....krkwwkk",
		"....krkkkkk",
		".kkkkrrrrrr",
		"krrrkkrkrkr",
		"krrrrkkkkkk",
		"kryrrkddddd",
		"krrrrkddkcc",
		".kkkkkdkcww",
		".kmmkkdkcww",
		".kmmkkddkcc",
		"kmkmkkddddd",
		"kk.kkkrrkkk",
		"....krrrk..",
		"...kdddddk.",
		"...kkkkkkk."],
		"palette": {"r": "#b3263f", "d": "#5c1730", "y": "#ffc978", "m": "#9aa6b6", "w": "#ffffff", "c": "#60e8d6"},
		"attack": {"r": "#e8505f", "c": "#fff3a0", "y": "#ffffff"}}
}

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
	"pit": {"mirror": true, "rows": [
		"......",
		"..eeee",
		".eeddd",
		"eedddd",
		"edkkkk",
		"edkkkk",
		"edkkkk",
		"edkkkk",
		"eekkkk",
		".eekkk",
		"..eeee",
		"......"],
		"palette": {"e": "#b08a5c", "d": "#5a4630"}}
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


static func build(spec: Dictionary, overrides: Dictionary = {}, flash: bool = false) -> ImageTexture:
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
			var hex = OUTLINE if key == "k" else overrides.get(key, spec.palette.get(key, "#ff00ff"))
			image.set_pixel(x, y, Color("#ffffff") if flash else Color(hex))
	image.unlock()
	var texture = ImageTexture.new()
	texture.create_from_image(image, 0)
	return texture


# Enemy frames: [idle, attack, damage flash].
static func enemy_frames(kind: String) -> Array:
	var spec = ENEMIES[kind]
	return [build(spec), build(spec, spec.get("attack", {})), build(spec, {}, true)]


static func icon(id: String) -> ImageTexture:
	return build(ICONS[id])
