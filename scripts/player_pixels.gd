extends Reference

# Player sprites as hand-placed pixel art in the style of 16-bit console RPGs, generated from a job name.
# Each character is drawn on a GRID x GRID canvas of big pixels, doubled to the native sprite size:
# a two-heads-tall body drawn from a few blocks, a hand-made hair (or headgear) stamp, and the job's
# clothes and tools. Shading is the console way: lit from the upper left, darker on the right and
# bottom of every part, and a dark seam where one part passes in front of another.
#
# Views follow EnemyModel.VIEW_ORDER (front, front_right, right, back_right, back). The diagonals are
# three-quarter views: the front or back turned two pixels to the right, with the far arm behind the body.
# Poses follow actor_animation.gd's Pose enum.

const EnemyModel = preload("res://scripts/enemy_model.gd")

const GRID = 23
const PIXEL = 2
# The finished sprite, PIXEL times the grid plus a transparent border.
const SIZE = EnemyModel.SIZE

# One entry per frame of actor_animation.gd's Pose enum. bob moves the upper body (and head) down, head
# moves the head alone, lean moves the upper body forward in the side view. Arms: down, fwd, back, up,
# reach, low, raise. Legs: stand, a (the character's left foot forward), b (the right foot forward).
const POSES = [
	{},
	{"legs": "a", "arm_r": "fwd", "arm_l": "back"},
	{"legs": "b", "arm_r": "back", "arm_l": "fwd"},
	{"arm_r": "up", "lean": -1},
	{"arm_r": "reach", "lean": 1, "legs": "a"},
	{"arm_r": "low", "lean": 1},
	{"bob": 1},
	{"bob": 1, "head": 1, "eyes": "closed"},
	{"bob": 1, "eyes": "half"},
	{"lean": -1, "eyes": "hurt", "arm_r": "raise", "arm_l": "raise"}]

# Head shapes per view: [row, first column, last column] on the grid.
const HEAD = {
	"front": [[2, 8, 14], [3, 7, 15], [4, 6, 16], [5, 6, 16], [6, 6, 16], [7, 6, 16], [8, 6, 16], [9, 6, 16],
		[10, 7, 15], [11, 8, 14]],
	"side": [[2, 7, 13], [3, 6, 14], [4, 6, 15], [5, 6, 15], [6, 6, 15], [7, 6, 15], [8, 6, 15], [9, 6, 15],
		[10, 7, 15], [11, 9, 14]]}
# Hair stamps cover grid columns 4..18 and rows 0..12. Keys: h hair, c headgear, a and d accents,
# s skin, e g w glows, "." leaves what is under it.
const STAMP_X = 4

const STYLES = {
	"short": {
		"front": [
			"...............",
			"...............",
			"....hhhhhhh....",
			"...hhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"..hh.hhhh..hh..",
			"..h.........h..",
			"..h.........h.."],
		"side": [
			"...............",
			"...............",
			"...hhhhhhh.....",
			"..hhhhhhhhh....",
			"..hhhhhhhhhh...",
			"..hhhhhhhhhh...",
			"..hhhhhh.hh....",
			"..hhhh.........",
			"..hhh..........",
			"...hh.........."]},
	"parted": {
		"front": [
			"...............",
			"...............",
			"....hhhhhhh....",
			"...hhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhh.hhh..",
			"..hhhhhh...hh..",
			"..hh........h..",
			"..h............"],
		"side": [
			"...............",
			"...............",
			"...hhhhhhh.....",
			"..hhhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhh...",
			"..hhhhhh.......",
			"..hhhh.........",
			"..hhh..........",
			"...hh.........."]},
	"spiky": {
		"front": [
			"....h...h......",
			"....hh.hhh.h...",
			"...hhhhhhhhhh..",
			"..hhhhhhhhhhhh.",
			"..hhhhhhhhhhh..",
			".hhhhhhhhhhhh..",
			"..hh.hhh.hhh...",
			"..h..h.....h...",
			"..h............"],
		"side": [
			"...h...........",
			"..hhh.h........",
			".hhhhhhhh......",
			"hhhhhhhhhh.....",
			".hhhhhhhhhhh...",
			"hhhhhhhhhhhh...",
			".hhhhhhh.hhh...",
			"..hhhh....h....",
			"..hhh..........",
			"...h..........."]},
	"messy": {
		"front": [
			"...............",
			".....h.h.......",
			"...hhhhhhhh....",
			"..hhhhhhhhhhh..",
			".hhhhhhhhhhhhh.",
			".hhhhhhhhhhhhh.",
			".hhhhhhhhhhhhh.",
			"..hh.hh.hh.hh..",
			"..h.........h..",
			"..h.........h.."],
		"side": [
			"...............",
			"....h.h........",
			"..hhhhhhhh.....",
			".hhhhhhhhhh....",
			"hhhhhhhhhhhh...",
			"hhhhhhhhhhhhh..",
			".hhhhhhhhhhh...",
			".hhhhhhh.h.h...",
			"..hhhh.........",
			"..hhh..........",
			"...h..........."]},
	"long": {
		"front": [
			"...............",
			"...............",
			"....hhhhhhh....",
			"...hhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"..hh.......hh..",
			".hhh.......hhh.",
			".hhh.......hhh.",
			".hhh.......hhh.",
			".hhh.......hhh.",
			".hh.........hh."],
		"side": [
			"...............",
			"...............",
			"...hhhhhhh.....",
			"..hhhhhhhhh....",
			".hhhhhhhhhhh...",
			".hhhhhhhhhhh...",
			".hhhhhhhhhhh...",
			".hhhhhh........",
			".hhhhh.........",
			".hhhhh.........",
			".hhhhh.........",
			".hhhhh.........",
			".hhhh.........."]},
	"twintails": {
		"front": [
			"...............",
			"....ccc.ccc....",
			"...hhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"ahhh.h.h.h.hhha",
			"hhh.........hhh",
			"hhh.........hhh",
			"hh...........hh",
			"hh...........hh",
			"hh...........hh",
			"hh...........hh"],
		"side": [
			"...............",
			"....cccc.......",
			"...hhhhhhh.....",
			"..hhhhhhhhh....",
			".hhhhhhhhhhh...",
			".hhhhhhhhhhh...",
			"ahhhhhh.h.h....",
			"hhhhhh.........",
			"hhhhh..........",
			"hhhh...........",
			"hhh............",
			"hhh............",
			"hh............."]},
	"mohawk": {
		"front": [
			"...............",
			"......hhh......",
			".....hhhhh.....",
			"....dhhhhhd....",
			"...ddhhhhhdd...",
			"..ddddhhhdddd..",
			"..dd.......dd..",
			"..d.........d.."],
		"side": [
			"...............",
			"..h.h.h.h......",
			".hhhhhhhhh.....",
			"..hhhhhhhhh....",
			"..dddddddhhh...",
			"..dddddddddd...",
			"..dddddd.......",
			"..dddd.........",
			"..ddd.........."]},
	"slick": {
		"front": [
			"...............",
			"...............",
			"....hhhhhhh....",
			"...hhhhhhhhh...",
			"..hhhhhhhhhhh..",
			"..hhhhhhhhhhh..",
			"..hh.......hh..",
			"..h.........h.."],
		"side": [
			"...............",
			"...............",
			"...hhhhhhhh....",
			"..hhhhhhhhhhh..",
			".hhhhhhhhhhhh..",
			"..hhhhhhhhhh...",
			"..hhhhh........",
			"..hhhh.........",
			"..hhh.........."]},
	"bald": {
		"front": [
			"...............",
			"...............",
			"...............",
			"...............",
			"...............",
			"...............",
			"..h.........h..",
			".hhh.......hhh.",
			".hhh.......hhh.",
			"..h.........h.."],
		"side": [
			"...............",
			"...............",
			"...............",
			"...............",
			"...............",
			"...............",
			"..hh...........",
			".hhhh..........",
			".hhhh..........",
			"..hh..........."]},
	"peaked_cap": {
		"front": [
			"...............",
			"...cccccccc....",
			"..cccccccccc...",
			"..cccccaccccc..",
			"..ccccccccccc..",
			"..ddddddddddd..",
			"..hddddddddhh..",
			"..h.........h.."],
		"side": [
			"...............",
			"..ccccccccc....",
			".ccccccccccc...",
			".cccccccccca...",
			"..cccccccccc...",
			"..cccccccddddd.",
			"..hhhhhh.......",
			"..hhhh.........",
			"..hhh.........."]},
	"work_cap": {
		"front": [
			"...............",
			"...............",
			"....ccccccc....",
			"...ccccccccc...",
			"..ccccccccccc..",
			"..ddddddddddd..",
			"..hh.......hh..",
			"..h.........h.."],
		"side": [
			"...............",
			"...............",
			"...ccccccc.....",
			"..ccccccccc....",
			"..cccccccccc...",
			"..ccccccccdddd.",
			"..hhhhhh.......",
			"..hhhh.........",
			"..hhh.........."]},
	"school_cap": {
		"front": [
			"...............",
			"...............",
			"...cccccccccc..",
			"..ccccccacccc..",
			"..ccccccccccc..",
			"..ddddddddddd..",
			"..hhh.hh.hhh...",
			"..h.........h.."],
		"side": [
			"...............",
			"...............",
			"..cccccccccc...",
			"..ccccccccccc..",
			"..ccccccccccc..",
			"..ccccccccddddd",
			"..hhhhhh.h.....",
			"..hhhh.........",
			"..hhh.........."]},
	"kasa": {
		"front": [
			"...............",
			"......ccc......",
			"....ccccccc....",
			"..ccccccccccc..",
			"ccccccccccccccc",
			"ddddddddddddddd",
			"..............."],
		"side": [
			"...............",
			"......ccc......",
			"....ccccccc....",
			"..ccccccccccc..",
			"ccccccccccccccc",
			"ddddddddddddddd",
			"..............."]},
	"hood": {
		"front": [
			"...............",
			"...cc.....cc...",
			"...ccccccccc...",
			"..ccccccccccc..",
			".ccccccccccccc.",
			".cccc.....cccc.",
			".ccc.......ccc.",
			".ccc.......ccc.",
			".ccc.......ccc.",
			".cccc.....cccc.",
			"..ccc.....ccc..",
			"...ccc...ccc..."],
		"side": [
			"...............",
			"...cc..cc......",
			"...ccccccc.....",
			"..ccccccccc....",
			".ccccccccccc...",
			".cccccccccccc..",
			".cccccccc......",
			".ccccccc.......",
			".ccccccc.......",
			".cccccccc......",
			"..cccccccc.....",
			"...cccccc......"]},
	"ninja": {
		"front": [
			"...............",
			"...............",
			"....ccccccc....",
			"...ccccccccc...",
			"..ccccccccccc..",
			"..ccccccccccc..",
			"..aaaaaaaaaaa..",
			"..cwwwwwwwwwc..",
			"..cwwwwwwwwwc..",
			"..ccccccccccc..",
			"...ccccccccc...",
			"....ccccccc...."],
		"side": [
			"...............",
			"...............",
			"...ccccccc.....",
			"..ccccccccc....",
			"..cccccccccc...",
			"..cccccccccc...",
			".aaaaaaaaaaa...",
			"..ccccccwwww...",
			"..ccccccwwww...",
			"..cccccccccc...",
			"..ccccccccc....",
			"....cccccc....."]}
}

# Job recipes, keyed by the job name of Catalog.CHARACTERS. Materials are [dark, base, light]; glows
# (eye, e, g, w) are flat colors. ops draw clothes and tools, see _op.
const SKIN = ["#a0583a", "#f0b088", "#ffe0c8"]
const EYE = "#201828"

const JOBS = {
	"ネットランナー": {"style": "spiky", "eyes": false,
		"colors": {"hair": ["#127a98", "#3ad0f0", "#b0faff"], "top": ["#16162a", "#2c2c4a", "#4a4a74"],
			"bottom": ["#1a1a2a", "#30304a", "#50506e"], "shoes": ["#101018", "#26263a", "#40405a"],
			"e": "#ff3fa8", "g": "#3ff6ff"},
		"ops": [
			["rect", "f", "head", 7, 7, 15, 7, "e"],
			["rect", "s", "head", 12, 7, 15, 7, "e"],
			["rect", "f", "upper", 11, 12, 11, 16, "g"],
			["rect", "fb", "lower", 8, 17, 9, 19, "top"],
			["rect", "fb", "lower", 13, 17, 14, 19, "top"],
			["rect", "b", "lower", 10, 17, 12, 19, "top"],
			["rect", "s", "lower", 8, 17, 9, 19, "top"],
			["rect", "fb", "lower", 8, 19, 9, 19, "g"],
			["rect", "fb", "lower", 13, 19, 14, 19, "g"]]},
	"警備員": {"style": "peaked_cap",
		"colors": {"hair": ["#1a1414", "#2e2424", "#4a3a3a"], "headgear": ["#101420", "#20283a", "#384460"],
			"a": ["#8a6a10", "#e8c040", "#fff0a0"], "d": ["#08080c", "#14141c", "#24242e"],
			"top": ["#2a3040", "#4a5468", "#7a86a0"], "bottom": ["#20242e", "#363c4a", "#5a6276"],
			"shoes": ["#0e0e14", "#1e1e28", "#383844"], "vest": ["#6a7a10", "#b8d020", "#eaff70"]},
		"ops": [
			["rect", "fb", "upper", 8, 13, 14, 15, "vest"],
			["rect", "s", "upper", 9, 13, 13, 15, "vest"],
			["rect", "f", "upper", 11, 13, 11, 15, "top"],
			["rect", "fbs", "lower", 8, 17, 14, 17, "shoes"],
			["rect", "f", "lower", 9, 17, 9, 17, "a"]]},
	"メカニック": {"style": "spiky", "arms": "skin", "arm_l": "metal",
		"colors": {"hair": ["#7a2808", "#d85a18", "#ffa050"], "top": ["#1e1e26", "#34343e", "#50505e"],
			"bottom": ["#3a4420", "#6a7a38", "#a0b060"], "shoes": ["#2a1e14", "#4a3424", "#6a4c34"],
			"metal": ["#4a4e5a", "#9aa0b0", "#e2e8f2"], "g": "#5ff0ff"},
		"ops": [
			["rect", "f", "head", 7, 4, 15, 4, "metal"],
			["rect", "f", "head", 8, 4, 9, 4, "g"],
			["rect", "f", "head", 13, 4, 14, 4, "g"],
			["rect", "s", "head", 10, 4, 14, 4, "metal"],
			["rect", "s", "head", 13, 4, 14, 4, "g"],
			["rect", "fbs", "lower", 7, 17, 15, 17, "bottom"],
			["rect", "f", "lower", 13, 17, 14, 18, "bottom"],
			["hand_r", "fs", 0, -2, 0, 2, "metal"],
			["hand_r", "fs", -1, -3, 1, -3, "metal"]]},
	"コンカフェ嬢": {"style": "twintails",
		"colors": {"hair": ["#a83070", "#f070b0", "#ffc4e4"], "headgear": ["#a0a8c0", "#f0f2fa", "#ffffff"],
			"a": ["#7a1040", "#e0306a", "#ff7aa0"], "top": ["#1a1222", "#302440", "#4c3c60"],
			"bottom": ["#14101a", "#241c2c", "#3a3046"], "shoes": ["#7a1040", "#c82a60", "#ff6a90"],
			"white": ["#a0a8c0", "#f0f2fa", "#ffffff"], "e": "#ff3a8a"},
		"ops": [
			["rect", "fbs", "upper", 7, 16, 15, 17, "top"],
			["rect", "fbs", "lower", 6, 18, 16, 18, "top"],
			["rect", "fbs", "lower", 6, 19, 16, 19, "white"],
			["rect", "f", "upper", 9, 13, 13, 17, "white"],
			["rect", "f", "lower", 9, 18, 13, 18, "white"],
			["rect", "s", "upper", 12, 13, 13, 17, "white"],
			["rect", "f", "upper", 11, 14, 11, 14, "e"],
			["rect", "f", "upper", 10, 12, 12, 12, "a"],
			["rect", "b", "upper", 9, 15, 13, 15, "a"]]},
	"女子高生": {"style": "long", "legs": "skin",
		"colors": {"hair": ["#140e1c", "#2a2236", "#463c58"], "top": ["#a0a8c0", "#e8ecf8", "#ffffff"],
			"bottom": ["#141c40", "#26346c", "#4256a0"], "shoes": ["#2a1a14", "#4a3024", "#6a4a34"],
			"navy": ["#141c40", "#26346c", "#4256a0"], "e": "#ff2a48", "g": "#4ff0ff"},
		"ops": [
			["rect", "f", "upper", 8, 12, 14, 12, "navy"],
			["rect", "b", "upper", 8, 12, 14, 13, "navy"],
			["rect", "s", "upper", 9, 12, 11, 13, "navy"],
			["rect", "f", "upper", 10, 13, 12, 13, "e"],
			["rect", "f", "upper", 11, 14, 11, 14, "e"],
			["rect", "s", "upper", 13, 13, 13, 14, "e"],
			["rect", "fbs", "lower", 7, 17, 15, 18, "bottom"],
			["rect", "fb", "lower", 8, 19, 10, 19, "navy"],
			["rect", "fb", "lower", 12, 19, 14, 19, "navy"],
			["rect", "s", "lower", 10, 19, 12, 19, "navy"]]},
	"忍者": {"style": "ninja", "eyes": "ninja",
		"colors": {"headgear": ["#5a0a14", "#b8182a", "#f04a4a"], "a": ["#40060e", "#8e1222", "#c82a36"],
			"top": ["#5a0a14", "#b8182a", "#f04a4a"], "bottom": ["#5a0a14", "#b8182a", "#f04a4a"],
			"shoes": ["#40060e", "#8e1222", "#c82a36"], "scarf": ["#7a0a10", "#e82030", "#ff7a6a"],
			"w": "#1a0406", "eye": "#ff1a1a"},
		"ops": [
			["rect", "fbs", "upper", 8, 12, 14, 12, "scarf"],
			["rect", "b", "upper", 9, 13, 10, 16, "scarf"],
			["rect", "b", "upper", 12, 13, 13, 15, "scarf"],
			["px", "s", "upper", [[8, 13], [7, 14], [6, 15], [7, 13], [6, 14], [5, 15], [5, 16]], "scarf"],
			["rect", "fbs", "upper", 8, 16, 14, 16, "a"]]},
	"オタク": {"style": "messy",
		"colors": {"hair": ["#141016", "#2a2228", "#463a42"], "top": ["#7a1c14", "#d0482a", "#ff9a5a"],
			"bottom": ["#1d2a4a", "#3d5a8c", "#7a9ccc"], "shoes": ["#a0a8b8", "#e8ecf4", "#ffffff"],
			"pack": ["#1a3a2a", "#2e6a48", "#5aa878"], "tee": ["#20202a", "#3a3a48", "#5a5a6e"],
			"g": "#d8f4ff", "e": "#ff6ad5"},
		"ops": [
			["rect", "f", "head", 8, 7, 10, 8, "g"],
			["rect", "f", "head", 12, 7, 14, 8, "g"],
			["rect", "f", "head", 11, 7, 11, 7, "eye"],
			["rect", "s", "head", 12, 7, 14, 8, "g"],
			["rect", "f", "upper", 10, 12, 12, 16, "tee"],
			["rect", "f", "upper", 11, 14, 11, 14, "e"],
			["rect", "b", "upper", 7, 11, 15, 17, "pack"],
			["rect", "b", "upper", 8, 10, 10, 10, "pack"],
			["rect", "s", "upper", 5, 12, 8, 17, "pack"],
			["rect", "s", "upper", 5, 9, 5, 11, "top"]]},
	"ハッカー": {"style": "hood", "eyes": "hacker",
		"colors": {"headgear": ["#123a30", "#22604e", "#40947a"], "top": ["#123a30", "#22604e", "#40947a"],
			"bottom": ["#121620", "#22283a", "#3a4258"], "shoes": ["#4a4a54", "#a0a4b0", "#e6e8f0"],
			"skin": ["#06060a", "#0e0e14", "#1a1a24"], "eye": "#3fff9a", "g": "#3fff9a", "e": "#ff3fd0"},
		"ops": [
			["rect", "f", "upper", 9, 15, 13, 16, "headgear"],
			["rect", "f", "upper", 10, 13, 10, 14, "g"],
			["rect", "f", "upper", 12, 13, 12, 14, "g"],
			["hand_l", "fs", -1, 0, 1, 1, "skin"],
			["hand_l", "fs", 0, 0, 0, 0, "g"]]},
	"清掃員": {"style": "work_cap",
		"colors": {"hair": ["#1a1414", "#2e2424", "#4a3a3a"], "headgear": ["#0e5058", "#1e8a94", "#6ad0d4"],
			"d": ["#0a3a40", "#146a72", "#3aa0a8"], "top": ["#0e5058", "#1e8a94", "#6ad0d4"],
			"bottom": ["#0e5058", "#1e8a94", "#6ad0d4"], "shoes": ["#141820", "#262c38", "#3e4654"],
			"mask": ["#a0a8b0", "#eef2f6", "#ffffff"], "tank": ["#8a5a08", "#e8a820", "#ffe070"],
			"tool": ["#3a3e48", "#7a808e", "#c0c6d0"], "g": "#c8ff4a"},
		"ops": [
			["rect", "f", "head", 8, 9, 14, 10, "mask"],
			["rect", "s", "head", 11, 9, 15, 10, "mask"],
			["rect", "fbs", "upper", 8, 15, 14, 15, "g"],
			["rect", "fbs", "lower", 8, 19, 10, 19, "g"],
			["rect", "fbs", "lower", 12, 19, 14, 19, "g"],
			["rect", "b", "upper", 8, 11, 14, 16, "tank"],
			["rect", "s", "upper", 6, 11, 8, 16, "tank"],
			["hand_r", "fs", 0, -3, 0, 4, "tool"],
			["hand_r", "fs", -1, 5, 2, 5, "tank"]]},
	"坊主": {"style": "kasa",
		"colors": {"hair": ["#a0583a", "#e0a070", "#ffd0a8"], "headgear": ["#6a4a18", "#c8962a", "#ffd880"],
			"d": ["#4a3010", "#8a6420", "#c8962a"], "top": ["#1a1a26", "#30303e", "#545468"],
			"bottom": ["#1a1a26", "#30303e", "#545468"], "shoes": ["#6a4a18", "#c8962a", "#ffd880"],
			"kesa": ["#7a2a08", "#e06a1a", "#ffb060"], "beads": ["#3a1a10", "#6a3420", "#a0603a"],
			"staff": ["#3a1a10", "#6a3420", "#a0603a"], "e": "#ffcf4a"},
		"ops": [
			["rect", "fbs", "lower", 7, 17, 15, 19, "top"],
			["rect", "f", "upper", 12, 12, 13, 16, "kesa"],
			["px", "f", "upper", [[11, 13], [10, 14], [9, 15]], "kesa"],
			["rect", "b", "upper", 9, 12, 10, 16, "kesa"],
			["rect", "s", "upper", 10, 12, 12, 16, "kesa"],
			["px", "f", "upper", [[9, 12], [10, 13], [11, 12], [12, 13], [13, 12]], "beads"],
			["hand_r", "fs", 0, -9, 0, 4, "staff"],
			["hand_r", "fs", -1, -11, 1, -10, "e"]]},
	"パンクロッカー": {"style": "mohawk",
		"colors": {"hair": ["#a0103a", "#ff2a78", "#ff9ac0"], "d": ["#20181e", "#3a2e36", "#5a4a54"],
			"top": ["#18141e", "#302838", "#544860"], "bottom": ["#5a0a1c", "#b01a38", "#e85070"],
			"shoes": ["#141018", "#262030", "#40384c"], "metal": ["#5a5e6a", "#b0b6c4", "#f4f8ff"],
			"guitar": ["#7a1010", "#d02a2a", "#ff7060"], "g": "#4ff4ff"},
		"ops": [
			["px", "f", "upper", [[8, 13], [14, 13], [8, 15], [14, 15]], "metal"],
			["rect", "f", "upper", 10, 12, 12, 16, "bottom"],
			["rect", "f", "upper", 11, 14, 11, 14, "g"],
			["px", "fb", "upper", [[6, 11], [16, 11]], "metal"],
			["rect", "b", "upper", 9, 13, 13, 16, "guitar"],
			["rect", "b", "upper", 11, 8, 11, 12, "metal"],
			["rect", "s", "upper", 6, 13, 8, 16, "guitar"],
			["rect", "s", "upper", 7, 8, 7, 12, "metal"]]},
	"学ランの学生": {"style": "school_cap",
		"colors": {"hair": ["#141018", "#2a2234", "#4a4058"], "headgear": ["#14142a", "#26264a", "#46467a"],
			"a": ["#8a6a10", "#e8c040", "#fff0a0"], "d": ["#0a0a16", "#16162a", "#26264a"],
			"top": ["#14142a", "#26264a", "#46467a"], "bottom": ["#161628", "#2a2a44", "#4a4a6a"],
			"shoes": ["#0e0e14", "#1e1e28", "#383844"], "shirt": ["#5a0a12", "#c01e2c", "#ff5a50"], "e": "#ffd23f"},
		"ops": [
			["rect", "fbs", "lower", 7, 17, 15, 19, "top"],
			["rect", "f", "lower", 11, 17, 11, 19, "shirt"],
			["rect", "f", "upper", 10, 13, 12, 16, "shirt"],
			["px", "f", "upper", [[9, 13], [13, 13], [9, 15], [13, 15]], "e"],
			["rect", "fbs", "upper", 9, 12, 13, 12, "top"]]},
	"サラリーマン": {"style": "parted",
		"colors": {"hair": ["#141014", "#2a2228", "#46383e"], "top": ["#1a2444", "#30406e", "#5468a8"],
			"bottom": ["#1a2444", "#30406e", "#5468a8"], "shoes": ["#1a1214", "#2e2024", "#4a3438"],
			"shirt": ["#a0a8b8", "#e8ecf4", "#ffffff"], "tie": ["#6a0a14", "#c81e30", "#ff6a6a"],
			"bag": ["#1a1214", "#2e2024", "#4a3438"], "g": "#9ff0ff"},
		"ops": [
			["rect", "f", "head", 8, 7, 10, 7, "g"],
			["rect", "f", "head", 12, 7, 14, 7, "g"],
			["rect", "s", "head", 12, 7, 14, 7, "g"],
			["rect", "f", "upper", 10, 12, 12, 14, "shirt"],
			["rect", "f", "upper", 11, 13, 11, 16, "tie"],
			["rect", "s", "upper", 13, 12, 13, 13, "shirt"],
			["hand_r", "fs", -1, 1, 1, 3, "bag"]]},
	"警察": {"style": "peaked_cap",
		"colors": {"hair": ["#141014", "#2a2228", "#46383e"], "headgear": ["#16204a", "#2a3c80", "#4a66c0"],
			"a": ["#8a6a10", "#e8c040", "#fff0a0"], "d": ["#0a0a12", "#16161e", "#26262e"],
			"top": ["#16204a", "#2a3c80", "#4a66c0"], "bottom": ["#101632", "#1e2a5a", "#36488e"],
			"shoes": ["#0e0e14", "#1e1e28", "#383844"], "belt": ["#0e0e14", "#1e1e28", "#383844"],
			"gold": ["#8a6a10", "#e8c040", "#fff0a0"], "e": "#ff3040", "g": "#3fa8ff", "w": "#141018"},
		"ops": [
			["rect", "f", "head", 7, 7, 15, 7, "w"],
			["rect", "s", "head", 11, 7, 15, 7, "w"],
			["rect", "fbs", "lower", 8, 17, 14, 17, "belt"],
			["rect", "f", "lower", 11, 17, 11, 17, "gold"],
			["px", "f", "upper", [[13, 13]], "gold"],
			["px", "f", "upper", [[6, 12]], "g"],
			["px", "f", "upper", [[16, 12]], "e"],
			["px", "b", "upper", [[6, 12]], "e"],
			["px", "b", "upper", [[16, 12]], "g"],
			["px", "s", "upper", [[10, 12]], "g"]]},
	"ヤクザ": {"style": "slick", "eyes": false,
		"colors": {"hair": ["#0e0a10", "#201820", "#3c3038"], "top": ["#9a9890", "#e8e4d8", "#ffffff"],
			"bottom": ["#9a9890", "#e8e4d8", "#ffffff"], "shoes": ["#2a1a10", "#4a3020", "#6a4a34"],
			"shirt": ["#3a0a3a", "#8a1e6a", "#d05aa8"], "w": "#08080c", "e": "#ffd23f"},
		"ops": [
			["rect", "f", "head", 7, 7, 15, 7, "w"],
			["rect", "s", "head", 11, 7, 15, 7, "w"],
			["rect", "f", "upper", 10, 12, 12, 16, "shirt"],
			["px", "f", "upper", [[11, 12], [10, 13], [12, 13]], "skin"],
			["px", "f", "upper", [[10, 14], [12, 14], [11, 15]], "e"],
			["rect", "s", "upper", 13, 12, 13, 14, "shirt"]]},
	"老人": {"style": "bald", "bald": true,
		"colors": {"hair": ["#a0a8b8", "#e8ecf4", "#ffffff"], "skin": ["#8a4a30", "#d8986a", "#ffcca0"],
			"top": ["#2e1a44", "#5a3a80", "#9068c0"], "bottom": ["#2e1a44", "#5a3a80", "#9068c0"],
			"shoes": ["#3a2410", "#7a5428", "#b88a50"], "obi": ["#141018", "#26202e", "#403850"],
			"staff": ["#3a2410", "#7a5428", "#b88a50"], "e": "#5ff0ff"},
		"ops": [
			["rect", "f", "head", 8, 6, 10, 6, "hair"],
			["rect", "f", "head", 12, 6, 14, 6, "hair"],
			["rect", "f", "head", 9, 9, 13, 11, "hair"],
			["rect", "f", "upper", 10, 12, 12, 14, "hair"],
			["rect", "s", "head", 12, 6, 14, 6, "hair"],
			["rect", "s", "head", 12, 9, 15, 11, "hair"],
			["rect", "s", "upper", 12, 12, 14, 13, "hair"],
			["rect", "fbs", "lower", 7, 17, 15, 19, "top"],
			["rect", "fbs", "upper", 8, 16, 14, 16, "obi"],
			["hand_r", "fs", 0, -9, 0, 4, "staff"],
			["hand_r", "fs", -1, -11, 1, -10, "staff"],
			["hand_r", "fs", 0, -11, 0, -11, "e"]]}
}


# The recipe for a job name: a known job, or one chosen from the name for any other.
static func recipe(job: String) -> Dictionary:
	if JOBS.has(job):
		return JOBS[job]
	var seed_value = hash(job)
	var styles = ["short", "parted", "spiky", "messy", "long", "slick"]
	var hues = [0.0, 0.08, 0.15, 0.33, 0.55, 0.62, 0.75, 0.9]
	var hair = Color.from_hsv(hues[seed_value % hues.size()], 0.6, 0.55)
	var top = Color.from_hsv(hues[(seed_value / 8) % hues.size()], 0.55, 0.6)
	var bottom = Color.from_hsv(hues[(seed_value / 64) % hues.size()], 0.35, 0.35)
	return {"style": styles[(seed_value / 512) % styles.size()],
		"colors": {"hair": _ramp(hair), "top": _ramp(top), "bottom": _ramp(bottom), "shoes": _ramp(bottom.darkened(0.4))},
		"ops": []}


static func _ramp(base: Color) -> Array:
	return ["#" + base.darkened(0.45).to_html(false), "#" + base.to_html(false), "#" + base.lightened(0.4).to_html(false)]


# {"palette": {key: color}, "frames": frames[pose][view]}, each view SIZE rows of SIZE keys.
static func generate(job: String) -> Dictionary:
	var spec = recipe(job)
	var colors = spec.colors.duplicate()
	if not colors.has("skin"):
		colors["skin"] = SKIN
	if not colors.has("eye"):
		colors["eye"] = EYE
	var keys = _keys(colors)
	var frames = []
	for pose in POSES:
		var views = []
		for view in EnemyModel.VIEW_ORDER:
			views.append(_finish(_draw(spec, colors, pose, view), keys, colors))
		frames.append(views)
	var palette = {}
	for name in keys:
		var key = keys[name]
		if typeof(key) == TYPE_STRING:
			palette[key] = colors[name]
		else:
			for i in range(4):
				palette[key[i]] = _tone(colors[name], i)
	return {"palette": palette, "frames": frames}


# Shaded materials get four keys (seam, shadow, base, light); glows one.
static func _keys(colors: Dictionary) -> Dictionary:
	var shaded = "123456789ABCDEFGHIJLMNOPQRSTUVXYZ!#$%&*+-/:;<=>?@^_~"
	var flat = "abcdefghijlmnopqrstuvwxyz"
	var names = colors.keys()
	names.sort()
	var keys = {}
	var s = 0
	var f = 0
	for name in names:
		if typeof(colors[name]) == TYPE_ARRAY:
			keys[name] = [shaded[s], shaded[s + 1], shaded[s + 2], shaded[s + 3]]
			s += 4
		else:
			keys[name] = flat[f]
			f += 1
	return keys


static func _tone(ramp: Array, i: int) -> String:
	if i == 0:
		return "#" + Color(ramp[0]).linear_interpolate(Color("#140a20"), 0.45).to_html(false)
	return ramp[i - 1]


# The canvas: material name and part number per grid pixel.
static func _canvas() -> Dictionary:
	var mat = []
	var part = []
	for y in range(GRID):
		mat.append([])
		part.append([])
		for x in range(GRID):
			mat[y].append("")
			part[y].append(-1)
	return {"mat": mat, "part": part, "next": 0}


static func _put(c: Dictionary, x: int, y: int, material: String, part: int) -> void:
	if x < 1 or y < 1 or x >= GRID - 1 or y >= GRID - 1 or material == "":
		return
	c.mat[y][x] = material
	c.part[y][x] = part


static func _rect(c: Dictionary, x0: int, y0: int, x1: int, y1: int, material: String, part: int = -10) -> void:
	if part == -10:
		part = _new_part(c)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			_put(c, x, y, material, part)


static func _new_part(c: Dictionary) -> int:
	c.next += 1
	return c.next


# Draws one view of one pose: back arm, legs, body, front arm, head, hair and the job's ops.
static func _draw(spec: Dictionary, colors: Dictionary, pose: Dictionary, view: String) -> Dictionary:
	var c = _canvas()
	var side = view == "right"
	var back = view in ["back", "back_right"]
	var diag = view in ["front_right", "back_right"]
	var v = "s" if side else ("b" if back else "f")
	var bob = pose.get("bob", 0)
	var lean = pose.get("lean", 0) if side else 0
	var upper = Vector2(lean, bob)
	var head = upper + Vector2(0, pose.get("head", 0))
	var top = "top"
	# Sleeves default to the top; a recipe may bare the arms, or give the left one its own material.
	var arms = spec.get("arms", "top")
	var left = spec.get("arm_l", arms)
	var legs = spec.get("legs", "bottom")
	var hands = {}
	var arm_r = pose.get("arm_r", "down")
	var arm_l = pose.get("arm_l", "down")
	if side:
		_ops(c, spec, "s", "under", upper, head, hands)
		hands["l"] = _side_far_arm(c, arm_l, upper, left)
		_side_legs(c, pose.get("legs", "stand"), legs)
		_rect(c, 9, 17, 13, 17, "bottom")
		_rect(c, 9 + int(upper.x), 12 + int(upper.y), 13 + int(upper.x), 16 + int(upper.y), top)
		hands["r"] = _side_near_arm(c, arm_r, upper, arms)
	else:
		# Seen from the front, the character's right arm is on the viewer's left; from the back, the right.
		var r_flip = back
		var behind_r = back and arm_r in ["fwd", "reach", "low"]
		var behind_l = back and arm_l in ["fwd", "reach", "low"]
		if not back:
			behind_r = arm_r == "back"
			behind_l = arm_l == "back"
		# Turned to the right, the left arm is the far one: it tucks in behind the body.
		var tuck = 0
		var near = 0
		if diag:
			behind_l = true
			tuck = 2 if back else -2
			near = -1 if back else 1
		if behind_r:
			hands["r"] = _front_arm(c, arm_r, upper, arms, r_flip, back, near)
		if behind_l:
			hands["l"] = _front_arm(c, arm_l, upper, left, not r_flip, back, tuck)
		_front_legs(c, pose.get("legs", "stand"), legs, back, diag)
		# Turned, the body shows less of its width.
		var narrow_l = 1 if diag and not back else 0
		var narrow_r = 1 if diag and back else 0
		_rect(c, 8 + narrow_l, 17, 14 - narrow_r, 17, "bottom")
		_rect(c, 8 + narrow_l, 12 + int(upper.y), 14 - narrow_r, 16 + int(upper.y), top)
		if not behind_r:
			hands["r"] = _front_arm(c, arm_r, upper, arms, r_flip, back, near)
		if not behind_l:
			hands["l"] = _front_arm(c, arm_l, upper, left, not r_flip, back)
	_ops(c, spec, v, "body", upper, head, hands)
	# Seen from the side, a long tool in the near hand stands behind the head.
	if side:
		_ops(c, spec, v, "hand", upper, head, hands)
	_head(c, spec, view, side, back, head, pose)
	_ops(c, spec, v, "head", upper, head + Vector2(1 if view == "front_right" else 0, 0), hands)
	if not side:
		_ops(c, spec, v, "hand", upper, head, hands)
	return c


# Arms seen from the front or back. Returns the hand position. flip puts the arm on the viewer's right.
static func _front_arm(c: Dictionary, state: String, upper: Vector2, sleeve: String, flip: bool, back: bool,
		tuck: int = 0) -> Vector2:
	var shapes = {
		"down": [[6, 12, 7, 15], [6, 16, 7, 16]],
		"fwd": [[6, 12, 7, 14], [7, 15, 8, 15]],
		"back": [[6, 12, 7, 15], [5, 16, 6, 16]],
		"up": [[5, 9, 6, 12], [4, 7, 5, 8]],
		"reach": [[7, 13, 9, 14], [9, 15, 10, 16]],
		"low": [[7, 13, 8, 15], [8, 16, 9, 17]],
		"raise": [[5, 10, 6, 13], [4, 9, 5, 9]]}
	if back and state in ["reach", "low"]:
		state = "down"
	var shape = shapes[state]
	var dy = int(upper.y)
	var arm = shape[0]
	var hand = shape[1]
	var x0 = arm[0]
	var x1 = arm[2]
	var hx0 = hand[0]
	var hx1 = hand[2]
	if flip:
		x0 = GRID - 1 - arm[2]
		x1 = GRID - 1 - arm[0]
		hx0 = GRID - 1 - hand[2]
		hx1 = GRID - 1 - hand[0]
	x0 += tuck
	x1 += tuck
	hx0 += tuck
	hx1 += tuck
	_rect(c, x0, arm[1] + dy, x1, arm[3] + dy, sleeve)
	_rect(c, hx0, hand[1] + dy, hx1, hand[3] + dy, "skin")
	return Vector2(hx0, hand[1] + dy)


static func _side_near_arm(c: Dictionary, state: String, upper: Vector2, sleeve: String) -> Vector2:
	var shapes = {
		"down": [[10, 12, 11, 15], [10, 16, 11, 16]],
		"fwd": [[11, 12, 12, 14], [12, 15, 13, 15]],
		"back": [[9, 12, 10, 14], [8, 15, 9, 15]],
		"up": [[7, 12, 9, 13], [5, 12, 6, 13]],
		"reach": [[12, 12, 15, 13], [16, 12, 17, 13]],
		"low": [[11, 14, 13, 15], [14, 15, 15, 16]],
		"raise": [[9, 9, 10, 12], [8, 7, 9, 8]]}
	var shape = shapes[state]
	var d = upper
	_rect(c, shape[0][0] + int(d.x), shape[0][1] + int(d.y), shape[0][2] + int(d.x), shape[0][3] + int(d.y), sleeve)
	_rect(c, shape[1][0] + int(d.x), shape[1][1] + int(d.y), shape[1][2] + int(d.x), shape[1][3] + int(d.y), "skin")
	return Vector2(shape[1][0] + int(d.x), shape[1][1] + int(d.y))


static func _side_far_arm(c: Dictionary, state: String, upper: Vector2, sleeve: String) -> Vector2:
	var at = Vector2(12, 16)
	if state == "fwd":
		at = Vector2(14, 15)
		_rect(c, 13 + int(upper.x), 13 + int(upper.y), 14 + int(upper.x), 14 + int(upper.y), sleeve)
	elif state == "back":
		at = Vector2(7, 15)
		_rect(c, 8 + int(upper.x), 13 + int(upper.y), 9 + int(upper.x), 14 + int(upper.y), sleeve)
	elif state == "raise":
		at = Vector2(12, 8)
	else:
		return at + upper
	_rect(c, int(at.x + upper.x), int(at.y + upper.y), int(at.x + upper.x), int(at.y + upper.y), "skin")
	return at + upper


# turned points the toes to the right, for the three-quarter views.
static func _front_legs(c: Dictionary, state: String, legs: String, back: bool, turned: bool = false) -> void:
	var lift_left = state == "a" if not back else state == "b"
	var lift_right = state == "b" if not back else state == "a"
	var toe = 1 if turned and not back else 0
	for leg in [[8, lift_left], [12, lift_right]]:
		var lift = 1 if leg[1] else 0
		var part = _new_part(c)
		_rect(c, leg[0], 18, leg[0] + 2, 19 - lift, legs, part)
		_rect(c, leg[0], 20 - lift, leg[0] + 2 + toe, 21 - lift, "shoes")


static func _side_legs(c: Dictionary, state: String, legs: String) -> void:
	if state == "stand":
		_rect(c, 10, 18, 12, 19, legs)
		_rect(c, 10, 20, 13, 21, "shoes")
		return
	# The far leg first, then the near one; a puts the near (right) leg behind.
	var forward = [[11, 13, 12, 15]]
	var backward = [[8, 10, 7, 9]]
	var order = [backward[0], forward[0]] if state == "a" else [forward[0], backward[0]]
	for leg in order:
		var part = _new_part(c)
		_rect(c, leg[0], 18, leg[1], 19, legs, part)
		_rect(c, leg[2], 20, leg[3], 21, "shoes")


static func _head(c: Dictionary, spec: Dictionary, view: String, side: bool, back: bool, at: Vector2, pose: Dictionary) -> void:
	var shape = HEAD.side if side else HEAD.front
	var part = _new_part(c)
	var dx = int(at.x)
	var dy = int(at.y)
	for row in shape:
		for x in range(row[1], row[2] + 1):
			_put(c, x + dx, row[0] + dy, "skin", part)
	var style = STYLES[spec.style]
	var rows = style.side if side else style.front
	var turn = 0
	if view == "front_right":
		turn = 1
		rows = _three_quarter(style)
	elif view == "back_right":
		turn = -1
		rows = _shift(style.front, -2)
	var columns = [13] if side else ([11, 14] if turn == 1 else [9, 13])
	var eyes = spec.get("eyes", true)
	if not back and typeof(eyes) == TYPE_BOOL and eyes:
		_eyes(c, columns, dx, dy, pose.get("eyes", "open"))
	var hair = _new_part(c)
	var gear = _new_part(c)
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			var key = rows[y][x]
			if key == ".":
				continue
			var gx = x + STAMP_X + dx
			var material = {"h": "hair", "c": "headgear", "a": "a", "d": "d", "s": "skin"}.get(key, key)
			_put(c, gx, y + dy, material, gear if key in ["c", "a", "d"] else hair)
	if back and not spec.get("bald", false):
		# Seen from behind, the hair covers the head down to the nape.
		for row in shape:
			if row[0] <= 10:
				for x in range(row[1], row[2] + 1):
					if c.mat[row[0] + dy][x + dx] == "skin":
						_put(c, x + dx, row[0] + dy, "hair" if spec.colors.has("hair") else "headgear", hair)
		# Turned away to the right, the cheek still shows at the edge.
		if view == "back_right" and spec.colors.has("hair"):
			for row in shape:
				for x in [row[2], row[2] - 1]:
					if row[0] >= 7 and row[0] <= 10 and c.mat[row[0] + dy][x + dx] == "hair":
						_put(c, x + dx, row[0] + dy, "skin", part)
	if typeof(eyes) == TYPE_STRING and not back:
		_eyes(c, columns, dx, dy, pose.get("eyes", "open"), true)


# The front stamp turned a pixel to the right, with the back of the head from the side stamp.
static func _three_quarter(style: Dictionary) -> Array:
	var rows = _shift(style.front, 2)
	var result = []
	for y in range(max(rows.size(), style.side.size())):
		var line = rows[y] if y < rows.size() else "..............."
		if y < style.side.size():
			for x in range(6):
				if line[x] == "." and style.side[y][x] != ".":
					line[x] = style.side[y][x]
		result.append(line)
	return result


static func _shift(rows: Array, dx: int) -> Array:
	var result = []
	for row in rows:
		var line = ""
		for x in range(row.length()):
			var from = x - dx
			line += row[from] if from >= 0 and from < row.length() else "."
		result.append(line)
	return result


static func _eyes(c: Dictionary, columns: Array, dx: int, dy: int, state: String, glow: bool = false) -> void:
	for x in columns:
		var rows = [7, 8]
		if state == "closed" or state == "half":
			rows = [8]
		if glow:
			rows = [7] if state == "open" else [8]
		for y in rows:
			_put(c, x + dx, y + dy, "eye", -2)
		if state == "hurt":
			_put(c, x + dx - 1, 7 + dy, "eye", -2)
			_put(c, x + dx + 1, 7 + dy, "eye", -2)


# ops: ["rect", views, anchor, x0, y0, x1, y1, material], ["px", views, anchor, points, material],
# ["hand_r" or "hand_l", views, x0, y0, x1, y1, material] relative to the hand.
# Anchors: upper (the torso, moves with bob and lean), lower (hips and legs), head.
static func _ops(c: Dictionary, spec: Dictionary, v: String, stage: String, upper: Vector2, head: Vector2, hands: Dictionary) -> void:
	for op in spec.get("ops", []):
		if op[1].find(v) < 0:
			continue
		var kind = op[0]
		if kind.begins_with("hand"):
			if stage != "hand":
				continue
			var hand = hands.get("r" if kind == "hand_r" else "l", Vector2(-99, -99))
			var x0 = op[2]
			var x1 = op[4]
			if v == "b":
				continue
			_rect(c, int(hand.x) + x0, int(hand.y) + op[3], int(hand.x) + x1, int(hand.y) + op[5], op[6])
			continue
		var anchor = op[2]
		var want = "head" if anchor == "head" else "body"
		if stage == "under":
			continue
		if want != stage:
			continue
		var d = head if anchor == "head" else (upper if anchor == "upper" else Vector2.ZERO)
		if kind == "rect":
			_rect(c, op[3] + int(d.x), op[4] + int(d.y), op[5] + int(d.x), op[6] + int(d.y), op[7])
		elif kind == "px":
			var part = _new_part(c)
			for p in op[3]:
				_put(c, p[0] + int(d.x), p[1] + int(d.y), op[4], part)


# Shades the canvas, outlines it and doubles it to SIZE rows of keys.
static func _finish(c: Dictionary, keys: Dictionary, colors: Dictionary) -> Array:
	var grid = []
	for y in range(GRID):
		var line = []
		for x in range(GRID):
			var material = c.mat[y][x]
			if material == "":
				line.append(".")
				continue
			if not keys.has(material):
				material = "top"
			var key = keys[material]
			if typeof(key) == TYPE_STRING:
				line.append(key)
				continue
			var part = c.part[y][x]
			var tone = 2
			if _in_front(c, x, y, part):
				tone = 0
			elif _differs(c, x + 1, y, part) or _differs(c, x, y + 1, part):
				tone = 1
			elif _empty(c, x - 1, y) or _empty(c, x, y - 1):
				tone = 3
			line.append(key[tone])
		grid.append(line)
	for y in range(GRID):
		for x in range(GRID):
			if grid[y][x] == "." and _touches(grid, x, y):
				grid[y][x] = "k"
	var rows = []
	var margin = (SIZE - GRID * PIXEL) / 2
	for y in range(SIZE):
		var gy = int(floor((y - margin) / float(PIXEL)))
		var line = ""
		for x in range(SIZE):
			var gx = int(floor((x - margin) / float(PIXEL)))
			line += "." if gx < 0 or gy < 0 or gx >= GRID or gy >= GRID else grid[gy][gx]
		rows.append(line)
	return rows


# A neighbour that belongs to a part drawn later, i.e. in front: this pixel is a seam.
static func _in_front(c: Dictionary, x: int, y: int, part: int) -> bool:
	if part < 0:
		return false
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var nx = x + int(d.x)
		var ny = y + int(d.y)
		if nx >= 0 and ny >= 0 and nx < GRID and ny < GRID and c.part[ny][nx] > part and c.mat[ny][nx] != c.mat[y][x]:
			return true
	return false


static func _differs(c: Dictionary, x: int, y: int, part: int) -> bool:
	return x < 0 or y < 0 or x >= GRID or y >= GRID or c.part[y][x] != part


static func _empty(c: Dictionary, x: int, y: int) -> bool:
	return x < 0 or y < 0 or x >= GRID or y >= GRID or c.mat[y][x] == ""


static func _touches(grid: Array, x: int, y: int) -> bool:
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var nx = x + int(d.x)
		var ny = y + int(d.y)
		if nx >= 0 and ny >= 0 and nx < GRID and ny < GRID and grid[ny][nx] != "." and grid[ny][nx] != "k":
			return true
	return false
