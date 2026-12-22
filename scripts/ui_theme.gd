extends Reference

const JP_FONT = preload("res://assets/NotoSansCJKjp-UI.otf")
const JP_FALLBACK = preload("res://assets/MisakiGothic.ttf")
const MONO_FONT = preload("res://assets/DejaVuSansMono.ttf")

const BG = Color("#091220")
const PANEL = Color("#111e30")
const DEEP = Color("#0c1727")
const LINE = Color("#294057")
const TEXT = Color("#e4eef8")
const MUTED = Color("#a9bed2")
const CYAN = Color("#60e8d6")
const GOLD = Color("#ffc978")
const RED = Color("#ff7588")
const WALL_VISIBLE = Color("#c7cdd4")
const WALL_EXPLORED = Color("#77818e")
const ENTRY = Color("#568a9e")
# Base and detail colors for each tile: visible wall and floor, then explored wall and floor.
const TILE_COLORS = [
	[WALL_VISIBLE, Color("#969faa")],
	[Color("#163145"), Color("#244b5d")],
	[WALL_EXPLORED, Color("#54606d")],
	[Color("#102232"), Color("#173145")]
]
# The same tiles in RETRO mode, using only the four shades the filter turns green, so that none is rounded
# into another: lit walls are white and lit floors dark grey, explored walls light grey and explored
# floors a checker of black and dark grey, apart from the plain black of unexplored space.
const MONO_TILE_COLORS = [
	[Color("#ffffff"), Color("#aaaaaa")],
	[Color("#555555"), Color("#000000")],
	[Color("#aaaaaa"), Color("#555555")],
	[Color("#000000"), Color("#555555")]
]
# One color per seat, P1 to P16.
const PLAYER_COLORS = [Color("#ff6161"), Color("#8eaaff"), Color("#6fdc6f"), Color("#ffe45c"),
	Color("#ff9f43"), Color("#ff7ad9"), Color("#5fd7ff"), Color("#c39bff"),
	Color("#b8f05a"), Color("#ffb3a7"), Color("#4fe0b0"), Color("#d8b07a"),
	Color("#ff4f8f"), Color("#e8e8e8"), Color("#c8c85a"), Color("#e0c4ff")]
# Above this many players, the lists switch to two compact columns.
const FULL_ROWS = 4
# The panel with the floor, the time and the turn, under the minimap: short enough to fit under the equipment screen.
const TURN_HEIGHT = 62
# Small portraits in menus and the HUD. Dungeon sprites use their native size.
const ACTOR_SIZE = Vector2.ONE * preload("res://scripts/enemy_model.gd").SIZE
const PLAYER_SPRITE_SIZE = 16
const ICON_SIZE = 12
const CELL = 48
const PREVIEW = Vector2(560, 289)
# Half the native sprite size, so that the characters shrink evenly.
const PREVIEW_CELL = 23
# The example shows this part of the floor, chosen to include the entry and as much else as possible.
const PREVIEW_VIEW = Vector2(16, 16)
const LEGEND_CELL = 28
const BUTTON_HEIGHT = 46
# The tops of the first of the three sliders, the height of the building, and the step to the next.
const SOLO_DEPTH_TOP = 432
const LOBBY_DEPTH_TOP = 380
const SLIDER_STEP = 76
