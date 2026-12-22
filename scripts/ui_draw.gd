extends "res://scripts/ui_theme.gd"

const Catalog = preload("res://scripts/catalog.gd")
const PixelArt = preload("res://scripts/pixel_art.gd")

var fonts = {}
var player_sprites = []
var enemy_sprites = {}
var icons = {}
var target: CanvasItem
var actions
var pointer: Vector2
var draw_shift = Vector2.ZERO


func _init():
	JP_FONT.override_oversampling = 2.0
	MONO_FONT.override_oversampling = 2.0


# How many sprites are still to be made, for load_sprite.
func sprites_left() -> int:
	return Catalog.CHARACTERS.size() - player_sprites.size() + Catalog.Book.DATA.size() - enemy_sprites.size()


# Makes the next player or enemy. All of them take seconds, so the loading screen does it bit by bit.
func load_sprite() -> void:
	if player_sprites.size() < Catalog.CHARACTERS.size():
		player_sprites.append(PixelArt.player_views(Catalog.CHARACTERS[player_sprites.size()][1]))
		return
	var kind = Catalog.Book.DATA.keys()[enemy_sprites.size()]
	enemy_sprites[kind] = PixelArt.enemy_views(kind)


func begin(surface: CanvasItem, buttons: Array, cursor: Vector2) -> void:
	target = surface
	actions = buttons
	pointer = cursor
	draw_shift = Vector2.ZERO


# Popup hit areas are already registered in the main draw pass.
func begin_popup(surface: CanvasItem, cursor: Vector2) -> void:
	target = surface
	pointer = cursor
	actions = null
	draw_shift = Vector2.ZERO


func font(size: int, mono: bool = false) -> DynamicFont:
	var key = size * 2 + int(mono)
	if not fonts.has(key):
		var font = DynamicFont.new()
		font.font_data = MONO_FONT if mono else JP_FONT
		if not mono:
			font.add_fallback(JP_FALLBACK)
		font.size = size
		font.use_filter = true
		fonts[key] = font
	return fonts[key]


func label(at: Vector2, value: String, size: int = 18, color: Color = TEXT, mono: bool = false) -> void:
	target.draw_string(font(size, mono), at, value, color)


func button(bounds: Rect2, value: String, intent: String, strong: bool = false, enabled: bool = true) -> void:
	var area = Rect2(bounds.position + draw_shift, bounds.size)
	var hovered = enabled and area.has_point(pointer)
	var fill = CYAN if strong and enabled else (Color("#1a3042") if hovered else DEEP)
	if strong and hovered:
		fill = Color("#a0ffed")
	target.draw_rect(bounds, fill)
	target.draw_rect(bounds, CYAN if hovered or (strong and enabled) else LINE, false)
	var face = font(20)
	var baseline = (bounds.size.y - face.get_height()) * 0.5 + face.get_ascent()
	target.draw_string(face, bounds.position + Vector2(13, round(baseline)), value,
		BG if strong and enabled else (TEXT if enabled else MUTED))
	if enabled and actions != null:
		actions.append({"bounds": area, "intent": intent})


func panel(bounds: Rect2) -> void:
	target.draw_rect(bounds, PANEL)
	target.draw_rect(bounds, LINE, false)


func fit_text(value: String, size: int, width: float) -> String:
	var face = font(size)
	if face.get_string_size(value).x <= width:
		return value
	var end = value.length() - 1
	while end > 0 and face.get_string_size(value.left(end) + "…").x > width:
		end -= 1
	return value.left(end) + "…"


func nickname(state: Dictionary, slot: int) -> String:
	return "" if state.names[slot] == "P%d" % (slot + 1) else state.names[slot]


func draw_player_sprite(lineup: Array, canvas: CanvasItem, slot: int, position: Vector2, scale: int,
		facing: Vector2 = Vector2.DOWN, frame: int = 0, tint: Color = Color.white) -> void:
	var size = PLAYER_SPRITE_SIZE * scale
	var bounds = Rect2(position, Vector2(size, size))
	draw_character(canvas, lineup[slot], bounds, facing, frame, tint)


# One of the eight views: a facing is a step to a touching tile, or none at all.
static func view(facing: Vector2) -> Vector2:
	var view = Vector2(sign(facing.x), sign(facing.y))
	return Vector2.DOWN if view == Vector2.ZERO else view


func draw_character(canvas: CanvasItem, id: int, bounds: Rect2, facing: Vector2, frame: int,
		tint: Color = Color.white) -> void:
	canvas.draw_texture_rect(player_sprites[id][view(facing)][frame], bounds, false, tint)


func loot_icon(item: Dictionary) -> Texture:
	return icons[item.gear if item.kind == "gear" else item.kind]


func draw_marker(canvas: CanvasItem, origin: Vector2, size: int, color: Color, kind: String) -> void:
	var width = ICON_SIZE * int(size / ICON_SIZE)
	var at = origin + Vector2.ONE * ((size - width) / 2)
	var tint = Color.white
	if (kind == "gate" or kind == "up") and color != CYAN:
		tint = Color(0.46, 0.52, 0.56)
	canvas.draw_texture_rect(icons[kind], Rect2(at, Vector2.ONE * width), false, tint)
