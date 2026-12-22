"""The owner's second picture "Swiss Alpine Map - Truck Simulator" (21 Dec 2026,
source_originals/alpine_map/mapa_alpino_v2.png, 1672 x 941 px): everything the builder reads from it
by hand, in original picture pixels. The roads are traced from junction to junction over the
picture's painted grey roads (the builder's path search keeps every stretch on them); the points
between two junctions only say which painted road to follow.

Tunnels: the picture paints six portals. Each tunnel here runs through its mountain to a portal on
the far side, where the road goes on (no tunnel ends inside a mountain)."""

SRC_NAME = "mapa_alpino_v2.png"

# ------------------------------------------------------------------ painted overlays
# title, the size caption, the north arrow, the legend, the scale bar
OVERLAYS = [(6, 6, 298, 70), (6, 72, 210, 122), (1610, 8, 1664, 98), (10, 728, 212, 926), (1300, 880, 1668, 932)]
CLOUDS = [(0, 168, 82, 250), (1418, 0, 1672, 72), (0, 0, 1672, 14)]
LABEL_BOXES = [(728, 132, 808, 162), (1218, 172, 1310, 202), (496, 266, 612, 296), (1080, 301, 1170, 332),
               (202, 568, 288, 600), (1285, 645, 1390, 677)]
# where the picture paints water (lakes, rivers, the dams' pools); blue elsewhere is haze or shade
# (the central river in boxes along its course: the grey-blue roofs of Matterfeld are not water)
WATER_ZONES = [(820, 160, 1330, 305), (95, 608, 565, 745), (930, 300, 1135, 400), (1275, 280, 1400, 470),
               (925, 515, 1070, 610), (1045, 565, 1165, 690), (1115, 635, 1215, 752), (1175, 700, 1270, 790),
               (1225, 760, 1370, 895), (1395, 495, 1625, 645)]
# the peaks (centre, radius along x, share of rock and snow 0..1)
PEAKS = [(470, 45, 60, 1.0), (715, 30, 95, 1.0), (820, 55, 50, 0.9), (1085, 35, 55, 0.8), (1295, 55, 60, 1.0),
         (1525, 115, 55, 0.8), (150, 285, 85, 1.0), (810, 365, 100, 1.0), (1080, 455, 90, 1.0), (935, 590, 95, 1.0),
         (525, 790, 95, 0.9), (800, 800, 80, 0.8), (1600, 515, 50, 0.6), (1640, 690, 45, 0.5), (300, 120, 40, 0.4)]

# ------------------------------------------------------------------ places and symbols
# (each town's centre on its main road: the town is built around it, reached by that road)
TOWNS = [
    ("bergtal", "Bergtal", (752, 182)), ("alpingen", "Alpingen", (1252, 234)),
    ("rothenbach", "Rothenbach", (575, 305)), ("edelbach", "Edelbach", (1083, 314)),
    ("seeberg", "Seeberg", (188, 594)), ("matterfeld", "Matterfeld", (1322, 680)),
]
FUEL = [(473, 124), (445, 247), (660, 302), (906, 147), (978, 285), (1355, 215), (1193, 350), (232, 431),
        (402, 599), (673, 714), (1082, 718), (1270, 508), (1388, 630), (1530, 684)]
# the two garage symbols side by side at Seeberg are one workshop
GARAGES = [("seeberg", (162, 643)), ("cz_centre", (563, 511)), ("edelbach", (1147, 355)), ("matterfeld", (1420, 686))]
CONSTRUCTION = [("cz_nw", (362, 198), 95), ("cz_centre", (512, 452), 100), ("cz_ne", (1540, 298), 70),
                ("cz_e", (1452, 392), 60), ("cz_south", (940, 752), 90), ("cz_se", (1490, 778), 95)]
# the dam under the arched bridge (Staumauer Mitte) and the big dam (Staumauer Ost): centre and wall
# length in METRES. The picture draws them 120 and 150 px wide, which at its 42 m a pixel would be
# straight walls of 5 and 6 km that the curving, climbing crest road leaves (it ran through the wall
# below its crest): like the towns, they are built at a real dam's size (Mauvoisin 520 m)
DAMS = [("Staumauer Mitte", (965, 512), 420.0), ("Staumauer Ost", (1445, 465), 520.0)]

# ------------------------------------------------------------------ road network
NODES = {
    # north-west: the quarry, the tunnel, Rothenbach
    "PNW": (244, 184), "NWJ": (253, 198), "NWF": (468, 137), "JN1": (523, 107), "PN1": (628, 73),
    "RWJ": (404, 314), "RWH": (405, 356), "ROTH": (575, 300), "ROTW": (484, 280), "CZNWJ": (404, 134), "CZNW": (378, 182),
    # west: the far side of the west tunnel, the western highway, Seeberg
    "PW": (108, 386), "WTJ": (178, 464), "WF": (258, 438), "SEEW": (101, 590), "SEEB": (186, 598),
    "SLE": (546, 692), "CZCJ": (468, 514), "CZC": (508, 466),
    # centre: the interchange, the south village, the arched bridge
    "IC": (706, 598), "SV": (648, 694), "SVE": (706, 726), "CZSJ": (878, 784), "CZS": (915, 764),
    "BRW": (897, 509), "BRE": (1030, 508),
    # Bergtal, the lake, the north road and its tunnels
    "BERG": (752, 180), "REJ": (705, 298), "BRJ": (714, 272), "BNE": (862, 164), "NJ": (962, 66), "PN1E": (850, 44),
    "PN2": (1007, 76), "ZT": (1243, 67),
    # Edelbach, Alpingen, the north-east
    "ED": (1083, 312), "EDS": (1129, 372), "EDE": (1168, 374), "AEJ": (1397, 305), "ALP": (1252, 234), "ALPE": (1398, 252),
    "NEQJ": (1391, 205), "PNE": (1322, 118), "CZNE": (1531, 289), "CZEJ": (1447, 338), "CZE": (1451, 383),
    # east: the dam road, the east loop and its tunnel, Matterfeld, the canyon
    "JDE": (1236, 457), "DAMJE": (1534, 462), "PE": (1612, 592), "PE2": (1651, 533),
    "MATT": (1322, 676), "MATTW": (1252, 679), "MATTE": (1412, 672), "CZSEJ": (1498, 662), "CZSE": (1498, 765),
    "MATTS": (1334, 768), "CANW": (1243, 776),
}

# (id, name, category, nodes and via points)
ROADS = [
    # highways
    ("A1", "A1", "highway", ["WF", (300, 405), (350, 380), "RWH", (450, 351), (520, 350), (580, 345), (630, 330), "REJ",
                             (760, 293), (850, 293), (920, 296), (990, 310), (1040, 340), "EDS", (1190, 430), "JDE",
                             (1270, 505), (1300, 560), (1322, 615), "MATT"]),
    ("A2", "A2", "highway", ["SEEW", (140, 590), "SEEB", (300, 601), (402, 606), (500, 602), (600, 603), "IC"]),
    ("A3", "A3", "highway", ["WF", (300, 470), (400, 500), "CZCJ", (520, 525), (600, 535), (660, 560), "IC"]),
    ("A4", "A4", "highway", ["IC", (760, 632), (820, 655), (900, 680), (1000, 690), (1100, 692), (1200, 682), "MATTW", (1275, 678), (1300, 677), "MATT"]),
    ("A5", "A5", "highway", ["MATT", "MATTE", "CZSEJ", (1540, 645), (1585, 625), "PE", "PE2", (1632, 505), (1592, 480), "DAMJE"]),
    ("A6", "A6", "highway", ["DAMJE", (1552, 428), (1548, 395), (1530, 366), (1500, 349), "CZEJ", "AEJ"]),
    ("A7", "A7", "highway", ["AEJ", (1402, 280), "ALPE", (1393, 228), "NEQJ", (1376, 180), (1350, 152), "PNE", "ZT"]),
    ("A8", "A8", "highway", ["WF", (225, 452), "WTJ", (150, 482), (112, 505), (85, 532), (72, 565), "SEEW", (84, 650),
                             (92, 700), (112, 716), (160, 728), (250, 739), (320, 728), (380, 716), (450, 706), (510, 694), "SLE"]),
    # main roads
    ("M1", "", "main", ["ZT", (1225, 68), (1200, 76), (1185, 88), (1160, 100), (1100, 105), (1040, 95), "PN2", "NJ",
                        (940, 56), (900, 50), "PN1E", "PN1", (600, 82), (560, 93), "JN1"]),
    ("M2", "", "main", ["NJ", (972, 90), (968, 115), (945, 140), (905, 157), "BNE"]),
    ("M3", "", "main", ["JN1", (580, 118), (640, 140), (690, 160), "BERG"]),
    ("M4", "", "main", ["BERG", (800, 168), "BNE", (950, 180), (1050, 197), (1150, 224), "ALP", (1330, 240), "ALPE"]),
    ("M5", "", "main", ["BERG", (795, 190), (830, 205), (880, 232), (950, 258), (1000, 278), "ED", (1150, 302),
                        (1250, 306), (1320, 312), "AEJ"]),
    ("M6", "", "main", ["BERG", (735, 215), (735, 245), "BRJ", "REJ"]),
    ("M7", "", "main", ["NWF", (510, 152), (545, 178), (565, 212), (558, 240), (530, 258), "ROTW", (440, 298), "RWJ"]),
    ("M8", "", "main", ["NWJ", "PNW", "PW", (130, 405), (155, 428), "WTJ"]),
    ("M9", "", "main", ["IC", (760, 568), (820, 556), "BRW", "BRE", (1042, 514), (1052, 535), (1065, 578), (1110, 602), (1160, 625),
                        (1210, 650), "MATTW"]),
    ("M10", "", "main", ["JDE", (1300, 458), (1380, 462), (1460, 462), "DAMJE"]),
    ("M11", "", "main", ["EDS", "EDE", (1210, 364), (1260, 338), (1320, 322), "AEJ"]),
    ("M12", "", "main", ["MATT", (1328, 705), (1334, 740), "MATTS", "CANW"]),
    # secondary roads
    ("S1", "", "secondary", ["NWJ", (300, 153), (380, 136), "CZNWJ", (430, 132), "NWF"]),
    ("S2", "", "secondary", ["NWJ", (238, 218), (247, 247), (275, 266), (320, 283), (370, 299), "RWJ"]),
    ("S3", "", "secondary", ["NWF", "JN1"]),
    ("S4", "", "secondary", ["RWJ", (402, 335), "RWH"]),
    ("S5", "", "secondary", ["BRJ", (680, 284), (640, 290), "ROTH", (530, 292), "ROTW"]),
    ("S6", "", "secondary", ["WTJ", (190, 500), (182, 540), "SEEB"]),
    ("S7", "", "secondary", ["SEEW", (115, 640), (140, 667), (190, 660), (260, 650), (330, 640), (410, 620), (460, 628),
                             (510, 645), (532, 656), (545, 672), "SLE"]),
    ("S8", "", "secondary", ["SLE", (566, 697), (590, 699), "SV", (680, 712), "SVE"]),
    ("S9", "", "secondary", ["SV", (665, 660), (685, 630), "IC"]),
    ("S10", "", "secondary", ["SVE", (760, 742), (820, 765), "CZSJ", (950, 795), (1010, 792), (1080, 768), (1150, 770),
                              (1205, 778), "CANW"]),
    ("S11", "", "secondary", ["ED", (1112, 345), (1140, 362), "EDE"]),
    ("S12", "", "secondary", ["CANW", (1242, 805), (1255, 840), (1285, 866), (1330, 868), (1360, 845), (1362, 805), "MATTS"]),
    # rural ways into the quarries (earth transport)
    ("D1", "", "dirt", ["CZNWJ", (395, 160), "CZNW"]),
    ("D2", "", "dirt", ["CZCJ", (472, 497), (490, 482), "CZC"]),
    ("D3", "", "dirt", ["NEQJ", (1440, 205), (1500, 215), (1540, 233), (1525, 255), (1515, 270), "CZNE"]),
    ("D4", "", "dirt", ["CZEJ", "CZE"]),
    ("D5", "", "dirt", ["CZSJ", "CZS"]),
    ("D6", "", "dirt", ["CZSEJ", (1538, 692), (1558, 708), (1545, 728), (1515, 745), "CZSE"]),
]

# tunnels: road, name, the two portals; the road runs straight between them, under the mountain
TUNNELS = [
    ("M8", "Westtunnel", (244, 184), (108, 386)),
    ("M1", "Bergtunnel", (850, 44), (628, 73)),
    ("M1", "Nordtunnel", (966, 67), (1007, 76)),
    ("A7", "Osttunnel", (1322, 118), (1243, 67)),
    ("A5", "Kurventunnel", (1612, 592), (1651, 533)),
]

LABELS = [("Bergsee", "lake", (1060, 220)), ("Seeberger See", "lake", (330, 690)), ("Canyonsee", "lake", (1295, 820)),
          ("Staumauer Mitte", "dam", (965, 512)), ("Staumauer Ost", "dam", (1445, 465)),
          ("A1", "road", (520, 350)), ("A2", "road", (500, 602)), ("A3", "road", (400, 500)), ("A4", "road", (1000, 690)),
          ("A5", "road", (1540, 645)), ("A6", "road", (1548, 395)), ("A7", "road", (1376, 180)), ("A8", "road", (85, 532))]
