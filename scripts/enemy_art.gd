extends Reference

const Book = preload("res://scripts/bestiary.gd")
# Eight columns per scanline. The centre seam is on the right.
# h highlight, a shell, d shadow, b trim, e light, w white, k ink.
const HEADS = {
	"punk":".......b ......bh .....dbb ....daab ....ahhh ....deek .....aaa",
	"hood":"......hh .....haa ....haad ...haakk ...adkee ...adkkk ....dbbb",
	"ninja":".....bbb ....hhaa ....aaad ...dbbbb ....keek ....daaa .....ddd",
	"guard":".....hhh ....haaa ...haabb ...ddddd ....deek ....daaa .....dbb",
	"gun":".....haa ....haab ...haaaa ...dabbb ...daekk ....dadd .....ddd",
	"mask":".....haa ....haaa ....daab ...bakkk ...daeee ....dbkb ....dbdk",
	"suit":".....aaa ....haaa ....aaah ....dhhh ....keek ....daah .....dba",
	"lady":".....bhh ...bhbaa ...badah ....ahhh ....deeh ...adhah ...ad.db",
	"fist":".....hbb ....hbba ....aaah ....hhaa ....keek ....aahh .....dbb",
	"bot":"...b..hh ...d.haa ...daabb ...haakk ...hakee ...daadd ....dkbb",
	"samurai":".b....bb .bb..haa ..bbhaaa ...bbabb ...daakk ...dakee ..aadkbb",
	"king":"...b...w ...hb.eb ...bbhbb ....haaa ....keek ....daah ...b.dbb",
	"queen":"...e..ew ...b.hbb ..bhbaaa ...daahh ...adeek ...adhaa ...ad.db",
	"rider":".....hhh ....haaa ...haabb ...dkeee ....daaa ....dddb"
}
const BODIES = {
	"standard":"...hhaab ..haaada ..a.dabb ..d.aaad ..b.dbbb ....dddk ....aa.k ...hda..",
	"gun":"..bbbhab .haadbaa .dadkkkk .keebhhh .kkddbba ....dddk ....aa.k ...hda..",
	"lady":"...bhbah ..baaabh ..d.aaab ...bhaab ...baaab ..aahada ...addad ....b.b.",
	"fist":".hhh..bb haaaahha aabbdhaa ddabdaaa .ddd.abd ....bbbk ....aa.. ...hda..",
	"guard":"..hhhbab .haadhaa .daa.aab .dab.dbb .ddb.aaa ....dddk ....aa.. ...hda..",
	"rider":"..bbhaab .aaadhhb .dd.aaee ..bhaabb .aaadhha .ddd.adb ....adkk ....dbaa"
}
const SHAPES = {
	"disc":".......b .....hhb ...hhhaa .hhaaaab haaaabbb aadddaaa dkkkeeee .dadkddd ..dddddd",
	"drone":"..b..... .hha..hh hhha.haa ddddaabb .daaakkk .ddakeew ..ddakee ...dddaa ...b..dd ..d....b",
	"eye":"......dd .....hha ...hhaab ..haabkk .haabkew .daabkee ..daabkk ...ddaab .....ddd ......bb",
	"box":"....hhha ....bbbd ...hhhhh ..haaaab ..abkkkk ..abkeee ..daakkk ..dahhhh ..daaddb ..daakkk ..dabeee ..dddddd ....dd..",
	"screen":"..hhhhhh .haaaaaa .abkkkkk .abkewke .abkeeke .abkkkkk .daabbbb ..dddddd ....bda. ...ha.d.",
	"mimic":"...hhhhb ..haaaaa ..abbbba ..akeeek ..daaaab ..bwwkww ..dkkkkk .aaakbbk .ddwkkww ..aabbbb ..dddddd ...bb..d",
	"turret":".....hhh ....haaa ..hhabbk ..aaddke .hhhaakk .aabaaab .kkkdadd .kek.ddd .kkkhaaa ..haaaab .ddabbbb .dddddkk",
	"tank":"....bb.. ..hhb.ha ..aabaaa ..ddkkee .hhaakkk hbbahhaa daaddaaa dkdkdbbb dadkkdda dkdahhaa dadadadd .ddddd..",
	"dozer":"....b..b ..a.b.ha ..abahha ..ddakee .hhdaakk .aaahaaa .dddaabb hbbbbbbb aaadaada aadaadaa addddddd .b..b..b",
	"cart":"....hhha ...haaaa ...abbba ..hadadd ..dakeee ..daakkk .hhaabbb .aadddaa .ddddddd ..bab..d ..ddd..d",
	"tower":"......ee ...b..hh ...b.haa ...d.bbe ...a.haa ...d.hbb ....hhea .....aaa .....dbb ....hhaa ...haabb ...ddddd",
	"wall":"...b...e ..hhbbha ..abdaad ..dbhaae ..aadbka ..bd.bee ..abdaak ..dbbaae ..aahabb ..bbdaaa ..aa.hbe ..dhhbba ..bbbdda",
	"golem":".....hhh ....haab ...bakee .hhbdakk hhaahhbb aaaadaab daaddaae abbb.dab aada.aaa ddad.bbb .dd..dda ...hhaaa ...addd.",
	"shield":".....hhh ....haab ....akee ....dakk ..hhhaab .hbbbbbb .badhaab .badbaee .badbaab ..badbaa ..badabb ...bddaa ....dbbb ...dda..",
	"rat":"..hh.... .hbba... .abbahaa ..dahhaa ...aakee ..haaakk ..aadaab ...dadde ....baaa ...bd..d",
	"dog":"..h..... ..ab.... ..aabhha ..daaaaa .haabakk .aadkeew .daaaabb ..dddakk ..aabwda ..badddd ..ad..aa .hdd..dd",
	"cat":"..b..... ..hb..hh ..habhaa ..aaaabb ...akkeh ..aadeek ..daaaah .b.dabah ..adddbb ...baadd ..aa..aa ..dd..dd",
	"frog":"...hhb.. ..haaaah ..akweeh ..dkeeea ...dahhh .hhaaabb .addbbba ..aadhaa ...ddabb ..bb...d",
	"slime":"......hh .....hwa ....haaa ...haabb ...aakke ..aakeew ..daakkk .haaddda aaaaabbb ddddaaab .d..ddd.",
	"worm":".....hha ....haab ....akee ....dakk .....bwb .....daa ....hha. ...hba.. ..haad.. ..dbaa.h ...dbbaa ....dddd",
	"mutant":".....bb. ....baha .b..haaa .a..aake ..bhakee ..dadaak .haadbbw .aaahadb .ad.daaa .da.habb .bb.dada ....aaa. ...dab.. ..ddd...",
	"plant":"..b...a. ..ab.aha ...bbhab ....habb ..ahakee ..dbbwkk .a..dwkk .aa..bbb ..ha..da ..dad.aa ...ddhaa ..ahabba .bd..ada",
	"jelly":"......hh ....hhha ...hwaaa ..haaabb ..abkeee .haadakk .bbbbbbb ..ad..ba ..a.b.da .b..b..a .d..a.b. ..d.d...",
	"bug":"..b..... ...a..ha .b..hhha ..bdaabb .aaakeee a..dadkk .hhdaabb a..bdadd d.a.bdda ..d.d..a .b..b...",
	"swarm":"......hh ..ab..ae .bee...d ..dd.... .....baa .b..deew ba..daee ee...dbb d..b.... ..aeed.b ...dd..e",
	"heli":"..bbbbbb ......dd .....hhh ...hhaaa ...abkee ...aakee .b.daaab haahhadd aadkddbb dd..a..d ...bbb..",
	"jet":".......h ......ha ......ab ..a..hab ..b.haee .ahhaaae haaaaaab aabbbaaa ddddaabb ...ddkde ...b..da ...d...e",
	"ghost":"......hh .....hae ....haaa ...haabb ...akkee ...akeew ...daakk ..bhdaab .da.ahaa ..a..daa ....badb ...ad..a ...b....",
	"orb":"....bbbb ..bb..hh .b..hhaa ...haabb b.haabkk b.abkeew ..dbkeee b.daabkk ...daabb .b..ddaa ..bb..dd ....bbbb",
	"crystal":".......w ......hh .....hab ....haae ...haabb ..haabee ..daabee ...daabb ....daae .....dab ......dd .......e",
	"bird":"h......b ab....hb ahb..haa daab.ake .dhabdaa ..daahbb ...daaae ..bbdhaa .bb..aaa ....ahbb ...ad..b ..bd...a",
	"dragon":"..h..b.. ..ab.bhh h..abhaa ab.daaak aab.akee dadadabb da.adawk d..dabab ..haahaa .haadabb .dd.adah ..b.aaad ...bda..",
	"angel":"h....bbb ah..b..e aah..hha baa..aak .bad.kee ahba.dab .dahhaab ..daadhe .ah.dabb .d.hhaaa ...adabb ..aa.dab ..d...ab .......b",
	"demon":"..b....b .ba...ha .aab.haa b.daabbb aa.dakee abadaaak .daadbbw .ab..dad b.hhaabb d.aaadhe ..d.baaa .bb.adab ...ad..b",
	"god":"e..b..eb .b.hb.bb ba.bhaab .abadhee a.hadkkw hb.aabee da.hdaae .bbdadee haab.abb .dad.hwe b..bhabe .ba.abab ..e..abb ....b..e"
}

const PALETTES = [
	["#5a2547","#cc405d","#ff9980","#ffcb51","#64faff"],
	["#172e59","#337ac5","#89eaff","#ffd272","#ff574b"],
	["#433269","#8f58da","#e7a0ff","#50e8eb","#fffa6c"],
	["#194952","#219687","#93ffd1","#ffb359","#ff4764"],
	["#763742","#e97936","#ffdc85","#f6efc1","#83faff"],
	["#353855","#767698","#d4e2ff","#e34a60","#fffa82"],
	["#15415b","#28b9c9","#affffd","#735afa","#ff7582"],
	["#54332d","#bea657","#fff4ab","#f0574c","#a7ffff"],
	["#44315d","#d54ca5","#ffa4ed","#7cf4da","#ffeb7a"],
	["#28464c","#79ad4f","#d5ff87","#e0f5fc","#ff515b"],
	["#3b2746","#704163","#e28479","#eec88c","#79fff5"],
	["#263052","#555482","#92aedf","#e4be54","#ff4458"]
]


static func spec(id: int) -> Dictionary:
	var row = Book.DATA[id]
	var shape = row[6]
	var source = SHAPES.get(shape, "")
	if HEADS.has(shape):
		source = HEADS[shape] + " " + BODIES.get(shape, BODIES.standard)
	var half = source.split(" ")
	var lines = []
	var top = int((16 - half.size()) / 2)
	var style = (id * 13 + int(id / 9)) % 12
	for y in range(16):
		var line = "................"
		if y >= top and y < top + half.size():
			var left = half[y - top].left(8)
			line = left
			for x in range(7,-1,-1):
				line += left[x]
		lines.append(line)
	# Individual trim, eyes and headgear, plus a shared dark silhouette.
	var pixels = []
	for y in range(16):
		var out = ""
		for x in range(16):
			var key = lines[y][x]
			if key == ".":
				for delta in [Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2.RIGHT]:
					var at = Vector2(x,y) + delta
					if Rect2(0,0,16,16).has_point(at) and lines[at.y][at.x] != ".":
						key = "k"
						break
			elif key == "a" and (x + y * (1 + id % 3) + id) % 9 == 0:
				key = "b"
			elif key == "e" and x < 8 and id % 3 == 2:
				key = "w"
			out += key
		pixels.append(out)
	if id in Book.BOSSES:
		pixels[0] = "..b..b.we.b..b.."
		pixels[1] = "..hb.bbeebb.bh.."
	elif id % 4 == 0:
		pixels[top] = pixels[top].left(3) + "e" + pixels[top].substr(4)
	var pal = PALETTES[7 if id in [128,150,229,255] else style]
	var trim = PALETTES[(id * 7 + int(id / 12)) % 12][2]
	return {"rows":pixels, "palette":{"d":pal[0],"a":pal[1],"h":pal[2],"b":trim,"e":pal[4],"w":"#ffffff"},
		"attack":{"e":"#ffffff","b":"#ff533c","h":"#fff795","a":pal[2]}}
