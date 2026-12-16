# Run with --write-sheet to regenerate the contact sheet.
extends SceneTree
const Art = preload("res://scripts/pixel_art.gd")
const Book = preload("res://scripts/bestiary.gd")
const SIZE = Art.EnemyModel.SIZE
const CELL = SIZE + 4
func _init():
	var sheet = Image.new()
	sheet.create(CELL * 16, CELL * 16,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("#101524"))
	var unique = {}
	assert(Book.DATA.size() == 255)
	for id in range(1,256):
		var spec = Art.EnemyArt.spec(id)
		assert(spec.rows.size() == SIZE)
		var tile = Image.new()
		tile.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
		tile.lock()
		for y in range(SIZE):
			assert(spec.rows[y].length() == SIZE)
			for x in range(SIZE):
				var k = spec.rows[y][x]
				if k != ".":
					assert(k == "k" or spec.palette.has(k))
					tile.set_pixel(x,y,Color(Art.OUTLINE if k == "k" else spec.palette[k]))
		tile.unlock()
		var key = Marshalls.raw_to_base64(tile.get_data())
		if unique.has(key):
			print("duplicate ",unique[key]," / ",id)
		unique[key] = id
		var pos = Vector2((id-1)%16,int((id-1)/16))*CELL + Vector2(2,2)
		sheet.blend_rect(tile,Rect2(0,0,SIZE,SIZE),pos)
	assert(unique.size() == 255)
	print("unique: ",unique.size())
	if "--write-sheet" in OS.get_cmdline_args():
		assert(sheet.save_png("res://enemies.png") == OK)
	quit()
