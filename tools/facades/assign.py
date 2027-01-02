"""Gives every building its outside tiles: model -> material -> [tile of the walls, tile of the tops].

    uv run --no-project --with numpy python tools/facades/assign.py [more checkouts]

Run it again whenever building models change. The colour of a material, its place on the house and
the quarter decide (`STYLES`); `FIXED` holds what a rule cannot know, such as real landmarks.
Models of further checkouts (branches with newer houses) are added to the table.
"""

import colorsys
import json
import re
import struct
import sys
import zlib
from pathlib import Path

import numpy as np

OUT = Path("assets/textures/facades/tiles.json")
# The version of a shop house without a shop looks the same above the ground floor.
HOME = "_wohnen"
# Doors, shutters and carpets: painted wood and cloth, no wall.
PLAIN = {"vx_46605e", "vx_6a5040", "vx_9c7650", "vx_522636", "vx_5a2a3a", "vx_52341f", "vx_5a3a24"}
SKIP = ("_innen", "_moebel", "_fern", "_mitte", "_schnee")
TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

# Colour class -> tiles to choose from (one per house). "steep" and "flat" are the roofs.
TOWN = {
    "red": ["ziegel", "klinker", "ziegel_alt"],
    "rose": ["putz_glatt", "rauputz"],
    "ochre": ["rauputz", "putz_glatt"],
    "sand": ["rauputz", "putz_glatt"],
    "grey": ["sandsteinquader", "tuffstein"],
    "teal": ["holzverschalung", "rauputz"],
    "light": ["putz_glatt"],
    "vivid": ["putz_glatt"],
    "dark": ["natursteinsockel"],
    "steep": ["dachpfannen", "biberschwanz", "schiefer"],
    "flat": ["bitumen", "kies"],
    "terrace": ["gehwegplatten"],
}
TOWER = TOWN | {
    "red": ["klinker", "ziegel"],
    "rose": ["betonplatten"],
    "ochre": ["betonplatten", "sandsteinquader"],
    "sand": ["betonplatten", "sandsteinquader"],
    "grey": ["sichtbeton", "betonplatten"],
    "teal": ["metallpaneel", "betonplatten"],
    "pale": ["sandsteinquader", "betonplatten"],
    "dark": ["granitsockel"],
    "steep": ["stehfalz"],
}
PUBLIC = TOWN | {
    "red": ["klinker", "ziegel"],
    "ochre": ["sandsteinquader", "rauputz"],
    "sand": ["sandsteinquader", "rauputz"],
    "teal": ["rauputz"],
    "dark": ["granitsockel"],
}
WORKS = TOWN | {
    "red": ["ziegel_alt", "klinker"],
    "ochre": ["trapezblech"],
    "sand": ["trapezblech"],
    "grey": ["trapezblech", "sichtbeton"],
    "teal": ["trapezblech"],
    "steel": ["metallpaneel"],
    "dark": ["sichtbeton"],
    "steep": ["trapezblech"],
}
OLD = TOWN | {
    "red": ["ziegel_alt"],
    "rose": ["putz_alt"],
    "ochre": ["putz_alt"],
    "sand": ["putz_alt"],
    "teal": ["holzverschalung", "putz_alt"],
    "steep": ["biberschwanz"],
}
SLUM = OLD | {
    "light": ["putz_alt"],
    "vivid": ["wellblech_rost"],
    "grey": ["wellblech_rost"],
    "dark": ["wellblech_rost"],
    "steep": ["wellblech_rost"],
    "flat": ["wellblech_rost"],
}
VILLA = TOWN | {"grey": ["bruchstein"], "dark": ["natursteinsockel"], "steep": ["schiefer"]}
CHURCH = TOWN | {"grey": ["tuffstein"], "dark": ["tuffstein"], "steep": ["schiefer"]}
MONUMENT = PUBLIC | {
    "ochre": ["putz_glatt"],
    "sand": ["putz_glatt"],
    "grey": ["sandsteinquader"],
    "steep": ["schiefer"],
}
STYLES = {
    "aemter": PUBLIC, "altstadt": TOWN, "arbeit": TOWN, "bahnhofsviertel": TOWN,
    "bonn_kirchen": CHURCH, "bonn_kleinbau": TOWN, "bonn_villen": VILLA,
    "bonn_wahrzeichen": MONUMENT, "bonn_wahrzeichen2": MONUMENT, "bonn_wahrzeichen_p2": MONUMENT,
    "broadway": TOWER, "campus": PUBLIC, "chinatown": TOWN, "fahrzeughandel": TOWN,
    "freizeit": TOWN, "haeuser": TOWN, "hafen": WORKS, "hinterhoefe": OLD, "hochhaeuser": TOWER,
    "industrie": WORKS, "justiz": PUBLIC, "koeln_kirchen": CHURCH, "koeln_wahrzeichen": MONUMENT,
    "koreatown": TOWN, "kraftwerk": WORKS, "ruine": WORKS, "kulturmeile": PUBLIC, "laeden": TOWN, "little_italy": OLD,
    "nachtleben": TOWN, "oeffentlich": PUBLIC, "slums": SLUM, "stadtbauten": PUBLIC,
    "unterwelt": OLD, "vergnuegen": TOWN, "villen": VILLA, "wahrzeichen": MONUMENT,
    "weltwahrzeichen": MONUMENT, "werkviertel": WORKS, "wolkenkratzer": TOWER,
}  # fmt: skip
# Parts of these folders that are no buildings.
NO_HOUSE = re.compile(
    r"arbeit/(rack|wind)|bahnhofsviertel/taxistand|chinatown/paifang"
    r"|hafen/(container|hafenkran|schmuggel|kai|harbor_(mod|ferry))|industrie/(container|portalkran|rohr|ladekai)"
    r"|justiz/gefaengnis_hof|koeln_wahrzeichen/(rheinseilbahn|seilbahn_(kabine|pylon)|.*bruecke)"
    r"|little_italy/lichter|slums/(marktstand|garkueche)|broadway/(werbetafel|insel_spitze)"
    r"|werkviertel/umspannwerk|wahrzeichen/(bahnsteige|broadway_bruecke)"
)
BRICK, ASHLAR, TUFF = "ziegel", "sandsteinquader", "tuffstein"
RUBBLE, PANEL, PLASTER = "bruchstein", "metallpaneel", "putz_glatt"
# Walls modelled stone by stone, joints included: all of it gets one tile (`one_masonry`).
MASONRY = {
    "bonn_wahrzeichen/godesburg", "bonn_wahrzeichen/godesburg_bergfried",
    "bonn_wahrzeichen_p2/alter_zoll", "bonn_wahrzeichen_p2/sterntor",
    "koeln_wahrzeichen/eigelsteintorburg", "koeln_wahrzeichen/hahnentorburg",
}  # fmt: skip
STONE = (ASHLAR, TUFF, RUBBLE, "basalt", "natursteinsockel", "granitsockel")
# Model (or folder/) -> {material: tile | [walls, tops] | ""}; "class:" picks for a whole class.
FIXED = {
    # Stalls and lanterns: boards that take the light of the street like the houses around them.
    "chinatown/marktzeile": {
        "vx_6a1a1e": ["holzverschalung", "holzschindeln"],
        "vx_8a1a1e": ["holzverschalung", "holzschindeln"],
        "vx_5a3a24": ["holzverschalung", "holzverschalung"],
        "vx_16131d": "metallpaneel",
    },
    "chinatown/laternenkette": {"vx_2a2836": "metallpaneel", "vx_3a2a10": ["holzverschalung", "holzverschalung"]},
    "altstadt/haus_baecker": {"class:red": BRICK, "class:steep": "dachpfannen"},
    "altstadt/haus_buch": {"class:grey": ASHLAR, "vx_8c837a": ["schiefer", "schiefer"]},
    "altstadt/haus_schmal": {"class:ochre": PLASTER, "class:steep": "dachpfannen", "vx_e0ac68": "holzverschalung"},
    "altstadt/haus_fachwerk": {"vx_6e5a44": ["holzverschalung", "dachpfannen"]},
    "haeuser/flachbau_holz": {"class:ochre": "holzverschalung"},
    "haeuser/holzhaus_klein": {"class:light": "holzverschalung", "class:steep": "holzschindeln"},
    "haeuser/veranda_holz": {"class:grey": "holzverschalung", "class:steep": "holzschindeln"},
    "haeuser/landhaus_holz": {"class:red": "holzverschalung", "class:steep": "holzschindeln"},
    "haeuser/landhaus_stein": {"class:red": BRICK},
    "villen/bootshaus": {
        "vx_2a3a4a": ["stehfalz", "stehfalz"],
        "vx_6a4a2a": "holzverschalung",
        "vx_5a3a22": "holzverschalung",
        "vx_3a2a1a": "holzverschalung",
    },
    "villen/villa_lodge": {"class:grey": RUBBLE, "class:steep": "holzschindeln"},
    "bonn_villen/villa_ocker": {
        "vx_9e94a4": [PLASTER, ""], "vx_343040": ["schiefer"] * 2, "vx_2c2836": ["schiefer"] * 2,
        "vx_6e5e48": "rauputz", "vx_2a4a2a": "",
    },
    "bonn_villen/villa_putz": {
        "vx_9a94b0": [PLASTER, ""], "vx_34324a": ["schiefer"] * 2, "vx_2c2a3e": ["schiefer"] * 2,
        "vx_6c6882": PLASTER, "vx_2a4a2a": "",
    },
    "bonn_kirchen/": {
        "vx_544c5e": TUFF, "vx_5c5466": TUFF, "vx_6e6a80": TUFF, "vx_666278": TUFF,
        "vx_7a7288": ASHLAR, "vx_2e2c3e": ["schiefer"] * 2, "vx_282636": ["schiefer"] * 2,
        "vx_3e3846": "",
    },
    "bonn_kleinbau/": {
        "vx_525060": "rauputz", "vx_5a5866": "trapezblech", "vx_666276": "klinker",
        "vx_4a3828": "holzverschalung", "vx_40301f": "holzverschalung",
        "vx_2e2c3a": ["", "bitumen"],
    },
    "bonn_wahrzeichen/": {"vx_4a3436": ["dachpfannen"] * 2},
    "bonn_wahrzeichen/altes_rathaus": {
        "vx_605e65": PLASTER, "vx_69686c": PLASTER, "vx_58575f": PLASTER, "vx_59444d": PLASTER,
        "vx_262432": ["schiefer"] * 2,
    },
    "bonn_wahrzeichen/godesburg": {"class:grey": RUBBLE, "class:sand": RUBBLE, "class:light": RUBBLE,
        "class:ochre": RUBBLE, "class:dark": RUBBLE},
    "bonn_wahrzeichen/godesburg_bergfried": {"class:grey": RUBBLE, "class:sand": RUBBLE,
        "class:light": RUBBLE, "class:ochre": RUBBLE, "class:dark": RUBBLE},
    "bonn_wahrzeichen/hauptbahnhof": {
        "vx_594a2c": BRICK, "vx_5a352f": BRICK, "vx_262432": ["schiefer"] * 2, "vx_2a2536": ["", "schiefer"],
    },
    "bonn_wahrzeichen/kurfuerstliches_schloss": {
        "vx_5d4d35": PLASTER, "vx_666360": ASHLAR, "vx_262432": ["schiefer"] * 2, "vx_403d4a": "",
    },
    "bonn_wahrzeichen/langer_eugen": {
        "vx_616164": PANEL, "vx_3a3a44": PANEL, "vx_393c45": ["", "gehwegplatten"],
    },
    "bonn_wahrzeichen/muenster": {"vx_46414b": TUFF, "vx_262432": ["schiefer"] * 2, "vx_2a1a24": ""},
    "bonn_wahrzeichen/post_tower": {"vx_22304a": "", "vx_2a3040": "", "vx_24324a": "",
        "vx_141a26": "", "vx_2a2836": ["", "kies"]},
    "bonn_wahrzeichen/stadthaus": {"vx_5a5a5e": PANEL, "vx_5f5f63": PANEL, "vx_646467": PANEL,
        "vx_3d424a": ""},
    "bonn_wahrzeichen/stadthalle_godesberg": {"vx_6e6e6c": "betonplatten"},
    "bonn_wahrzeichen/bundeskunsthalle": {"vx_535358": ASHLAR, "vx_3a3a42": ["", "kies"]},
    "bonn_wahrzeichen2/": {"vx_4a4a56": ASHLAR, "vx_4a4452": PLASTER, "vx_5a5a66": PLASTER,
        "vx_5a4a52": PLASTER, "vx_5a5a5e": RUBBLE, "vx_5a5248": RUBBLE, "vx_6a5a5a": TUFF,
        "vx_5a5466": "sichtbeton", "vx_4a4a50": "sichtbeton", "vx_3a3a40": "sichtbeton"},
    "bonn_wahrzeichen_p2/kreuzkirche": {"vx_6f4734": BRICK},
    "bonn_wahrzeichen_p2/alter_zoll": {"class:grey": RUBBLE, "class:sand": RUBBLE,
        "class:ochre": RUBBLE, "class:dark": RUBBLE},
    "bonn_wahrzeichen_p2/sterntor": {"class:grey": RUBBLE, "class:sand": RUBBLE,
        "class:ochre": RUBBLE, "class:dark": RUBBLE},
    "bonn_wahrzeichen_p2/kunstmuseum": {"vx_626064": "sichtbeton"},
    "bonn_wahrzeichen_p2/beethovenhalle": {"class:steep": "kupfer", "class:flat": "kupfer"},
    "bonn_wahrzeichen_p2/telekom_zentrale": {"vx_d2d2da": PANEL, "vx_c4c4ce": PANEL,
        "vx_868a96": [PANEL, "kies"], "vx_3e4c5e": ""},
    "koeln_kirchen/": {"vx_6a665e": TUFF, "vx_7a7266": TUFF, "vx_6e685c": TUFF, "vx_6c675e": TUFF,
        "vx_7c7468": TUFF, "vx_6c665c": TUFF, "vx_948a7a": ASHLAR, "vx_9a9282": ASHLAR,
        "vx_8e8678": ASHLAR, "vx_5c564e": "basalt", "vx_2c3036": ["schiefer"] * 2},
    "koeln_kirchen/koelner_dom": {"vx_4a4540": ASHLAR, "vx_5e5850": ASHLAR, "vx_9c907e": ASHLAR,
        "vx_ddd3be": [ASHLAR, "gehwegplatten"], "vx_cdc2ac": ASHLAR, "vx_8e949c": ["stehfalz"] * 2},
    "koeln_kirchen/kolumba": {"vx_989286": "klinker", "vx_a49e92": "klinker",
        "vx_a8a49c": ["klinker", "kies"], "vx_5a5448": ["", "kies"], "vx_6e6a62": ["", "gehwegplatten"]},
    "koeln_wahrzeichen/colonius": {"vx_bab09c": "sichtbeton", "vx_c2b8a4": "sichtbeton"},
    "koeln_wahrzeichen/deutzer_hafen_muehlen": {"vx_e4e2da": "sichtbeton", "vx_98948c": "sichtbeton",
        "vx_a8a49c": "sichtbeton", "vx_7a4232": "klinker", "vx_2a3038": ""},
    "koeln_wahrzeichen/eigelsteintorburg": {"vx_cdbd9c": TUFF, "vx_c1b090": TUFF, "vx_4e4a46": "basalt"},
    "koeln_wahrzeichen/hahnentorburg": {"vx_cfc2a4": TUFF, "vx_c2b494": TUFF, "vx_46423e": "basalt"},
    "koeln_wahrzeichen/malakoffturm": {"vx_7a3e2c": BRICK, "vx_6a3424": BRICK, "vx_c0a07a": ASHLAR},
    "koeln_wahrzeichen/koelntriangle": {"vx_dcd0bc": PANEL, "vx_d2c4ae": PANEL, "vx_2c3640": "",
        "vx_86a4b6": ""},
    "koeln_wahrzeichen/koelnturm": {"vx_6a727a": PANEL, "vx_2e3e5a": "", "vx_3e5070": ""},
    "koeln_wahrzeichen/kranhaus_nord": {"vx_d4d8dc": PANEL, "vx_c2c6ca": PANEL, "vx_3a5068": "",
        "vx_4a6280": "", "vx_2c3238": ""},
    "koeln_wahrzeichen/kranhaus_sued": {"vx_d4d8dc": PANEL, "vx_c2c6ca": PANEL, "vx_3a5068": "",
        "vx_4a6280": "", "vx_2c3238": ""},
    "koeln_wahrzeichen/schokoladenmuseum": {"vx_d2d0ca": PANEL, "vx_cdbb98": ASHLAR, "vx_6a8aa0": "",
        "vx_4e545c": PANEL, "vx_2a3440": ""},
    "koeln_wahrzeichen/unicenter": {"vx_86543f": "betonplatten", "vx_94604a": "betonplatten",
        "vx_e2ddd2": "sichtbeton", "vx_b8b0a2": ["sichtbeton", "gehwegplatten"], "vx_2c3036": ""},
    # Its walls carry finished surfaces of their own.
    "wahrzeichen/sternwarte": {"class:" + c: "" for c in ("red", "rose", "ochre", "sand", "grey", "teal", "light",
        "pale", "vivid", "dark", "steel", "night", "steep", "flat", "terrace")},
    "wahrzeichen/": {"vx_4a4452": ASHLAR, "vx_5a5462": ASHLAR, "vx_3a3442": ["granitsockel", "bitumen"],
        "vx_2e5a52": ["kupfer"] * 2, "vx_3a4a5a": [PANEL, "stehfalz"], "vx_262230": ["", "bitumen"]},
    "weltwahrzeichen/": {"vx_3e3a4a": [PANEL, "gehwegplatten"], "vx_26242e": PANEL, "vx_2c2836": PANEL,
        "vx_3e3a48": ["granitsockel", "gehwegplatten"], "vx_565062": ["granitsockel", "gehwegplatten"],
        "vx_553366": PANEL, "vx_8a3f78": PANEL, "vx_2e5a52": "kupfer", "vx_244a44": "kupfer"},
    "werkviertel/gasometer": {"vx_2e3440": [PANEL, "stehfalz"], "vx_3a3846": PANEL},
    "werkviertel/schornstein": {"vx_4a2a24": BRICK, "vx_3a201c": BRICK},
    "werkviertel/silos": {"vx_4a4652": "sichtbeton", "vx_2a2834": ["sichtbeton", "kies"]},
    "hafen/harbor_cruise_pier": {
        "vx_85837d": ["sichtbeton", ""], "vx_807e79": ["sichtbeton", ""], "vx_a19f98": ["sichtbeton", ""],
        "vx_afada6": ["sichtbeton", ""], "vx_a8a69f": ["sichtbeton", ""], "vx_aeaca5": ["sichtbeton", ""],
        "vx_b5b3ac": ["sichtbeton", ""], "vx_a9a7a0": ["sichtbeton", ""], "vx_a2a099": ["sichtbeton", ""],
        "vx_c6cacc": "", "vx_cdd1d3": "", "vx_bfc3c5": "", "vx_8e959b": "",
    },
    "hafen/harbor_lighthouse": {
        "vx_5f6b62": "", "vx_64686c": "", "vx_6e7276": "", "vx_787c80": "", "vx_828689": "", "vx_8b8f92": "",
        "vx_7c8550": "", "vx_727c49": "", "vx_3b4046": "", "vx_4b4f54": "", "vx_5a5f64": "", "vx_6e4a30": "",
        "vx_a92f27": [PLASTER, ""], "vx_e6e4dd": [PLASTER, ""], "vx_a32e26": ["dachpfannen"] * 2,
    },
    "hafen/harbor_marina": {
        "vx_966741": ["holzverschalung", ""], "vx_b38256": ["holzverschalung", ""],
        "vx_a9774d": ["holzverschalung", ""], "vx_9f6f47": ["holzverschalung", ""],
        "vx_7a5f4a": ["holzverschalung", ""], "vx_64503f": ["holzverschalung", ""],
        "vx_6e4a30": ["holzverschalung", ""], "vx_b58457": ["holzverschalung", ""],
        "vx_7a5135": ["holzverschalung", ""], "vx_a19f98": ["sichtbeton", ""], "vx_a8a69f": ["sichtbeton", ""],
        "vx_afada6": ["sichtbeton", ""], "vx_b5b3ac": ["sichtbeton", ""], "vx_845c3c": ["holzschindeln"] * 2,
        "vx_7a5436": ["holzschindeln"] * 2, "vx_765134": ["holzschindeln"] * 2,
        "vx_744f32": ["holzschindeln"] * 2, "vx_8e959b": "",
    },
    "industrie/kuehlturm": {"vx_b8b4ac": "sichtbeton", "vx_a8a49c": "sichtbeton", "vx_5389a5": ""},
    "industrie/giesserei": {"vx_896e64": "ziegel_alt", "vx_75615a": "ziegel_alt"},
    "industrie/walzwerk": {"vx_896e64": "trapezblech", "vx_7c645a": "trapezblech"},
    "industrie/lkw_umschlag": {"vx_b8b8c0": "trapezblech", "vx_c8c8cc": "trapezblech"},
    "justiz/gefaengnis_mauer": {"vx_4a4854": "sichtbeton", "vx_5a5864": "sichtbeton"},
    "justiz/gefaengnis_mauer_turm": {"vx_4a4854": "sichtbeton", "vx_5a5864": "sichtbeton"},
    "justiz/gefaengnis_tor": {"vx_4a4854": "sichtbeton", "vx_5a5864": "sichtbeton"},
    "kraftwerk/": {
        "vx_e2d3b5": "betonplatten", "vx_e9d9ba": "betonplatten", "vx_e3d6bc": PLASTER, "vx_efe6d6": PLASTER,
        "vx_f2eee5": PLASTER, "vx_f1eee7": PLASTER, "vx_dcccac": "sichtbeton", "vx_dbcdb0": "sichtbeton",
        "vx_b9ae99": "sichtbeton", "vx_afa48f": "sichtbeton", "vx_8f8573": "sichtbeton", "vx_b4a993": "sichtbeton",
        "vx_bfb39e": "sichtbeton", "vx_b3a994": "sichtbeton", "vx_aa9f8b": "sichtbeton",
        "vx_6e665a": ["sichtbeton", "bitumen"],
        **{"class:" + c: "" for c in ("red", "rose", "ochre", "sand", "grey", "teal", "light", "pale", "vivid",
                                      "dark", "steel", "night", "steep", "flat", "terrace")},
    },
    "ruine/": {"class:" + c: "" for c in ("red", "rose", "ochre", "sand", "grey", "teal", "light", "pale", "vivid",
                                          "dark", "steel", "night", "steep", "flat", "terrace")},
    "nachtleben/grossraumdisco": {"vx_474e64": "trapezblech", "vx_3b4153": ["trapezblech", "bitumen"]},
    "nachtleben/strandbar": {"class:ochre": "holzverschalung", "class:steep": "holzschindeln",
        "vx_7a5636": ["holzverschalung", "holzschindeln"], "vx_9c7850": "holzverschalung"},
    "nachtleben/livemusik": {"vx_7a573c": "holzverschalung", "vx_694b34": ["holzverschalung", "bitumen"]},
    "freizeit/bowlingcenter": {"vx_1c1826": PANEL, "vx_1a1626": PANEL, "vx_24202e": ["", "bitumen"]},
    "laeden/moebelhaus": {"vx_2f5da8": "trapezblech"},
    "laeden/": {"vx_2a2e36": PANEL, "vx_c3b9a7": "natursteinsockel"},
    "laeden/schuhladen": {"vx_dcbfa7": PLASTER},
    "laeden/baumarkt": {"vx_d9681e": "trapezblech", "vx_c35e1b": "trapezblech",
        "vx_24406e": "trapezblech", "vx_2e4e82": "trapezblech"},
    "laeden/drogerie": {"vx_f0eaf2": PLASTER},
    "laeden/optiker": {"vx_a9c2d4": PLASTER},
    "laeden/tierbedarf": {"vx_bfa6dc": PLASTER},
    "slums/container_2": {"class:vivid": "trapezblech", "class:grey": "trapezblech"},
    "slums/container_3": {"class:vivid": "trapezblech", "class:grey": "trapezblech"},
    "slums/container_4": {"class:vivid": "trapezblech", "class:grey": "trapezblech"},
    "koreatown/hanok_tor": {"vx_2a2e36": ["biberschwanz"] * 2, "vx_5a5660": ["natursteinsockel", ""],
        "vx_6a3a22": "holzverschalung"},
    "campus/campus_tor": {"vx_6a3a2e": BRICK},
    "broadway/": {"vx_141018": "", "vx_181c28": PANEL, "vx_1e1826": PANEL, "vx_241a1a": "klinker"},
    "wahrzeichen/rathaus": {
        "vx_6c9a8c": ["kupfer"] * 2, "vx_9a9086": ASHLAR, "vx_aea398": ASHLAR, "vx_847b73": ASHLAR,
        "vx_5e5650": ["granitsockel", "bitumen"], "vx_dccbaa": PLASTER, "vx_ede3d0": PLASTER,
    },
    "wahrzeichen/oper": {
        "vx_6c9a8c": ["kupfer"] * 2, "vx_7a6e62": [ASHLAR, "bitumen"], "vx_ac9b80": [ASHLAR, "bitumen"],
        "vx_c9b596": [ASHLAR, "gehwegplatten"], "vx_e3cdaa": [PLASTER, "gehwegplatten"], "vx_f0e6d2": PLASTER,
        "vx_e6d8bc": PLASTER, "vx_ede3d0": PLASTER, "vx_5a4e48": PLASTER,
    },
    "bonn_villen/villa_backstein": {
        **{"vx_" + c: ["schiefer"] * 2 for c in ("736b68", "69615e", "6e6663", "6c6461", "625a57", "79716d")},
        **{"vx_" + c: BRICK for c in ("b35a45", "be6650", "a7503c", "aa5642")},
        **{"vx_" + c: PLASTER for c in ("f0e2c4", "efe7da", "f8f4ea", "e4d7ba", "fcedce", "f6f0e2", "dcc79e")},
        "vx_ead8b4": ASHLAR,
        **{"vx_" + c: ["rauputz"] * 2 for c in ("84ac62", "8db56a", "5f8f4c", "6b9a56", "568546", "4e6355")},
    },
    "weltwahrzeichen/lumenbluete": {
        **{"vx_" + c: ["rauputz"] * 2 for c in ("7fae6e", "6c9c60", "93be7c", "79a568", "85b774", "71a465", "67945b", "8cb476", "9ac882")},
        **{"vx_" + c: [PLASTER] * 2 for c in ("f2b76c", "eaaa5e", "f2bf80", "f0b878", "f3e3b8", "e6a766", "f6cf9c", "d9a441")}},
}  # fmt: skip


def read(path: Path):
    b = path.read_bytes()
    if b[:4] != b"glTF":
        return None
    n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20 : 20 + n]), b[28 + n :]


def column(j, blob, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    t, c = np.dtype(TYPES[a["componentType"]]), SIZES[a["type"]]
    start, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0)
    wide = t.itemsize * c
    if step and step != wide:
        raw = np.frombuffer(blob, "u1", step * (a["count"] - 1) + wide, start)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], wide), (step, 1))
        x = np.frombuffer(rows.tobytes(), t).reshape(-1, c)
    else:
        x = np.frombuffer(blob, t, a["count"] * c, start).reshape(-1, c)
    return x.astype("f4") / np.iinfo(t).max if a.get("normalized") else x


def local(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    m = np.eye(4)
    m[:3, :3] = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    m[:3, :3] *= np.array(n.get("scale", [1, 1, 1]))
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def measure(path: Path):
    """Material -> [walls, slopes, tops (m²), lowest, highest point, areas of its wall triangles];
    None without the model."""
    got = read(path)
    if got is None:
        return None
    j, blob = got
    out = {}

    def walk(i, above):
        n = j["nodes"][i]
        if n.get("name", "").endswith(SKIP):
            return
        m = above @ local(n)
        for q in j["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            mat = j["materials"][q["material"]] if "material" in q else {}
            pbr = mat.get("pbrMetallicRoughness", {})
            clear = pbr.get("baseColorFactor", [1, 1, 1, 1])[3] < 1
            if max(mat.get("emissiveFactor", [0])) > 0 or "baseColorTexture" in pbr or clear:
                continue
            p = column(j, blob, q["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
            t = p[column(j, blob, q["indices"]).ravel().reshape(-1, 3)] if "indices" in q else None
            t = p.reshape(-1, 3, 3) if t is None else t
            c = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            a = np.linalg.norm(c, axis=1) / 2
            up = c[:, 1] / np.maximum(2 * a, 1e-12)
            e = out.setdefault(mat.get("name", ""), [0.0, 0.0, 0.0, 1e9, -1e9, []])
            parts = (np.abs(up) < 0.15, (up >= 0.15) & (up < 0.97), up >= 0.97)
            for k, s in enumerate(parts):
                e[k] += float(a[s].sum())
            e[5].extend(a[parts[0]].tolist())
            e[3] = min(e[3], float(t[..., 1].min()))
            e[4] = max(e[4], float(t[..., 1].max()))
        for c in n.get("children", []):
            walk(c, m)

    for i in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return out


def colour_class(name: str, group: str) -> str:
    r, g, b = (int(name[k : k + 2], 16) / 255 for k in (3, 5, 7))
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    h *= 360
    if STYLES[group] is MONUMENT and not (200 < h < 310 and s > 0.09):
        v = min(1.0, v * 1.75)  # these models are painted dark
    if 200 < h < 310 and s < 0.3:
        if v > 0.6:
            return "steel"
        return "grey" if s < 0.09 and v > 0.3 else "night"
    if s < 0.27 and v > 0.83:
        return "light"
    if v < 0.36:
        return "night"
    if h < 25 or h > 345:
        return "red" if s > 0.42 else ("rose" if v > 0.62 else ("dark" if v < 0.5 else "grey"))
    if h < 60:
        if v < 0.5:
            return "dark"
        return "ochre" if s > 0.4 else ("sand" if s > 0.2 and v > 0.62 else "grey")
    if 130 < h < 200 and s < 0.5:
        return "teal" if v > 0.42 else "dark"
    return "vivid" if s > 0.2 else "grey"


def choose(key: str, sizes: dict) -> dict:
    group = key.split("/")[0]
    style = STYLES[group]
    shop = key.removesuffix(HOME) if Path(f"assets/models/{key.removesuffix(HOME)}.glb").exists() else key
    fixed = FIXED.get(group + "/", {}) | FIXED.get(shop, {})
    total = sum(sum(e[:3]) for e in sizes.values()) or 1.0
    top = max((e[4] for e in sizes.values()), default=1.0)
    out = {}

    def pick(kind: str) -> str:
        if "class:" + kind in fixed:
            return fixed["class:" + kind]
        tiles = style.get(kind, [""])
        return tiles[zlib.crc32(f"{shop}|{kind}".encode()) % len(tiles)]

    for name, (walls, slopes, tops, low, _, _) in sizes.items():
        if name in fixed:
            tile = fixed[name]
            pair = list(tile) if isinstance(tile, list) else [tile, ""]
        elif name in PLAIN or not re.fullmatch(r"vx_[0-9a-f]{6}", name):
            continue
        else:
            kind = colour_class(name, group)
            if walls + slopes + tops < max(0.01 * total, 4.0):
                continue
            up = slopes + tops
            steep = low > 0.4 * top and up > 0.45 * walls and 0.35 * tops < walls + slopes
            steep |= low > 0.15 * top and slopes > 0.12 * tops and walls > 0.3 * tops and up > walls
            steep |= style is MONUMENT and kind == "night" and tops > 100 and walls > 0.4 * tops
            if steep and kind != "light" and up > 8:
                pair = [pick("steep")] * 2
            elif tops > 20 and tops > 0.6 * walls and kind != "light":
                own = pick(kind) if walls > 60 or low < 1 else ""
                pair = [own, pick("flat")]
            else:
                if kind == "light" and "pale" in style and walls > 0.15 * total:
                    kind = "pale"
                pair = [pick(kind), pick("terrace") if tops > 60 and kind in ("light", "pale") else ""]
        if any(pair):
            out[name] = pair
    if shop in MASONRY:
        out = one_masonry(out, sizes, fixed, group)
    return out


def speckled(name: str, size: list) -> bool:
    """Is this tone strewn over a wall as many small stones? Ivy and wood are not meant."""
    if not re.fullmatch(r"vx_[0-9a-f]{6}", name) or name in PLAIN or len(size[5]) < 250:
        return False
    h, s, _ = colorsys.rgb_to_hsv(*(int(name[k : k + 2], 16) / 255 for k in (3, 5, 7)))
    ivy = 60 < h * 360 < 200 and s > 0.15
    return s < 0.33 and not ivy and 2 * float(np.median(size[5])) < 0.5


def one_masonry(out: dict, sizes: dict, fixed: dict, group: str) -> dict:
    """Stones and joints of one wall share a tile; otherwise single tones stand out as patches.
    `FIXED` names the leading tones, else the largest one leads; the others follow the one that is
    closest in colour and height."""
    stones = {n: s for n, s in sizes.items() if speckled(n, s)}
    lead = [n for n in stones if n in fixed and out.get(n, [""])[0] in STONE]
    lead = lead or sorted((n for n in stones if out.get(n, [""])[0] in STONE), key=lambda n: -sizes[n][0])[:1]
    high = max((s[4] for s in sizes.values()), default=0.0) or 1.0

    def rgb(n: str) -> np.ndarray:
        return np.array([int(n[k : k + 2], 16) / 255 for k in (3, 5, 7)])

    def gap(a: str, b: str) -> float:
        return float(np.linalg.norm(rgb(a) - rgb(b))) + abs(sizes[a][4] - sizes[b][4]) / high

    for n, s in stones.items():
        if n in fixed or not lead:
            continue
        to = min(lead, key=lambda m: gap(n, m))
        both = min(s[4], sizes[to][4]) - max(s[3], sizes[to][3])
        whole = max(s[4], sizes[to][4]) - min(s[3], sizes[to][3])
        # Dark tones over another height are roof edges, gates or frames, no joints.
        if colour_class(n, group) == "night" and both < 0.7 * whole:
            continue
        out[n] = [out[to][0], out.get(n, ["", ""])[1]]
    return out


def main() -> None:
    names = {t["name"] for t in json.loads((OUT.parent / "layers.json").read_text())["layers"]}
    table, missing = {}, []
    for root in [Path("."), *map(Path, sys.argv[1:])]:
        for path in sorted((root / "assets/models").glob("*/*.glb")):
            key = f"{path.parent.name}/{path.stem}"
            if path.parent.name not in STYLES or NO_HOUSE.match(key):
                continue
            sizes = measure(path)
            if sizes is None:
                missing.append(key)
                continue
            table[key] = table.get(key, {}) | choose(key, sizes)
    bad = {t for m in table.values() for p in m.values() for t in p if t and t not in names}
    if bad:
        sys.exit(f"unknown tiles: {bad}")
    lines = [f"{json.dumps(k)}: {json.dumps(v)}" for k, v in sorted(table.items()) if v]
    OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n")
    print(len(lines), "models,", "without tiles:", [k for k, v in table.items() if not v])
    print("not here:", missing)


if __name__ == "__main__":
    main()
