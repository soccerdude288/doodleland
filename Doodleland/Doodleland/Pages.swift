import CoreGraphics
import UIKit

// Shorthand builders that keep the page data below compact.
fileprivate func C(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Prim { .circle(cx: cx, cy: cy, r: r) }
fileprivate func E(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rot: CGFloat = 0) -> Prim { .ellipse(cx: cx, cy: cy, rx: rx, ry: ry, rot: rot) }
fileprivate func R(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rx: CGFloat = 0) -> Prim { .rect(x: x, y: y, w: w, h: h, rx: rx) }
fileprivate func P(_ pts: [[CGFloat]]) -> Prim { .poly(pts.map { CGPoint(x: $0[0], y: $0[1]) }) }
fileprivate func D(_ d: String) -> Prim { .path(d) }
fileprivate func rg(_ id: String, _ p: Prim) -> Region { Region(id: id, prim: p) }
fileprivate func dc(_ p: Prim, fill: String? = nil, stroke: String? = nil, sw: CGFloat = 0) -> Decor {
    Decor(prim: p, fill: fill.map { UIColor(hex: $0) }, stroke: stroke.map { UIColor(hex: $0) }, sw: sw)
}
fileprivate let INK = "2b2b2b"
fileprivate func page(_ id: String, _ theme: String, _ name: String, _ w: CGFloat, _ h: CGFloat,
                      _ regions: [Region], _ decor: [Decor]) -> ColoringPage {
    ColoringPage(id: id, theme: theme, name: name, w: w, h: h, regions: regions, decor: decor)
}

let PAGES: [ColoringPage] = [
    // ---------------- ANIMALS ----------------
    page("cat", "animals", "Kitty", 360, 360, [
        rg("earL", P([[88,130],[70,28],[168,108]])),
        rg("earR", P([[272,130],[290,28],[192,108]])),
        rg("head", C(180,210,122)),
        rg("innerL", P([[100,116],[88,56],[150,110]])),
        rg("innerR", P([[260,116],[272,56],[210,110]])),
        rg("eyeL", E(140,188,18,26)),
        rg("eyeR", E(220,188,18,26)),
        rg("nose", P([[166,236],[194,236],[180,256]])),
    ], [
        dc(C(140,194,7), fill: INK), dc(C(220,194,7), fill: INK),
        dc(D("M180 256 Q180 280 156 286 M180 256 Q180 280 204 286"), stroke: INK, sw: 5),
        dc(D("M70 232 L20 218 M72 252 L22 256 M290 232 L340 218 M288 252 L338 256"), stroke: INK, sw: 5),
    ]),
    page("bear", "animals", "Bear Cub", 360, 360, [
        // ears hugging the top of the head, lower and closer in
        rg("earL", C(120,132,38)), rg("earR", C(240,132,38)),
        rg("head", C(180,210,120)),
        rg("inEarL", C(120,132,18)), rg("inEarR", C(240,132,18)),
        // smaller muzzle, set low on the face
        rg("snout", E(180,258,58,42)),
    ], [
        // two friendly eyes set above the muzzle
        dc(C(148,202,11), fill: INK), dc(C(212,202,11), fill: INK),
        // nose on the muzzle + smile
        dc(E(180,246,18,13), fill: INK),
        dc(D("M180 259 L180 274 M180 274 Q180 290 164 290 M180 274 Q180 290 196 290"), stroke: INK, sw: 5),
        dc(C(124,234,12), fill: "ff9bbf"), dc(C(236,234,12), fill: "ff9bbf"),
    ]),
    page("puppy", "animals", "Puppy", 360, 360, [
        rg("earL", E(96,172,38,72,16)), rg("earR", E(264,172,38,72,-16)),
        rg("head", C(180,205,114)), rg("snout", E(180,256,62,46)),
    ], [
        dc(C(148,188,12), fill: INK), dc(C(212,188,12), fill: INK),
        dc(E(180,240,20,15), fill: INK),
        dc(D("M180 255 L180 272 M180 272 Q180 288 160 290 M180 272 Q180 288 200 290"), stroke: INK, sw: 5),
    ]),
    page("bunny", "animals", "Bunny", 360, 360, [
        rg("earL", E(150,96,24,78)), rg("earR", E(212,96,24,78)),
        rg("head", E(181,234,102,96)),
        rg("inEarL", E(150,100,11,54)), rg("inEarR", E(212,100,11,54)),
    ], [
        dc(C(150,224,11), fill: INK), dc(C(212,224,11), fill: INK),
        dc(P([[170,246],[192,246],[181,260]]), fill: "ff9bbf"),
        dc(D("M181 260 Q181 276 164 278 M181 260 Q181 276 198 278"), stroke: INK, sw: 4),
        dc(D("M150 268 L96 258 M152 282 L100 286 M212 268 L266 258 M210 282 L262 286"), stroke: INK, sw: 4),
    ]),
    page("chick", "animals", "Chick", 360, 360, [
        rg("body", E(180,224,100,92)),
        // a small tucked wing on the body's side (reads as a wing, not a second outline)
        rg("wing", D("M132 224 C108 226 94 248 100 274 C124 268 142 250 148 228 C146 224 140 222 132 224 Z")),
        rg("beak", P([[276,222],[308,236],[276,250]])),
        // two little feet attached to the bottom of the body, clearly separated
        rg("footL", D("M150 310 L150 336 L134 348 L146 340 L150 350 L154 340 L166 348 L150 336 Z")),
        rg("footR", D("M210 310 L210 336 L194 348 L206 340 L210 350 L214 340 L226 348 L210 336 Z")),
    ], [
        // two symmetric eyes near the top of the face
        dc(C(160,196,12), fill: INK), dc(C(216,196,12), fill: INK),
        // gentle smile below the eyes
        dc(D("M162 244 Q188 264 214 244"), stroke: INK, sw: 4),
        // blush set BELOW the eyes (not where the second eye belongs)
        dc(C(138,224,10), fill: "ff9bbf"), dc(C(238,224,10), fill: "ff9bbf"),
        // head tuft feathers attached to the top of the head (roots touch the body)
        dc(D("M166 134 C162 116 160 102 166 92 M182 134 C180 114 182 100 188 90 M198 134 C198 116 202 104 210 96"), stroke: "f6a623", sw: 6),
    ]),
    page("ladybug", "animals", "Ladybug", 360, 360, [
        rg("body", C(180,214,120)), rg("head", C(180,84,40)),
        rg("spot1", C(138,182,19)), rg("spot2", C(226,188,19)),
        rg("spot3", C(146,256,19)), rg("spot4", C(220,262,19)),
    ], [
        dc(D("M180 100 L180 330"), stroke: INK, sw: 5),
        dc(C(162,88,7), fill: INK), dc(C(198,88,7), fill: INK),
        dc(D("M158 54 Q146 34 128 30 M202 54 Q214 34 232 30"), stroke: INK, sw: 4),
        dc(C(126,28,9), fill: INK), dc(C(234,28,9), fill: INK),
    ]),
    // ---------------- FOOD ----------------
    page("icecream", "food", "Ice Cream", 320, 420, [
        rg("cone", P([[100,222],[220,222],[160,392]])),
        rg("scoopB", C(160,196,86)), rg("scoopT", C(160,118,68)), rg("cherry", C(160,58,27)),
    ], [
        dc(D("M118 246 L150 360 M160 240 L160 372 M202 246 L170 360"), stroke: INK, sw: 4),
        dc(D("M104 270 L216 270 M114 300 L206 300"), stroke: INK, sw: 4),
        dc(D("M160 32 Q176 14 196 22"), stroke: INK, sw: 5),
    ]),
    page("apple", "food", "Apple", 360, 380, [
        rg("body", D("M180 120 C112 110 84 168 84 224 C84 300 132 348 180 348 C228 348 276 300 276 224 C276 168 248 110 180 120 Z")),
        rg("leaf", D("M196 104 C232 78 268 84 272 96 C250 128 214 126 196 104 Z")),
    ], [
        dc(D("M182 122 C180 96 176 80 168 66"), stroke: "6b4a2b", sw: 7),
        dc(D("M150 168 Q132 188 138 214"), stroke: INK, sw: 4),
    ]),
    page("cupcake", "food", "Cupcake", 360, 400, [
        rg("cup", P([[112,244],[248,244],[230,376],[130,376]])),
        rg("frosting", D("M100 246 C100 204 132 182 156 192 C166 156 214 156 224 192 C252 182 268 206 262 246 Z")),
        rg("cherry", C(180,158,22)),
    ], [
        dc(D("M150 250 L142 372 M180 250 L180 374 M210 250 L218 372"), stroke: INK, sw: 4),
        dc(D("M180 138 Q196 118 216 126"), stroke: "7a4a2a", sw: 5),
    ]),
    page("melon", "food", "Watermelon", 360, 240, [
        rg("rind", D("M44 70 A136 136 0 0 0 316 70 Z")),
        rg("flesh", D("M76 70 A104 104 0 0 0 284 70 Z")),
    ], [
        dc(E(150,110,6,9), fill: INK), dc(E(195,100,6,9), fill: INK),
        dc(E(180,150,6,9), fill: INK), dc(E(225,120,6,9), fill: INK), dc(E(120,130,6,9), fill: INK),
    ]),
    page("berry", "food", "Strawberry", 340, 400, [
        rg("body", D("M170 130 C108 130 90 182 100 226 C112 296 150 348 170 348 C190 348 228 296 240 226 C250 182 232 130 170 130 Z")),
        rg("leaf", P([[122,128],[140,108],[156,126],[170,104],[184,126],[200,108],[218,128]])),
    ], [
        dc(C(140,200,4), fill: INK), dc(C(186,188,4), fill: INK), dc(C(204,230,4), fill: INK),
        dc(C(150,256,4), fill: INK), dc(C(196,282,4), fill: INK), dc(C(124,240,4), fill: INK),
    ]),
    // ---------------- CARS ----------------
    page("car", "cars", "Little Car", 420, 300, [
        rg("body", R(34,150,352,92,34)),
        rg("cabin", P([[128,150],[168,92],[296,92],[332,150]])),
        rg("window", P([[180,144],[206,104],[262,104],[284,144]])),
        rg("wheelL", C(126,244,42)), rg("wheelR", C(312,244,42)),
        rg("hubL", C(126,244,17)), rg("hubR", C(312,244,17)),
        rg("light", C(372,178,15)),
    ], [
        dc(D("M232 96 L232 148"), stroke: INK, sw: 5),
        dc(D("M60 192 L96 192"), stroke: INK, sw: 5),
    ]),
    page("truck", "cars", "Truck", 440, 320, [
        rg("trailer", R(150,120,244,124,14)), rg("cab", R(40,160,110,84,14)),
        rg("window", R(54,170,56,46,8)),
        rg("wheel1", C(96,280,36)), rg("wheel2", C(252,280,36)), rg("wheel3", C(338,280,36)),
        rg("hub1", C(96,280,14)), rg("hub2", C(252,280,14)), rg("hub3", C(338,280,14)),
    ], [ dc(D("M272 124 L272 240"), stroke: INK, sw: 4) ]),
    page("boat", "cars", "Sailboat", 420, 360, [
        rg("hull", P([[60,252],[360,252],[322,322],[98,322]])),
        rg("sailBig", P([[200,70],[200,240],[96,240]])),
        rg("sailSmall", P([[214,92],[214,240],[316,240]])),
    ], [
        dc(D("M206 58 L206 252"), stroke: INK, sw: 5),
        dc(D("M40 300 Q70 312 100 300 T160 300 M260 306 Q290 318 320 306 T380 306"), stroke: "4aa8ff", sw: 4),
    ]),
    page("train", "cars", "Train", 410, 340, [
        rg("body", R(54,152,250,108,18)), rg("cab", R(250,64,94,88,14)),
        rg("funnel", R(88,80,46,74,8)), rg("window", C(296,126,22)),
        rg("wheelB1", C(108,274,36)), rg("wheelB2", C(244,274,36)), rg("wheelS", C(330,280,26)),
        rg("hubB1", C(108,274,13)), rg("hubB2", C(244,274,13)),
    ], [
        dc(C(96,56,14), stroke: INK, sw: 4), dc(C(124,40,11), stroke: INK, sw: 4),
        dc(D("M40 314 L390 314"), stroke: INK, sw: 4),
    ]),
    // ---------------- SEA ----------------
    page("fish", "sea", "Happy Fish", 380, 320, [
        rg("tail", P([[268,160],[356,96],[356,224]])),
        rg("body", E(168,160,130,92)),
        rg("finTop", P([[130,80],[212,80],[168,36]])),
        rg("finBot", P([[130,240],[212,240],[168,284]])),
        rg("eye", C(94,132,20)),
    ], [
        dc(C(94,132,9), fill: INK),
        dc(D("M70 178 Q96 200 128 180"), stroke: INK, sw: 5),
        dc(C(40,86,15), stroke: INK, sw: 5), dc(C(64,52,10), stroke: INK, sw: 5),
    ]),
    page("whale", "sea", "Whale", 400, 320, [
        // rounded whale body
        rg("body", E(176,196,150,100)),
        // proper two-lobed tail fluke at the back-right
        rg("tail", D("M300 196 C330 176 360 150 384 150 C374 172 366 188 360 196 C366 204 374 220 384 242 C360 242 330 216 300 196 Z")),
        // side fin low on the body
        rg("fin", D("M150 268 C158 296 184 304 206 296 C196 280 178 268 162 262 Z")),
    ], [
        // water spout rising from the blowhole
        dc(D("M150 100 Q150 60 132 44 M150 100 Q150 60 168 44 M150 100 Q150 66 150 48"), stroke: "4aa8ff", sw: 5),
        dc(C(132,40,6), fill: "bfe6ff"), dc(C(168,40,6), fill: "bfe6ff"), dc(C(150,34,7), fill: "bfe6ff"),
        // two symmetric friendly eyes
        dc(C(118,176,9), fill: INK), dc(C(176,176,9), fill: INK),
        // gentle smile
        dc(D("M108 212 Q150 240 192 212"), stroke: INK, sw: 5),
        // blush
        dc(C(96,200,10), fill: "ff9bbf"), dc(C(198,200,10), fill: "ff9bbf"),
    ]),
    page("crab", "sea", "Crab", 380, 320, [
        // rounded shell body (dome on top, gently rounded bottom)
        rg("body", D("M70 224 C70 156 122 120 190 120 C258 120 310 156 310 224 C310 262 270 286 190 286 C110 286 70 262 70 224 Z")),
        // two pincer claws: rounded blob with a clear open notch
        rg("clawL", D("M84 150 C58 150 40 168 40 192 C40 206 50 216 64 218 L64 200 L86 196 L64 192 C66 170 74 156 96 156 Z")),
        rg("clawR", D("M296 150 C322 150 340 168 340 192 C340 206 330 216 316 218 L316 200 L294 196 L316 192 C314 170 306 156 284 156 Z")),
        // short eye stalks
        rg("eyeL", C(160,108,16)), rg("eyeR", C(220,108,16)),
    ], [
        // legs along the sides (3 per side)
        dc(D("M86 232 Q52 238 36 224 M88 252 Q52 264 34 256 M92 270 Q60 286 44 284"), stroke: INK, sw: 5),
        dc(D("M294 232 Q328 238 344 224 M292 252 Q328 264 346 256 M288 270 Q320 286 336 284"), stroke: INK, sw: 5),
        // eye stalks connecting eyes to shell
        dc(D("M160 124 L162 152 M220 124 L218 152"), stroke: INK, sw: 5),
        // pupils + friendly face
        dc(C(162,110,7), fill: INK), dc(C(218,110,7), fill: INK),
        dc(D("M158 184 Q190 208 222 184"), stroke: INK, sw: 5),
        dc(C(132,176,11), fill: "ff9bbf"), dc(C(248,176,11), fill: "ff9bbf"),
    ]),
    page("turtle", "sea", "Turtle", 380, 320, [
        // high domed shell with a gently rounded underside
        rg("shell", D("M52 214 C52 136 104 94 174 94 C244 94 296 136 296 214 C296 240 256 256 174 256 C92 256 52 240 52 214 Z")),
        // friendly head poking out to the right on a short neck
        rg("head", D("M292 192 C320 192 342 206 342 226 C342 246 320 260 292 258 C272 256 258 244 258 226 C258 208 272 192 292 192 Z")),
        // four rounded paddle / flipper feet (clearly feet, not wheels)
        rg("footFL", D("M118 244 C100 254 90 274 96 292 C116 294 134 282 140 260 C136 250 128 246 118 244 Z")),
        rg("footFR", D("M232 246 C252 254 270 252 282 268 C268 282 246 284 228 276 C218 270 216 256 232 246 Z")),
        rg("footBL", D("M70 230 C50 234 34 246 30 262 C48 266 68 260 80 246 C80 238 76 232 70 230 Z")),
        // little pointed tail tucked at the back-left
        rg("tail", D("M58 218 C42 220 28 228 22 238 C38 240 52 236 64 230 C64 224 62 220 58 218 Z")),
    ], [
        // friendly face on the head
        dc(C(304,216,7), fill: INK),
        dc(D("M298 238 Q312 246 326 238"), stroke: INK, sw: 4),
        dc(C(288,234,8), fill: "ff9bbf"),
        // soft curved scute plates on the dome (organic petals, NOT a straight grid)
        dc(D("M174 124 C150 124 138 142 142 162 C156 168 192 168 206 162 C210 142 198 124 174 124 Z"), stroke: INK, sw: 4),
        dc(D("M142 168 C120 168 104 182 102 200 C120 212 146 208 158 192 C160 182 154 172 142 168 Z"), stroke: INK, sw: 4),
        dc(D("M206 168 C228 168 244 182 246 200 C228 212 202 208 190 192 C188 182 194 172 206 168 Z"), stroke: INK, sw: 4),
        dc(D("M174 178 C158 178 148 190 152 206 C166 214 182 214 196 206 C200 190 190 178 174 178 Z"), stroke: INK, sw: 4),
    ]),
    page("starfish", "sea", "Starfish", 360, 360, [
        rg("star", starPoints(cx: 180, cy: 196, n: 5, ro: 138, ri: 60)),
        rg("center", C(180,200,42)),
    ], [
        dc(C(166,192,6), fill: INK), dc(C(196,192,6), fill: INK),
        dc(D("M166 212 Q181 224 196 212"), stroke: INK, sw: 4),
        dc(C(180,96,6), stroke: INK, sw: 3), dc(C(96,230,6), stroke: INK, sw: 3), dc(C(264,230,6), stroke: INK, sw: 3),
    ]),
    // ---------------- SPACE ----------------
    page("rocket", "space", "Rocket", 300, 420, [
        rg("nose", P([[108,132],[192,132],[150,52]])),
        rg("body", R(104,130,92,184,22)),
        rg("finL", P([[104,248],[56,338],[104,322]])),
        rg("finR", P([[196,248],[244,338],[196,322]])),
        rg("window", C(150,188,36)),
        rg("flame", P([[116,314],[184,314],[150,388]])),
    ], [
        dc(C(150,188,22), stroke: INK, sw: 5),
        dc(D("M104 268 L196 268"), stroke: INK, sw: 4),
    ]),
    page("planet", "space", "Planet", 380, 360, [
        rg("ring", E(190,196,176,50,-16)),
        rg("planet", C(190,188,108)),
    ], [
        dc(C(150,150,18), stroke: INK, sw: 4), dc(C(226,210,26), stroke: INK, sw: 4), dc(C(196,138,11), stroke: INK, sw: 4),
        dc(D("M48 70 l8 0 m-4 -4 l0 8 M330 96 l8 0 m-4 -4 l0 8 M58 300 l8 0 m-4 -4 l0 8"), stroke: "f6c945", sw: 4),
    ]),
    page("star", "space", "Shiny Star", 360, 360, [
        rg("star", starPoints(cx: 180, cy: 188, n: 5, ro: 140, ri: 60)),
    ], [
        dc(C(150,176,12), fill: INK), dc(C(210,176,12), fill: INK),
        dc(D("M150 214 Q180 240 210 214"), stroke: INK, sw: 5),
        dc(C(126,200,8), fill: "ff9bbf"), dc(C(234,200,8), fill: "ff9bbf"),
    ]),
    page("moon", "space", "Moon", 360, 360, [
        rg("moon", D("M252 60 A150 150 0 1 0 252 316 A110 110 0 0 1 252 60 Z")),
    ], [
        dc(C(90,130,16), stroke: INK, sw: 4), dc(C(70,190,12), stroke: INK, sw: 4), dc(C(96,250,11), stroke: INK, sw: 4),
        dc(D("M300 90 l10 0 m-5 -5 l0 10 M312 280 l10 0 m-5 -5 l0 10"), stroke: "f6c945", sw: 4),
    ]),
    page("ufo", "space", "UFO", 400, 320, [
        rg("saucer", E(200,214,152,46)),
        rg("dome", D("M124 206 A82 64 0 0 1 276 206 Z")),
        rg("light1", C(126,226,12)), rg("light2", C(200,236,12)), rg("light3", C(274,226,12)),
    ], [
        dc(D("M170 168 Q200 156 230 168"), stroke: INK, sw: 4),
        dc(D("M150 258 L120 312 M250 258 L280 312"), stroke: "9be08a", sw: 4),
    ]),
    // ---------------- DINOS ----------------
    page("dino", "dinos", "Dino", 420, 340, [
        // curving tail with the spikes built into its silhouette, sweeping low-left
        rg("tail", D("M112 232 C76 252 42 258 14 248 C32 242 48 232 62 220 C48 224 36 222 28 212 C50 212 70 206 88 198 C100 208 108 220 112 232 Z")),
        // rounded plump baby body, centered a touch left to make room for the head
        rg("body", E(176,232,116,82)),
        // short neck flowing up into a proportional head (pulled in from the corner)
        rg("neck", D("M222 180 C242 138 272 118 300 118 C308 144 300 172 274 198 C252 202 234 196 222 180 Z")),
        rg("head", D("M292 86 C330 86 356 110 356 146 C356 178 332 198 298 198 C274 198 256 182 256 158 C256 116 270 86 292 86 Z")),
        // two little legs
        rg("legL", R(142,288,42,52,16)), rg("legR", R(204,288,42,52,16)),
        // a little stubby arm at the front of the chest
        rg("arm", D("M252 226 C268 228 280 240 280 254 C280 264 272 270 264 266 C252 260 246 246 246 234 C246 228 248 226 252 226 Z")),
    ], [
        // small spikes running along the back/neck (sit on the silhouette)
        dc(D("M138 156 Q148 128 166 152"), stroke: INK, sw: 5),
        dc(D("M174 146 Q186 118 202 144"), stroke: INK, sw: 5),
        dc(D("M210 138 Q224 112 238 136"), stroke: INK, sw: 5),
        // friendly face: eye, smile, blush, nostril
        dc(C(318,134,8), fill: INK),
        dc(D("M316 168 Q330 178 344 168"), stroke: INK, sw: 4),
        dc(C(300,160,9), fill: "ff9bbf"),
        dc(C(348,154,3), fill: INK),
    ]),
    page("stego", "dinos", "Stego", 440, 340, [
        // arched-back body: rises in the middle, dips to head (left) and tail (right)
        rg("body", D("M96 232 C96 168 150 130 220 130 C290 130 332 168 332 222 C332 250 300 268 232 268 C150 268 96 262 96 232 Z")),
        // tapering tail sweeping out to the right
        rg("tail", D("M326 214 C372 206 408 208 432 224 C404 230 372 240 340 250 C328 246 322 232 326 214 Z")),
        // distinct head at the front on a short neck
        rg("head", D("M96 196 C72 196 50 206 38 222 C50 234 72 240 96 238 C112 236 120 224 120 212 C120 202 112 196 96 196 Z")),
        // four sturdy legs
        rg("legBL", R(132,256,42,68,16)), rg("legBR", R(190,260,42,66,16)),
        rg("legFR", R(258,256,42,66,16)),
    ], [
        // row of back plates seated ON the arched spine (bases overlap the back outline)
        dc(D("M146 162 Q160 112 188 150 Z"), stroke: INK, sw: 5),
        dc(D("M190 144 Q206 92 232 136 Z"), stroke: INK, sw: 5),
        dc(D("M236 136 Q256 88 280 140 Z"), stroke: INK, sw: 5),
        dc(D("M284 148 Q300 102 320 162 Z"), stroke: INK, sw: 5),
        // friendly face on the head
        dc(C(76,214,7), fill: INK),
        dc(D("M58 228 Q72 236 86 228"), stroke: INK, sw: 4),
        dc(C(100,222,8), fill: "ff9bbf"),
    ]),
    page("egg", "dinos", "Dino Egg", 360, 420, [
        // bottom half of the egg: rounded base with a zigzag crack along its top edge
        rg("eggBottom", D("M62 230 C62 320 110 372 180 372 C250 372 298 320 298 230 L266 248 L232 224 L198 250 L162 222 L128 250 L94 224 Z")),
        // top shell cap: pointed dome with a matching zigzag along its bottom edge
        rg("eggTop", D("M62 230 L94 224 L128 250 L162 222 L198 250 L232 224 L266 248 L298 230 C298 142 250 70 180 70 C110 70 62 142 62 230 Z")),
        // little dino head peeking up through the crack
        rg("dino", D("M180 150 C152 150 132 172 132 200 C132 220 154 234 180 234 C206 234 228 220 228 200 C228 172 208 150 180 150 Z")),
    ], [
        // peeking dino face: two eyes, smile, blush
        dc(C(164,194,8), fill: INK), dc(C(196,194,8), fill: INK),
        dc(D("M166 214 Q180 224 194 214"), stroke: INK, sw: 4),
        dc(C(148,208,9), fill: "ff9bbf"), dc(C(212,208,9), fill: "ff9bbf"),
        // a couple of little spots on the lower shell
        dc(C(108,300,12), stroke: INK, sw: 4), dc(C(244,310,14), stroke: INK, sw: 4),
    ]),
    page("longneck", "dinos", "Long-neck", 410, 380, [
        // big rounded body sitting low — the largest mass of the dino (center ~210,250)
        rg("body", D("M110 250 C110 200 150 180 210 180 C270 180 310 200 310 250 C310 300 270 320 210 320 C150 320 110 300 110 250 Z")),
        // TALL near-vertical neck rising STRAIGHT UP from the front-top of the body to a
        // head near the top of the canvas; base flares into the body (originating well
        // inside it) so the outlines join cleanly as one silhouette, then tapers up.
        rg("neck", D("M150 232 C152 180 152 140 154 102 L192 102 C196 140 200 182 210 232 C194 242 166 242 150 232 Z")),
        // rounded head at the very top of the neck — a rounded oval (slightly taller than
        // wide), centered high, with a soft snout bump toward the left/front
        // (no beak, no point, no notch)
        rg("head", D("M172 40 C197 40 213 57 213 78 C213 100 195 112 172 112 C148 112 130 98 128 80 C126 64 148 40 172 40 Z")),
        // one tapering tail sweeping from the body rear (right) out and down — no fork
        rg("tail", D("M305 248 C340 250 372 262 398 286 C378 290 356 288 336 280 C322 274 310 264 302 252 C300 250 302 248 305 248 Z")),
        // four sturdy legs as short rounded pillars tucked under the belly
        rg("legFL", R(140,302,40,58,18)), rg("legFR", R(190,306,40,56,18)),
        rg("legBL", R(240,302,40,58,18)), rg("legBR", R(285,296,38,56,18)),
    ], [
        // friendly FACE on the head: two symmetric eyes + a small smile + blush
        dc(C(156,70,7), fill: INK), dc(C(184,70,7), fill: INK),
        dc(D("M156 88 Q170 98 184 88"), stroke: INK, sw: 5),
        dc(C(144,84,8), fill: "ff9bbf"), dc(C(196,84,8), fill: "ff9bbf"),
    ]),
]

let THEME_LIST: [(id: String, label: String, emoji: String)] = [
    ("all", "All", "⭐"), ("animals", "Animals", "🐱"), ("food", "Food", "🍦"),
    ("cars", "Cars", "🚗"), ("sea", "Sea", "🐟"), ("space", "Space", "🚀"), ("dinos", "Dinos", "🦖"),
]
