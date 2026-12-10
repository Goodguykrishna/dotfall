extends RefCounted
## Villagers of Emberhold (docs/town-quests.md), baked once per npc into an atlas.
##
## Same technique as the Keeper (scripts/player/player_art.gd): each villager is authored
## as material-letter grids (down / up / right), composed per frame with procedural legs,
## hand swing, head bob, mouth and gestures, then auto-shaded per material with a light
## from the top-left and given a 1-dot tinted outline. Left = right composed, mirrored,
## then shaded (so the light stays top-left).
##
## Frame: 24x24 dots. Grids are 20 wide and stamped at column +2 (room for staffs, rods,
## baskets). Feet bottom on row 22, body centre on column 11 (grid column 9).
##
## API: ensure(id), atlas(id) -> ImageTexture, frame(id, anim, dir, i) -> Rect2,
##      head_top(id) -> int (frame row), portrait(id_or_name) -> Texture2D (32x32).

const PlayerArt := preload("res://scripts/player/player_art.gd")
const DialogueScript := preload("res://scripts/core/dialogue.gd")

const FW := 24
const FH := 24
const OX := 2           # grid column -> frame column
const CX := 11          # frame centre column (mirror axis)
const FOOT := 22
const ORIGIN := Vector2(-CX, -FOOT)  # frame top-left relative to the feet
const DIRS: Array[String] = ["down", "up", "right", "left"]
const ANIM_ORDER: Array[String] = ["idle", "walk", "talk"]
const ANIM_LEN := {"idle": 4, "walk": 6, "talk": 3}
const COLS := 6
const IDS: Array[String] = ["elder_maren", "smith_brann", "herbalist_ivy", "mapmaker_wren", "fisher_otto", "child_pip"]

enum { SPHERE, CYL, HCYL }

const LIGHT := Vector3(-0.55, -0.75, 0.6)
const INK := Color("#0b0818")

# --- palettes (4 tones light -> dark; darkest stays well above black) -------------

const SKIN_OLD := [Color("#ffe6d6"), Color("#efc2a8"), Color("#c99079"), Color("#8e5c55")]
const SKIN_RUDDY := [Color("#ffd2b0"), Color("#eda27c"), Color("#bd6c50"), Color("#7c4038")]
const SKIN_LIGHT := [Color("#ffe8d2"), Color("#f8c6a0"), Color("#d8946e"), Color("#9a5c4c")]
const SKIN_BROWN := [Color("#e9b88e"), Color("#c48660"), Color("#955c40"), Color("#62392a")]
const SKIN_TAN := [Color("#f8cda4"), Color("#dc9e72"), Color("#a86a4a"), Color("#6e4234")]

const GREY_HAIR := [Color("#ffffff"), Color("#d8d6de"), Color("#a29fb2"), Color("#6c6880")]
const SHAWL := [Color("#f08fb8"), Color("#c45284"), Color("#8f3363"), Color("#5c2046")]
const SLATE := [Color("#a4b4c0"), Color("#71849a"), Color("#4f6078"), Color("#353f58")]
const WOOD := [Color("#d8a66a"), Color("#a8763f"), Color("#7a522c"), Color("#52361f")]
const SHOE := [Color("#8a6a5a"), Color("#654a40"), Color("#4a3430"), Color("#342424")]

const GINGER := [Color("#ffb46a"), Color("#e2743a"), Color("#ae4a26"), Color("#72301c")]
const CHARCOAL := [Color("#9aa0b0"), Color("#6e7486"), Color("#4e5266"), Color("#363848")]
const LEATHER := [Color("#d69a62"), Color("#a86a3a"), Color("#7a4826"), Color("#4e2e1a")]
const TROUSER := [Color("#8a7e74"), Color("#665c56"), Color("#4a4240"), Color("#33302e")]
const BOOT := [Color("#9c7050"), Color("#74503a"), Color("#56382a"), Color("#3c2820")]
const IRON := [Color("#eef2fa"), Color("#b4bccc"), Color("#7a8294"), Color("#50566a")]

const AUBURN := [Color("#f49866"), Color("#cc5a34"), Color("#923a24"), Color("#5e221a")]
const EMERALD := [Color("#7ee8a6"), Color("#34b874"), Color("#1f8456"), Color("#155a42")]
const CREAM := [Color("#fffaf0"), Color("#f0e2c6"), Color("#cdb896"), Color("#94806a")]
const WICKER := [Color("#ffe09a"), Color("#dcaa5a"), Color("#a87636"), Color("#6c4a24")]

const MUSTARD := [Color("#ffe08a"), Color("#e6b040"), Color("#b07e26"), Color("#74501a")]
const DARK_HAIR := [Color("#7a6070"), Color("#54404e"), Color("#3c2c3a"), Color("#2a1e2a")]
const CRIMSON := [Color("#ff7a8a"), Color("#dc3a52"), Color("#a6243e"), Color("#6c1a30")]
const VIOLET := [Color("#c0a6f4"), Color("#8e6ad6"), Color("#6448aa"), Color("#44307a")]
const SATCHEL := [Color("#d0905a"), Color("#a06236"), Color("#744224"), Color("#4c2a18")]

const SOU := [Color("#fff4a0"), Color("#ffd23a"), Color("#d8961a"), Color("#925e12")]
const BEARD_W := [Color("#ffffff"), Color("#e4e4ec"), Color("#b0b0c4"), Color("#74748c")]
const KNIT := [Color("#fffaf0"), Color("#eadfca"), Color("#c0ae94"), Color("#857462")]
const OLIVE := [Color("#b8c878"), Color("#869a48"), Color("#5e7034"), Color("#3e4c24")]

const HAIR_PIP := [Color("#a87a5a"), Color("#7a5038"), Color("#583626"), Color("#3c2418")]
const SUN := [Color("#fff6a0"), Color("#ffd640"), Color("#e0a020"), Color("#9c6a14")]
const CORAL := [Color("#ff9e86"), Color("#f2664e"), Color("#be4234"), Color("#802a26")]
const SHORTS := [Color("#b8946a"), Color("#8c6a48"), Color("#664a34"), Color("#463224")]

# --- villagers ------------------------------------------------------------------------
# Per npc: mats (letter -> {pal, shape} | {pal, tone} | {col}), skin, neck (first body row),
# legs {x: [l, r] grid cols, top, boot (rows), side_x, mat, boot_mat}, bob (walk bob),
# sway (hem rows that swing), grids per base dir (20 wide).
# Shared letters added automatically: S skin, N hand (swings), n hand (holds), e eye,
# p blush, m mouth, M open mouth, L/K near leg/boot, 1/2 far leg/boot.

const NPCS := {
	"elder_maren": {
		"skin": SKIN_OLD, "neck": 10, "bob": false, "sway": [20, 21], "shadow": 6,
		"legs": {"x": [6, 11], "top": 22, "boot": 1, "side_x": 9, "mat": SHOE, "boot_mat": SHOE},
		"mats": {
			"G": {"pal": GREY_HAIR, "shape": SPHERE}, "g": {"pal": GREY_HAIR, "tone": 2},
			"W": {"pal": SHAWL, "shape": CYL}, "f": {"col": Color("#f2c068")},
			"y": {"col": Color("#ffe27a")},
			"D": {"pal": SLATE, "shape": CYL}, "d": {"pal": SLATE, "tone": 3},
			"w": {"pal": WOOD, "tone": 1}, "o": {"col": Color("#fff2a0")}, "O": {"col": Color("#ff9a3c")},
		},
		"down": [
			"....................",
			"..o.....GGG.........",
			".wOw...GGGGG........",
			"..w.....GGG.........",
			"..w...GGGGGGG.......",
			"..w..GGGGGGGGG......",
			"..w..GGSSSSSGG......",
			"..w..GSSeSeSSG......",
			"..w..GSpSSSpSG......",
			"..w...GSSmSSG.......",
			"..w...WWWWWWW.......",
			"..w..WWWWWWWWW......",
			"..w.WWWWWyWWWWW.....",
			"..wnWWWWWWWWWWW.....",
			"..w.fWWWWWWWWWfN....",
			"..w.DfWWWWWWWfD.....",
			"..w.DDfWWWWWfDD.....",
			"..w.DDDfWWWfDDD.....",
			"..w.DDDDfWfDDDD.....",
			"..w.DDDDDfDDDDD.....",
			"..w.DDDDDDDDDDD.....",
			"..w.ddddddddddd.....",
			"..w.................",
		],
		"up": [
			"....................",
			"........GGG.....o...",
			".......GGGGG...wOw..",
			"........GGG.....w...",
			"......GGgGgGG...w...",
			".....GGGGgGGGG..w...",
			".....GGGGgGGGG..w...",
			".....GgGGGGGgG..w...",
			".....GGGGGGGGG..w...",
			"......GGGGGGG...w...",
			"......WWWWWWW...w...",
			".....WWWWWWWWW..w...",
			"....WWWWWWWWWWW.w...",
			"....WWWWWWWWWWWnw...",
			"...NWWWWWWWWWWW.w...",
			"....WWWWWWWWWWW.w...",
			"....fWWWWWWWWWf.w...",
			"....DfWWWWWWWfD.w...",
			"....DDfWWWWWfDD.w...",
			"....DDDfWWWfDDD.w...",
			"....DDDDfWfDDDD.w...",
			"....ddddddddddd.w...",
			"................w...",
		],
		"right": [
			"....................",
			"................o...",
			"...............wOw..",
			"........GGGG....w...",
			".....GGGGGGGGG..w...",
			"....GGGGGGGGSS..w...",
			".....GGGGGGSeS..w...",
			"......GGGGSSSSS.w...",
			"......GGGGSpSS..w...",
			".......GGSSmS...w...",
			".......WWWWWW...w...",
			"......WWWWWWWW..w...",
			".....WWWWWWWWWW.w...",
			".....WWWWWWWWWWnw...",
			".....WWWWWWWWWW.w...",
			".....fWWWWWWWWD.w...",
			"....DDfWWWWWWDD.w...",
			"....DDDffWWWDDD.w...",
			"....DDDDDffWDDD.w...",
			"....DDDDDDDfDDD.w...",
			"....DDDDDDDDDDD.w...",
			"....ddddddddddd.w...",
			"................w...",
		],
	},
	"smith_brann": {
		"skin": SKIN_RUDDY, "neck": 10, "bob": true, "sway": [], "shadow": 8,
		"legs": {"x": [5, 12], "top": 19, "boot": 2, "side_x": 9, "mat": TROUSER, "boot_mat": BOOT},
		"mats": {
			"A": {"pal": SKIN_RUDDY, "shape": CYL}, "B": {"pal": GINGER, "shape": SPHERE},
			"b": {"pal": GINGER, "tone": 3}, "m": {"pal": GINGER, "tone": 3},
			"T": {"pal": CHARCOAL, "shape": CYL}, "P": {"pal": LEATHER, "shape": CYL},
			"z": {"pal": LEATHER, "tone": 3}, "w": {"pal": WOOD, "tone": 1},
			"I": {"pal": IRON, "shape": SPHERE},
		},
		"down": [
			"....................",
			"....................",
			"....................",
			".......SSSSS........",
			"......SSSSSSS.......",
			"......SSSSSSS.......",
			"......SbbSbbS.......",
			".....SSSeSeSSS......",
			"......BSSSSSB.......",
			"......BBBmBBB.......",
			"....TTBBBBBBBTT.....",
			"..TTTTTBBBBBTTTTT...",
			"..AATPPPBBBPPPTAA...",
			"..AAPPPPPBPPPPPAA...",
			"..AAPPPPPPPPPPPAA...",
			"..AAPPPPPPPPPPPAA...",
			"..nnzzzzzzzzzzzNN...",
			"..w.LPPPPPPPPPL.....",
			"..w.LPPPPPPPPPL.....",
			"..w..PPPPPPPPP......",
			".III................",
			".III................",
		],
		"up": [
			"....................",
			"....................",
			"....................",
			".......SSSSS........",
			"......SSSSSSS.......",
			"......SSSSSSS.......",
			"......SSSSSSS.......",
			".....SSSSSSSSS......",
			"......BSSSSSB.......",
			".......SSSSS........",
			"....TTTTTTTTTTT.....",
			"..TTTTzTTTTTzTTTT...",
			"..AATTTzTTTzTTTAA...",
			"..AATTTTzTzTTTTAA...",
			"..AATTTTTzTTTTTAA...",
			"..AATTTTTTTTTTTAA...",
			"..NNzzzzzzzzzzznn...",
			"....LLLLzLzLLLL.w...",
			"....LLLLLLLLLLL.w...",
			"....LLLLLLLLLLL.w...",
			"...............III..",
			"...............III..",
		],
		"right": [
			"....................",
			"....................",
			"....................",
			"........SSSS........",
			".......SSSSSS.......",
			"......SSSSSSSS......",
			"......SSSSSSbbS.....",
			"......SSpSSSSeSS....",
			"......SSSSSBBBB.....",
			".......SSSBBmBB.....",
			".......TTTBBBBB.....",
			"......TTTTTBBBP.....",
			".....TTTTTTTBPP.....",
			".....TTAAATPPPPP....",
			".....TTAAATPPPPP....",
			".....TTAAATPPPP.....",
			".....zznnnzzzzz.....",
			"......LLwLPPPP......",
			"......LLwLPPPP......",
			"......LLwLPPP.......",
			".......III..........",
			".......III..........",
		],
	},
	"herbalist_ivy": {
		"skin": SKIN_LIGHT, "neck": 11, "bob": false, "sway": [20, 21], "shadow": 6,
		"legs": {"x": [6, 11], "top": 22, "boot": 1, "side_x": 9, "mat": SHOE, "boot_mat": SHOE},
		"mats": {
			"H": {"pal": AUBURN, "shape": SPHERE}, "F": {"col": Color("#ff8ad0")},
			"y": {"col": Color("#fff27a")},
			"D": {"pal": EMERALD, "shape": CYL}, "d": {"pal": EMERALD, "tone": 3},
			"A": {"pal": CREAM, "shape": CYL},
			"C": {"pal": WICKER, "shape": SPHERE}, "c": {"pal": WICKER, "tone": 2},
			"g": {"col": Color("#9cf06a")},
		},
		"down": [
			"....................",
			"....................",
			"....................",
			"........HHH.F.......",
			"......HHHHHFyF......",
			".....HHHHHHHFH......",
			".....HHSSSSSHH......",
			".....HSSeSeSSH......",
			".....HSpSSSpSH......",
			".....HSSSmSSSH......",
			".....HHHSSSHHH......",
			"....HDDDDDDDDDH.....",
			"...DHDDDAAADDDHD....",
			"...DDDDAAAAADDDDcc..",
			"...DDDDAAAAADDDncgc.",
			"...NDDDAAAAADDDCCCC.",
			"....DDDAAAAADDDCCCC.",
			"....DDDAAAAADDDDCC..",
			"...DDDDAAAAADDDD....",
			"...DDDDDAAADDDDD....",
			"..DDDDDDDDDDDDDDD...",
			"..ddddddddddddddd...",
		],
		"up": [
			"....................",
			"....................",
			"....................",
			"......F.HHH.........",
			".....FyFHHHHH.......",
			".....HFHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			"....DHHHHHHHHHD.....",
			"...DDHHHHHHHHHDD....",
			".ccDDDHHHHHHHDDD....",
			"cgcnDDDHHHHHDDDD....",
			"CCCCDDDDDHDDDDDN....",
			"CCCCDDDDAAADDDD.....",
			".CC.DDDDDDDDDDD.....",
			"...DDDDDDDDDDDDD....",
			"...DDDDDDDDDDDDD....",
			"..DDDDDDDDDDDDDDD...",
			"..ddddddddddddddd...",
		],
		"right": [
			"....................",
			"....................",
			"....................",
			".......HHFHH........",
			"......HHFyFHH.......",
			".....HHHHFHHHS......",
			".....HHHHHHHSS......",
			".....HHHHHHSeS......",
			"....HHHHHHHSpSS.....",
			"....HHHHHHHSSm......",
			"....HHHHHHHSS.......",
			"....HHHHHDDDDD......",
			"....HHHHDDDDDD......",
			"....HHHHDDDAAD.cc...",
			".....HHDDDDAAAncgc..",
			".....HDDDDDAAACCCC..",
			".....DDDDDDAAACCCC..",
			".....DDDDDDAAAACC...",
			"....DDDDDDDAAAA.....",
			"....DDDDDDDDDDDD....",
			"...DDDDDDDDDDDDD....",
			"...ddddddddddddd....",
		],
	},
	"mapmaker_wren": {
		"skin": SKIN_BROWN, "neck": 10, "bob": true, "sway": [], "shadow": 6,
		"legs": {"x": [7, 10], "top": 19, "boot": 1, "side_x": 9, "mat": TROUSER, "boot_mat": BOOT},
		"mats": {
			"Q": {"pal": MUSTARD, "shape": SPHERE}, "q": {"pal": MUSTARD, "tone": 3},
			"H": {"pal": DARK_HAIR, "shape": SPHERE},
			"g": {"col": Color("#dff6ff")}, "j": {"col": Color("#3a2a3a")},
			"R": {"pal": CRIMSON, "shape": HCYL}, "V": {"col": Color("#fff0d8")},
			"C": {"pal": VIOLET, "shape": CYL}, "c": {"pal": VIOLET, "tone": 3},
			"U": {"pal": VIOLET, "shape": CYL},
			"s": {"pal": SATCHEL, "tone": 3}, "B": {"pal": SATCHEL, "shape": SPHERE},
			"X": {"col": Color("#fff4dc")}, "x": {"col": Color("#e84a3a")},
		},
		"down": [
			"....................",
			"....................",
			"....................",
			"........QQQ.........",
			"......QQQQQQQ.......",
			".....QQQQQQQQQ......",
			".....qqqqqqqqqq.....",
			".....HSSSSSSSH......",
			".....HSggjggSH......",
			"......SSSmSSS.......",
			"......RRVRVRR.......",
			".X..CRRVRRRVRRC.....",
			".XX.UCCCCCCCsCU.....",
			".Xx.UCCCCCCsCCU.....",
			".XX.UCCCCCsCCCU.....",
			"BBBBUCCCCsCCCCU.....",
			"BBBBUcccscccccU.....",
			"BBBBNCCCCcCCCCN.....",
			".BB..CCCCcCCCC......",
			".....CCCCcCCCC......",
			".....cc.....cc......",
		],
		"up": [
			"....................",
			"....................",
			"....................",
			"........QQQ.........",
			"......QQQQQQQ.......",
			".....QQQQQQQQQ......",
			".....QQQQQQQQQ......",
			".....qqqqqqqqq......",
			".....HHHHHHHHH......",
			"......HHHHHHH.......",
			"......RRVRVRR.......",
			"....CRRVRRRVRRC..X..",
			"....UCsCCRRCCCU.XX..",
			"....UCCsCVVCCCU.xX..",
			"....UCCCsRRCCCU.XX..",
			"....UCCCCsVCCCUBBBB.",
			"....UcccccscccUBBBB.",
			"....NCCCCcCCCCNBBBB.",
			".....CCCCCCCCC..BB..",
			".....CCCCCCCCC......",
			".....cc.....cc......",
		],
		"right": [
			"....................",
			"....................",
			"....................",
			".......QQQQ.........",
			"......QQQQQQ........",
			".....QQQQQQQQ.......",
			".....QQQQQQQqqq.....",
			".....HHHHHSSS.......",
			".....HHHHSjggS......",
			"......HHHSSSSm......",
			".......RRVRRR.......",
			"...X..CRRVRRC.......",
			"..XX.CCCsCCCC.......",
			"..xX.CCsCUUCC.......",
			"..XX.CsCCUUCC.......",
			".BBBBsCCCUUCC.......",
			".BBBBCCCCUUCC.......",
			".BBBBCCCCNNCC.......",
			"..BB.CCCCCCCC.......",
			".....CCCCCCCC.......",
			".....ccc...cc.......",
		],
	},
	"fisher_otto": {
		"skin": SKIN_TAN, "neck": 10, "bob": true, "sway": [], "shadow": 6,
		"legs": {"x": [6, 11], "top": 19, "boot": 2, "side_x": 9, "mat": OLIVE, "boot_mat": SHOE},
		"mats": {
			"Y": {"pal": SOU, "shape": SPHERE}, "y": {"pal": SOU, "tone": 2},
			"W": {"pal": BEARD_W, "shape": SPHERE}, "m": {"pal": BEARD_W, "tone": 3},
			"J": {"pal": KNIT, "shape": CYL}, "V": {"pal": OLIVE, "shape": CYL},
			"v": {"pal": OLIVE, "tone": 3},
			"w": {"pal": WOOD, "tone": 2}, "l": {"col": Color("#c8dce8")},
			"o": {"col": Color("#ff4a4a")}, "O": {"col": Color("#ffffff")},
		},
		"down": [
			"....................",
			"..................wl",
			"..................wl",
			"........YYY......w.l",
			".......YYYYY.....w.l",
			"......YYYYYYY...w..o",
			"....yyyyyyyyyyy.w..O",
			"....yySSSSSSSyyw....",
			"......SSeSeSS..w....",
			"......WSSmSSW.w.....",
			".......WWWWW..w.....",
			".....JJJJJJJJn......",
			"....JJJvJJJvJJJ.....",
			"...JJVVVVVVVVVJ.....",
			"...JJVVVVVVVVVJ.....",
			"...JJVVVVVVVVV......",
			"...NNVVVVVVVVV......",
			".....VVVVVVVVV......",
			".....VVVVVVVVV......",
			"......VVV.VVV.......",
		],
		"up": [
			"....................",
			".w..................",
			"lw..................",
			"l.w.....YYY.........",
			"l.w....YYYYY........",
			"o..w..YYYYYYY.......",
			"O..wyyyyyyyyyyy.....",
			"....wyyyyyyyyy......",
			"....wyyyyyyyyy......",
			"....w.yyyyyyy.......",
			"....w..SSSSS........",
			".....JJJJJJJJJ......",
			"....JJJvJJJvJJJ.....",
			"....JVVVVVVVVVJJ....",
			"....JVVVVVVVVVJJ....",
			".....VVVVVVVVVJJ....",
			".....VVVVVVVVVNN....",
			".....VVVVVVVVV......",
			".....VVVVVVVVV......",
			"......VVV.VVV.......",
		],
		"right": [
			"....................",
			".w..................",
			"l.w.................",
			"l..w....YYYY........",
			"l...w..YYYYYY.......",
			"o.....YYYYYYYY......",
			"O..yyyyyyyyyyyyy....",
			"...yyyyySSSSSS......",
			"....yyyySSSeSSS.....",
			".....yyyWWSSmW......",
			"........WWWWW.......",
			".......JJJJJn.......",
			"......JJJvJJJ.......",
			"......JJVVVVVV......",
			"......JJVVVVVV......",
			"......JJVVVVVV......",
			"......VVVVVVVV......",
			"......VVVVVVVV......",
			"......VVVVVVVV......",
			".......VVVVVV.......",
		],
	},
	"child_pip": {
		"skin": SKIN_LIGHT, "neck": 16, "bob": true, "sway": [], "shadow": 4, "bounce": true,
		"legs": {"x": [7, 10], "top": 21, "boot": 1, "side_x": 8, "mat": SHORTS, "boot_mat": BOOT},
		"mats": {
			"H": {"pal": HAIR_PIP, "shape": SPHERE},
			"Y": {"pal": SUN, "shape": HCYL}, "y": {"pal": SUN, "tone": 2},
			"T": {"pal": CORAL, "shape": CYL},
		},
		"down": [
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			".......H..H.........",
			"......HHHHHH.H......",
			".....HHHHHHHHH......",
			".....HHSHHSSHH......",
			".....HSeSSSeSH......",
			".....HSpSSSpSH......",
			"......SSSmSSS.......",
			"......YYYYYYY.......",
			".....YYYYYYYYYy.....",
			".....TTTTTYYTT......",
			".....NTTTTYYTN......",
			"......TTTTyyT.......",
		],
		"up": [
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			"........H..H........",
			".....H.HHHHHH.......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			".....HHHHHHHHH......",
			"......HHHHHHH.......",
			"......YYYYYYY.......",
			"....yYYYYYYYYY......",
			".....TTYYTTTTT......",
			".....NTYYTTTTN......",
			"......TyyTTTT.......",
		],
		"right": [
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			"....................", "....................", "....................",
			".....H..H...........",
			"......HHHHHH........",
			".....HHHHHHHH.......",
			".....HHHHHHHSS......",
			".....HHHHHHSeS......",
			".....HHHHHSSpSS.....",
			"......HHHSSSm.......",
			".....YYYYYYYY.......",
			"...YYYYYYYYYY.......",
			"..yy.TTTTTTT........",
			"......TTNTTT........",
			"......TTTTTT........",
		],
	},
}

static var _cache := {}       # id -> {"tex", "img", "frames", "mats", "top"}
static var _portraits := {}


static func ensure(id: String) -> void:
	if not _cache.has(id):
		_bake(id if NPCS.has(id) else "child_pip", id)


static func atlas(id: String) -> ImageTexture:
	ensure(id)
	return _cache[id].tex


static func image(id: String) -> Image:
	ensure(id)
	return _cache[id].img


static func frame(id: String, anim: String, dir: String, i: int) -> Rect2:
	ensure(id)
	var arr: Array = _cache[id].frames[anim + "_" + dir]
	return arr[posmod(i, arr.size())]


## Frame row of the top of the head (for markers above it).
static func head_top(id: String) -> int:
	ensure(id)
	return _cache[id].top


static func shadow_half_width(id: String) -> int:
	return NPCS.get(id, NPCS.child_pip).shadow


## 32x32 head-and-shoulders portrait (2x nearest-scaled crop of the front idle frame).
## Accepts an npc id, "player", or a display name from Dialogue ("Elder Maren", "You").
## Unknown input returns a transparent 32x32 texture (never null).
static func portrait(npc_id: String) -> Texture2D:
	var id := npc_id
	if not NPCS.has(id) and id != "player":
		id = ""
		for k in DialogueScript.NAMES:
			if DialogueScript.NAMES[k] == npc_id:
				id = k
	if _portraits.has(id):
		return _portraits[id]
	var crop: Image
	if id == "player":
		var r: Rect2 = PlayerArt.frame("idle", "down", 0).rect
		crop = PlayerArt.image().get_region(Rect2i(int(r.position.x), int(r.position.y), 16, 16))
	elif NPCS.has(id):
		var r := frame(id, "idle", "down", 0)
		var y0 := clampi(head_top(id) - 1, 0, FH - 16)
		crop = image(id).get_region(Rect2i(int(r.position.x) + CX - 8, int(r.position.y) + y0, 16, 16))
	else:
		crop = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	crop.resize(32, 32, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(crop)
	_portraits[id] = tex
	return tex


# --- bake ----------------------------------------------------------------------------

static func _bake(src: String, id: String) -> void:
	var d: Dictionary = NPCS[src]
	var mats := _materials(d)
	var img := Image.create(COLS * FW, ANIM_ORDER.size() * DIRS.size() * FH, false, Image.FORMAT_RGBA8)
	var frames := {}
	var row := 0
	for anim in ANIM_ORDER:
		for dir in DIRS:
			var list: Array = []
			for i in ANIM_LEN[anim]:
				var g := _compose(d, anim, dir, i)
				var at := Vector2i(i * FW, row * FH)
				img.blit_rect(_render(g, mats), Rect2i(0, 0, FW, FH), at)
				list.append(Rect2(at, Vector2(FW, FH)))
			frames[anim + "_" + dir] = list
			row += 1
	var top := FH
	for y in FH:  # first opaque row near the centre column of the front idle frame
		for x in range(CX - 4, CX + 5):
			if img.get_pixel(x, 2 * FH * 0 + y).a > 0.0 and y < top:
				top = y
	_cache[id] = {"tex": ImageTexture.create_from_image(img), "img": img, "frames": frames, "top": top}


static func _materials(d: Dictionary) -> Dictionary:
	var skin: Array = d.skin
	var legs: Dictionary = d.legs
	var m := {
		"S": {"pal": skin, "shape": SPHERE}, "N": {"pal": skin, "tone": 1}, "n": {"pal": skin, "tone": 1},
		"e": {"col": Color("#24162e")}, "p": {"col": Color("#f59a98")},
		"m": {"pal": skin, "tone": 3}, "M": {"col": Color("#5a1e2e")},
		"L": {"pal": legs.mat, "shape": CYL}, "K": {"pal": legs.boot_mat, "shape": SPHERE},
		"1": {"pal": legs.mat, "tone": 3}, "2": {"pal": legs.boot_mat, "tone": 3},
	}
	m.merge(d.mats, true)
	return m


# --- compose -------------------------------------------------------------------------

static func _blank() -> Array:
	var g := []
	g.resize(FW * FH)
	g.fill(".")
	return g


static func _put(g: Array, x: int, y: int, ch: String) -> void:
	if x >= 0 and y >= 0 and x < FW and y < FH:
		g[y * FW + x] = ch


static func _cell(g: Array, x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= FW or y >= FH:
		return "."
	return g[y * FW + x]


static func _compose(d: Dictionary, anim: String, dir: String, i: int) -> Array:
	var base := "right" if dir == "left" else dir
	var side := base == "right"
	var rows: Array = d[base]
	var neck: int = d.neck
	var bob := 0
	var head_dy := 0
	var swing := 0
	var sway := 0
	var mouth := false
	var gesture := false
	var lift := [0, 0]      # front/back: [left leg, right leg]; side: [near, far]
	var stride := [1, -1]   # side only: foot offsets [near, far]
	match anim:
		"idle":
			head_dy = [0, 0, 1, 1][i]
			if d.get("bounce", false):
				bob = [0, 1, 0, 1][i]
				head_dy = 0
		"walk":
			if d.bob:
				bob = [0, 1, 0, 0, 1, 0][i]
			swing = [1, 0, -1, -1, 0, 1][i]
			sway = ([-1, -1, 0, -1, -1, 0] if side else [1, 1, 0, -1, -1, 0])[i]
			if side:
				stride = [[2, -2], [1, -1], [0, 0], [-2, 2], [-1, 1], [0, 0]][i]
				lift = [[0, 0], [0, 1], [0, 1], [0, 0], [1, 0], [1, 0]][i]
			else:
				lift = [[0, 0], [1, 0], [0, 0], [0, 0], [0, 1], [0, 0]][i]
		"talk":
			head_dy = [0, 1, 0][i]
			mouth = i != 1
			gesture = i == 2
	var g := _blank()
	_legs(g, d.legs, base, stride, lift)
	# body layer (rows >= neck), then head layer (rows < neck) on top
	var body := _blank()
	var head := _blank()
	for y in rows.size():
		var s: String = rows[y]
		var dst: Array = head if y < neck else body
		var dy := bob + (head_dy if y < neck else 0)
		var dx: int = sway if y in d.sway else 0
		for x in s.length():
			if s[x] != ".":
				_put(dst, x + OX + dx, y + dy, s[x])
	_hands(body, base, swing, gesture)
	for layer in [body, head]:
		for k in layer.size():
			if layer[k] != ".":
				g[k] = layer[k]
	for k in g.size():
		if mouth and g[k] == "m":
			g[k] = "M"
		elif anim == "idle" and i % 2 == 1 and (g[k] == "o" or g[k] == "O"):
			g[k] = "O" if g[k] == "o" else "o"  # ember flicker / bobber blink
	if dir == "left":
		var m := _blank()
		for y in FH:
			for x in FW:
				_put(m, 2 * CX - x, y, _cell(g, x, y))
		g = m
	return g


static func _legs(g: Array, legs: Dictionary, base: String, stride: Array, lift: Array) -> void:
	var top: int = legs.top
	var boot: int = legs.boot
	if base == "right":
		var cx: int = legs.side_x + OX
		for k in [1, 0]:  # far leg first, near leg over it
			var foot: int = FOOT - lift[k]
			var h := maxi(1, foot - top + 1)
			for y in range(top, foot + 1):
				var dx := roundi(float(stride[k]) * (y - top + 1) / h)
				var is_boot := y > foot - boot
				var ch := ("K" if is_boot else "L") if k == 0 else ("2" if is_boot else "1")
				_put(g, cx + dx - 1, y, ch)
				_put(g, cx + dx, y, ch)
				if y == foot:
					_put(g, cx + dx + 1, y, ch)  # toe
		return
	for k in 2:
		var x: int = legs.x[k] + OX
		var foot: int = FOOT - lift[k]
		for y in range(top, foot + 1):
			var ch := "K" if y > foot - boot else "L"
			if lift[k] > 0:
				ch = "2" if ch == "K" else "1"
			_put(g, x, y, ch)
			_put(g, x + 1, y, ch)


## Walk: free hands ("N") swing; talk gesture: the outermost free hand lifts.
static func _hands(g: Array, base: String, swing: int, gesture: bool) -> void:
	var hands: Array[Vector2i] = []
	for k in g.size():
		if g[k] == "N":
			hands.append(Vector2i(k % FW, k / FW))
	if hands.is_empty():
		return
	var moves := {}
	if gesture:
		var best := hands[0]
		for h in hands:
			if absi(h.x - CX) > absi(best.x - CX):
				best = h
		var out := 0 if base == "right" else signi(best.x - CX)
		moves[best] = best + Vector2i(out if base != "right" else 1, -2)
	elif swing != 0:
		for h in hands:
			if base == "right":
				moves[h] = h + Vector2i(swing, 0)
			else:
				moves[h] = h + Vector2i(0, swing if h.x < CX else -swing)
	for h in moves:
		var up := _cell(g, h.x, h.y - 1)
		var to: Vector2i = moves[h]
		g[h.y * FW + h.x] = up if (to.y > h.y and up != "." and up != "N") else "."
	for h in moves:
		var to: Vector2i = moves[h]
		_put(g, to.x, to.y, "N")


# --- shade + outline (as player_art.gd) ------------------------------------------------

static func _render(g: Array, mats: Dictionary) -> Image:
	var img := Image.create(FW, FH, false, Image.FORMAT_RGBA8)
	var boxes := {}
	for y in FH:
		for x in FW:
			var ch: String = g[y * FW + x]
			if ch == "." or not mats.has(ch) or not mats[ch].has("shape"):
				continue
			var r: Rect2i = boxes.get(ch, Rect2i(x, y, 1, 1))
			boxes[ch] = r.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
	var light := LIGHT.normalized()
	for y in FH:
		for x in FW:
			var ch: String = g[y * FW + x]
			if ch == ".":
				continue
			if not mats.has(ch):
				push_error("npc_art: unknown material '%s'" % ch)
				continue
			var m: Dictionary = mats[ch]
			if m.has("col"):
				img.set_pixel(x, y, m.col)
			elif m.has("tone"):
				img.set_pixel(x, y, m.pal[m.tone])
			else:
				img.set_pixel(x, y, m.pal[_tone(g, x, y, boxes[ch], m.shape, light)])
	var out := img.duplicate()
	for y in FH:
		for x in FW:
			if g[y * FW + x] != ".":
				continue
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var n := _cell(g, x + d.x, y + d.y)
				if n != "." and mats.has(n):
					var m: Dictionary = mats[n]
					var base: Color = m.col if m.has("col") else m.pal[3]
					out.set_pixel(x, y, base.lerp(INK, 0.72))
					break
	return out


static func _tone(g: Array, x: int, y: int, box: Rect2i, shape: int, light: Vector3) -> int:
	var c := Vector2(box.position) + Vector2(box.size) * 0.5
	var hs := Vector2(box.size) * 0.5
	var u := (x + 0.5 - c.x) / maxf(hs.x, 1.0)
	var v := (y + 0.5 - c.y) / maxf(hs.y, 1.0)
	var n: Vector3
	match shape:
		SPHERE:
			n = Vector3(u, v, sqrt(maxf(0.08, 1.0 - u * u - v * v)))
		CYL:
			n = Vector3(u, v * 0.35, sqrt(maxf(0.08, 1.0 - u * u)))
		_:
			n = Vector3(u * 0.35, v, sqrt(maxf(0.08, 1.0 - v * v)))
	var dd := n.normalized().dot(light)
	if _cell(g, x + 1, y) == "." or _cell(g, x, y + 1) == ".":
		dd -= 0.2
	if _cell(g, x - 1, y) == "." or _cell(g, x, y - 1) == ".":
		dd += 0.12
	if dd > 0.8:
		return 0
	if dd > 0.5:
		return 1
	if dd > 0.15:
		return 2
	return 3
