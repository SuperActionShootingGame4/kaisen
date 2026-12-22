extends "res://scripts/ui_theme.gd"

const Layout = preload("res://scripts/ui_layout.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const ActorAnimation = preload("res://scripts/actor_animation.gd")
const UiDraw = preload("res://scripts/ui_draw.gd")
# Ghosts are drawn pale blue and see-through.
const GHOST_TINT = Color(1.4, 1.7, 2.0, 0.6)
const CELL_CENTER = Vector2.ONE * (CELL * 0.5)
const BLAST_SECONDS = 0.45
const DAMAGE_SECONDS = 0.7
const LEVEL_UP_SECONDS = 0.9
# The minimap shows the whole floor in the board's bottom right corner, above the turn panel, this many pixels to a tile.
const MINIMAP_SCALE = 3
const MINIMAP_SIZE = Vector2(Dungeon.WIDTH, Dungeon.HEIGHT) * MINIMAP_SCALE
const MINIMAP_MARGIN = 10
const MINIMAP_FLOOR = Color("#2f6478")
const MINIMAP_PLAYER = Color("#ff2b2b")
const MINIMAP_ALPHA = 0.85

var art: UiDraw
var overlay: CanvasItem
var state: Dictionary
var board: Vector2
var view: Vector2
var camera: Vector2
var map_transform: Transform2D
var player_facing: Vector2
var player_name_font: DynamicFont
var minimap = ImageTexture.new()
var minimap_mono = false


func setup(draw_tools: UiDraw, surface: CanvasItem, name_font: DynamicFont) -> void:
	art = draw_tools
	overlay = surface
	player_name_font = name_font


func draw_board(tile: Vector2, attacking: bool, route: Array, route_color: Color,
		elapsed: float, window: Rect2, log_rows: Array) -> void:
	overlay.draw_set_transform_matrix(map_transform)
	for field in state.fields:
		var at = _tile_origin(field.pos)
		if field.kind=="vendor":
			_draw_marker(overlay,at,CELL,GOLD,"shop")
		elif field.kind=="bait":
			_draw_icon({"kind":"gear","gear":"railgun"},at + CELL_CENTER - Vector2.ONE * ICON_SIZE,2)
		else:
			var colors = {"wet":CYAN,"grass":Color.green,"毒":Color.purple,"sleep":Color.blue,"acid":Color.yellow,
				"blast":Color("#ff7a2e")}
			var color = colors.get(field.kind,RED)
			color.a = 0.65 if field.kind=="warning" else (0.5 if field.kind=="blast" else 0.28)
			overlay.draw_rect(Rect2(at,Vector2(CELL,CELL)),color)
	if state.entry != null:
		_draw_marker(overlay, _tile_origin(state.entry), CELL, ENTRY, "in")
	if state.exit != null:
		_draw_marker(overlay, _tile_origin(state.exit), CELL, CYAN if state.visible.has(state.exit) else Color("#437a7c"),
			"gate" if state.floor == state.depth else "up")
	if state.shop != null:
		_draw_marker(overlay, _tile_origin(state.shop), CELL, GOLD, "shop")
	for trap in state.traps:
		var tint = Color.white if state.visible.has(trap.pos) else Color(0.55, 0.6, 0.68)
		overlay.draw_texture_rect(art.icons[trap.kind], Rect2(_tile_origin(trap.pos), Vector2.ONE * CELL), false, tint)
	_draw_loot()
	_draw_walk_route(route, route_color)
	for actor in state.actors:
		if actor.npc:
			_draw_enemy(actor, elapsed)
	var sprites = {}
	for actor in state.actors:
		if not actor.npc:
			sprites[actor.id] = map_transform.xform(_draw_player(actor, elapsed))
	var target_player = -1
	if attacking:
		for actor in state.actors:
			if not actor.npc and actor.pos == tile:
				target_player = actor.id
		if target_player == -1:
			overlay.draw_rect(Rect2(_tile_origin(tile), Vector2(CELL, CELL)).grow(2), RED, false, 2)
	_draw_sight_mask(window, Rect2(board, view / map_transform.x.x * CELL).grow(CELL))
	# Keep text at its normal size as more tiles come into view.
	overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_log(log_rows)
	_draw_minimap()
	var occupied = sprites.values()
	for id in sprites:
		var label = _name_bounds(sprites[id], state.names[id], occupied)
		occupied.append(label)
		if id == target_player:
			overlay.draw_line(Vector2(label.position.x, label.end.y), label.end, RED, 2)
		overlay.draw_string(player_name_font, label.position + Vector2(2, 13), state.names[id], PLAYER_COLORS[id])
	for actor in state.actors:
		_draw_hits(actor, elapsed)


# Covers the board outside the player's sight window: as many rows as the sight reaches above and below,
# and columns in the board's proportion, the part the map used to be zoomed to.
func _draw_sight_mask(window: Rect2, whole: Rect2) -> void:
	for part in [Rect2(whole.position, Vector2(whole.size.x, window.position.y - whole.position.y)),
			Rect2(whole.position.x, window.end.y, whole.size.x, whole.end.y - window.end.y),
			Rect2(whole.position.x, window.position.y, window.position.x - whole.position.x, window.size.y),
			Rect2(window.end.x, window.position.y, whole.end.x - window.end.x, window.size.y)]:
		if part.size.x > 0 and part.size.y > 0:
			overlay.draw_rect(part, DEEP)


func _draw_log(log_rows: Array) -> void:
	var font = art.font(15)
	var at = board + Vector2(12, view.y * CELL - 8 - log_rows.size() * 21)
	for row in log_rows:
		var width = font.get_string_size(row[0]).x
		overlay.draw_rect(Rect2(at - Vector2(6, 0), Vector2(width + 12, 21)), Color(DEEP.r, DEEP.g, DEEP.b, 0.76))
		overlay.draw_string(font, at + Vector2(0, 16), row[0], row[1])
		at.y += 21


# Repaints the explored terrain, one pixel to a tile; called once for each snapshot. The snapshot holds
# only the tiles this player has seen on this floor, so the rest stays transparent.
func update_minimap(cells: Dictionary, mono: bool) -> void:
	minimap_mono = mono
	var colors = [MONO_TILE_COLORS[2][0], MONO_TILE_COLORS[1][0]] if mono else [WALL_EXPLORED, MINIMAP_FLOOR]
	var image = Image.new()
	image.create(Dungeon.WIDTH, Dungeon.HEIGHT, false, Image.FORMAT_RGBA8)
	image.lock()
	for cell in cells:
		image.set_pixel(int(cell.x), int(cell.y), colors[1] if cells[cell] else colors[0])
	image.unlock()
	# No filtering, so the tiles keep sharp edges when enlarged.
	minimap.create_from_image(image, 0)


func minimap_bounds() -> Rect2:
	return Rect2(board + view * CELL - MINIMAP_SIZE - Vector2(MINIMAP_MARGIN, MINIMAP_MARGIN + TURN_HEIGHT), MINIMAP_SIZE)


# The minimap with its frame.
func minimap_frame() -> Rect2:
	return minimap_bounds().grow(2)


func _draw_minimap() -> void:
	var bounds = minimap_bounds()
	overlay.draw_rect(minimap_frame(), Color(DEEP.r, DEEP.g, DEEP.b, MINIMAP_ALPHA))
	overlay.draw_rect(minimap_frame(), Color(LINE.r, LINE.g, LINE.b, MINIMAP_ALPHA), false)
	overlay.draw_texture_rect(minimap, bounds, false, Color(1, 1, 1, MINIMAP_ALPHA))
	if state.entry != null:
		_draw_minimap_marker(bounds, state.entry, ENTRY)
	if state.exit != null:
		_draw_minimap_marker(bounds, state.exit, CYAN)
	# White in RETRO mode, where red would turn into the shade of the floor.
	var center = bounds.position + (state.pos + Vector2.ONE * 0.5) * MINIMAP_SCALE
	overlay.draw_circle(center, 4, DEEP)
	overlay.draw_circle(center, 3, Color.white if minimap_mono else MINIMAP_PLAYER)


func _draw_minimap_marker(bounds: Rect2, tile: Vector2, color: Color) -> void:
	var mark = Rect2(bounds.position + tile * MINIMAP_SCALE, Vector2.ONE * MINIMAP_SCALE).grow(1)
	overlay.draw_rect(mark.grow(1), DEEP)
	overlay.draw_rect(mark, color)


# Supplies are drawn before the actors, so whoever stands on them covers them.
func _draw_loot() -> void:
	var piles = {}
	for item in state.loot:
		if not piles.has(item.pos):
			piles[item.pos] = []
		piles[item.pos].append(item)
	for tile in piles:
		var pile = piles[tile]
		if pile.size() == 1:
			_draw_icon(pile[0], _tile_origin(tile) + CELL_CENTER - Vector2.ONE * ICON_SIZE, 2)
			continue
		var count = min(3, pile.size())
		var left = (CELL - count * ICON_SIZE) * 0.5
		for i in range(count):
			_draw_icon(pile[i], _tile_origin(tile) + Vector2(left + i * ICON_SIZE, CELL - ICON_SIZE), 1)


func _draw_icon(item: Dictionary, at: Vector2, scale: int) -> void:
	overlay.draw_texture_rect(art.loot_icon(item), Rect2(at, Vector2(ICON_SIZE, ICON_SIZE) * scale), false)


func _draw_walk_route(route: Array, tint: Color) -> void:
	if route.empty():
		return
	var offset = Vector2(CELL, CELL) * 0.5
	var start = _tile_origin(state.pos) + offset
	for tile in route:
		var finish = _tile_origin(tile) + offset
		var step = (finish - start).normalized()
		var tip = finish - step * 6
		var wing = Vector2(-step.y, step.x) * 6
		overlay.draw_line(start, tip, DEEP, 5)
		overlay.draw_line(start, tip, tint, 2)
		overlay.draw_line(tip, tip - step * 7 + wing, tint, 2)
		overlay.draw_line(tip, tip - step * 7 - wing, tint, 2)
		start = finish
	var target = Rect2(_tile_origin(route.back()) + Vector2(3, 3), Vector2(CELL - 6, CELL - 6))
	overlay.draw_rect(target, tint, false, 1.5)


func _draw_marker(canvas: CanvasItem, origin: Vector2, size: int, color: Color, kind: String) -> void:
	art.draw_marker(canvas, origin, size, color, kind)
	if size == CELL:
		for actor in state.actors:
			if not actor.npc and _tile_origin(actor.pos) == origin:
				return
		canvas.draw_rect(Rect2(origin + Vector2(3, 3), Vector2.ONE * (size - 6)), color, false, 1.5)


func _draw_enemy(actor: Dictionary, elapsed: float) -> void:
	var center = _tile_origin(actor.pos) + CELL_CENTER
	if actor.dead:
		if elapsed < BLAST_SECONDS:
			var progress = elapsed / BLAST_SECONDS
			overlay.draw_circle(center, 6 + 14 * progress, Color(1.0, 0.79, 0.47, 0.8 * (1.0 - progress)))
			for i in range(8):
				var ray = Vector2.RIGHT.rotated(i * PI / 4)
				overlay.draw_line(center + ray * (6 + 12 * progress), center + ray * (10 + 14 * progress), RED, 2)
		return
	var view = art.view(actor.facing)
	var frames = art.enemy_sprites[actor.kind].get(view, art.enemy_sprites[actor.kind][Vector2.DOWN])
	var pose = ActorAnimation.enemy_pose(actor, elapsed, state.visible, CELL)
	center += pose.offset
	var frame = pose.frame
	var tint = GOLD if actor.gate and frame == 0 else Color.white
	overlay.draw_texture(frames[frame], _actor_bounds(center).position, tint)
	if pose.attacking and actor.ranged:
		_draw_beam(center, _tile_origin(actor.strike) + CELL_CENTER, RED)
	if actor.gate:
		overlay.draw_string(art.font(15),center+Vector2(-CELL * 0.5, -6),"★",GOLD)
	if actor.hp < actor.max_hp or actor.gate:
		var bar = Rect2(_tile_origin(actor.pos) + Vector2(2, CELL - 3), Vector2(CELL - 4, 3))
		overlay.draw_rect(bar, DEEP)
		overlay.draw_rect(Rect2(bar.position, Vector2(bar.size.x * actor.hp / actor.max_hp, 3)), RED)


func _draw_beam(from: Vector2, to: Vector2, tint: Color) -> void:
	overlay.draw_line(from, to, tint, 5)
	overlay.draw_line(from, to, TEXT, 2)
	overlay.draw_circle(to, 6, tint)


func _draw_hits(actor: Dictionary, elapsed: float) -> void:
	if not actor.npc and actor.leveled and elapsed < LEVEL_UP_SECONDS:
		var top = map_transform.xform(_tile_origin(actor.pos) + Vector2(CELL_CENTER.x, 0)) + Vector2(-30, -16 - 12.0 * elapsed / LEVEL_UP_SECONDS)
		overlay.draw_string(art.font(14, true), top + Vector2(1, 1), "LEVEL UP", BG)
		overlay.draw_string(art.font(14, true), top, "LEVEL UP", CYAN)
	if actor.hurt <= 0 or elapsed >= DAMAGE_SECONDS:
		return
	var rise = 14.0 * elapsed / DAMAGE_SECONDS
	var at = map_transform.xform(_tile_origin(actor.pos) + CELL_CENTER + Vector2(3, -6 if actor.npc else 3)) - Vector2(0, rise)
	overlay.draw_string(art.font(17, true), at + Vector2(1, 1), "-%d" % actor.hurt, BG)
	overlay.draw_string(art.font(17, true), at, "-%d" % actor.hurt, GOLD if actor.npc else RED)


func _actor_bounds(center: Vector2) -> Rect2:
	return Rect2(center - ACTOR_SIZE * 0.5, ACTOR_SIZE)


func _draw_player(actor: Dictionary, elapsed: float) -> Rect2:
	var scale = 2
	var pose = ActorAnimation.player_pose(actor, elapsed, scale, state.turn, CELL, OS.get_ticks_msec())
	var center = _tile_origin(actor.pos) + CELL_CENTER + pose.offset
	var bounds = _actor_bounds(center)
	overlay.draw_texture(_player_texture(actor, pose.frame), bounds.position, _player_tint(actor))
	if pose.strike:
		_draw_strike(center, actor, scale)
	return bounds


func _player_texture(actor: Dictionary, frame: int) -> Texture:
	var facing = player_facing if actor.id == state.slot else actor.facing
	return art.player_sprites[state.characters[actor.id]][art.view(facing)][frame]


func _player_tint(actor: Dictionary) -> Color:
	return GHOST_TINT if actor.get("ghost", false) else Color.white


# The player exactly as on the map, for the HUD to draw in one place: a walk moves the legs but not the sprite.
func portrait(actor: Dictionary, elapsed: float) -> Dictionary:
	var pose = ActorAnimation.player_pose(actor, elapsed, 2, state.turn, CELL, OS.get_ticks_msec())
	var walking = actor.motion == Catalog.MOTION_WALK and elapsed < ActorAnimation.WALK_MOTION_SECONDS
	return {"texture": _player_texture(actor, pose.frame), "tint": _player_tint(actor),
		"offset": Vector2.ZERO if walking else pose.offset}


# Keep the full name visible, stacking labels when nearby players share a row.
func _name_bounds(sprite: Rect2, nickname: String, occupied: Array) -> Rect2:
	var width = ceil(player_name_font.get_string_size(nickname).x) + 4
	var center = sprite.position.x + sprite.size.x * 0.5
	var x = clamp(round(center - width * 0.5), board.x, board.x + view.x * CELL - width)
	var bounds = Rect2(x, sprite.position.y - 16, width, 16)
	for direction in [-1, 1]:
		if direction == 1:
			bounds.position.y = sprite.end.y
		while bounds.position.y >= board.y and bounds.end.y <= board.y + view.y * CELL:
			var clear = true
			for other in occupied:
				if bounds.intersects(other):
					bounds.position.y = other.position.y - bounds.size.y if direction < 0 else other.end.y
					clear = false
					break
			if clear:
				return bounds
	return bounds


func _draw_strike(center: Vector2, actor: Dictionary, scale: int) -> void:
	var tint = PLAYER_COLORS[actor.id]
	var facing = actor.facing
	var target = _tile_origin(actor.strike) + CELL_CENTER
	match Catalog.gear(actor.weapon).fx:
		"shot":
			_draw_beam(center + facing * 7 * scale, target, tint)
		"thrust":
			var tip = target if actor.strike != actor.pos else center + facing * 14 * scale
			overlay.draw_line(center + facing * 5 * scale, tip, tint, 2 * scale)
			overlay.draw_line(tip - facing * 8 * scale, tip, TEXT, scale)
		"smash":
			var impact = center + facing * 12 * scale
			overlay.draw_arc(impact, 5 * scale, 0, TAU, 16, tint, 2 * scale)
			overlay.draw_circle(impact, 2 * scale, TEXT)
		_:
			var side = Vector2(-facing.y, facing.x)
			var points = PoolVector2Array([
				center + (facing * 5 - side * 6) * scale,
				center + (facing * 10 - side * 2) * scale,
				center + (facing * 11 + side * 3) * scale,
				center + (facing * 7 + side * 7) * scale
			])
			overlay.draw_polyline(points, tint, 2 * scale)
			overlay.draw_line(points[1], points[2], TEXT, scale)


func _tile_origin(pos: Vector2) -> Vector2:
	return Layout.tile_origin(board, pos, camera)
