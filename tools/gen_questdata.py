# Builds ZyrumisLibram/QuestData.lua from QuestieDB (Forever 1.1.3) + Wowhead Forever facts.
# Facts only: quest IDs, names, levels, order, quest givers and where they stand.
import sys, json; sys.path.insert(0, "tools")
from readdb import *
store = load("x/QuestieDB/QuestieDB_Forever.toc")
d = json.load(open("paladin_quests.json"))
Q = {int(k): v for k, v in d["quests"].items()}
NPC = d["npcs"]; OBJ = d["objects"]; ITEM = d["items"]

# Quests QuestieDB lacks: name and level from Wowhead's Forever listing, giver from its quest page.
WOWHEAD = {
    97182: ("An Offering of Vengeance", 60, None), 84332: ("A Thane's Gratitude", 54, "Mysterious Chest"),
    97185: ("Justice and Retribution", 60, "Danitha Morr"), 97176: ("Exorcising Terrordale", 60, "Danitha Morr"),
    82135: ("The Price of Hope", 44, "Aeonas the Vindicated"), 97178: ("Ott of Tarren Mill", 60, None),
    97183: ("Blessed Arcanite Barding", 60, None), 97184: ("The Divination Scryer", 60, None),
    81885: ("The Ritual", 45, None), 84319: ("Oh No Ye Don't!", 54, None), 84414: ("Send Me On Me Way", 54, None),
    97186: ("Manna-Enriched Horse Feed", 60, None), 97180: ("Ott's Finest Work", 60, "Ott"),
}

def extra_entity(prefix, i, spawnField, zoneField):
    e = entity(store, prefix, i, [spawnField]) or {}
    sp = e.get(spawnField) or {}
    first = None
    if isinstance(sp, dict):
        for z, pts in sp.items():
            if pts: first = [z, pts[0]]; break
    nm = e.get(1); nm = nm.decode() if isinstance(nm, bytes) else nm
    return {"name": nm, "zone": e.get(zoneField), "spawn": first}

# Wowhead Forever quest pages (wowhead_check.json, read 2026-11-20) win for quest givers and places.
import os
WH = {}
if os.path.exists("wowhead_check.json"):
    WH = {int(k): v for k, v in json.load(open("wowhead_check.json", encoding="utf-8")).items()}

def info(qid):
    name, lvl, giver = info_questie(qid)
    w = WH.get(qid)
    if w:
        if w.get("title"):
            name = w["title"]
        if w.get("req"):
            lvl = int(w["req"][0])
        st, pt = w.get("start"), w.get("startPt")
        if st:
            giver = {"name": st[2].strip(), "zone": pt and pt["zone"], "spawn": None}
            if pt and pt.get("coord"):
                giver["spawn"] = [pt["zone"], pt["coord"]]
    return name, lvl, giver

def info_questie(qid):
    if qid in Q:
        q = Q[qid]
        name, lvl = q["name"], q.get("reqLevel") or 1
        giver = None
        g = q.get("start") or []
        if isinstance(g, dict): g = [g.get(1), g.get(2), g.get(3)]
        if len(g) > 0 and g[0]:
            giver = NPC.get(str(g[0][0])); kind = "npc"
        elif len(g) > 1 and g[1]:
            giver = OBJ.get(str(g[1][0])); kind = "obj"
        elif len(g) > 2 and g[2]:
            giver = {"name": (ITEM.get(str(g[2][0])) or {}).get("name"), "zone": None, "spawn": None}; kind = "item"
        return name, lvl, giver
    if qid == 93030:
        q = entity(store, "Quest", 93030, [2])
        return "The Knight of Mourning", 50, extra_entity("Npc", q[2][0][0], 7, 9)
    name, lvl, gname = WOWHEAD[qid]
    return name, lvl, ({"name": gname, "zone": None, "spawn": None} if gname else None)

A, H = "Alliance", "Horde"
HU, DW = 1, 4
# (key, title, reward text, faction, races or None, spell(s) that prove it done, steps, side quests)
# Mount spells (Wowhead Forever): Summon Warhorse 13819 and 1279399 (new), Summon Charger 23214,
# Summon Forsaken Charger 1296534.
# A step is an ID, or a tuple of IDs where any one counts (different trainers, branches).
M = [
    ("start", "First lessons", "Meet your paladin trainer", A, None, None,
        [(3101, 3107)], []),
    ("redemption", "Redemption", "Learn Redemption", A, HU, 7328,
        [(2998, 3681), 1641, 1642, 1643, 1644, 1780, 1781, 1786, (1787, 1790), 1788], []),
    ("redemption", "Redemption", "Learn Redemption", A, DW, 7328,
        [(2997, 2999, 3000), 1645, 1646, 1647, 1648, 1778, 1779, 1783, (1784, 1789), 1785], []),
    ("verigan", "Verigan's Fist", "Verigan's Fist (two-handed mace)", A, None, None,
        [(1793, 1794), 1649, 1650, 1651, 1652, 1653, 1654, 1806], [1442, 1655]),
    ("divinestorm", "Cloak of the Divine Storm", "Cloak of the Divine Storm", A, None, None,
        [78088, 78089, 78090, 78091, 78092, 78093], []),
    ("vindication", "Pauldrons of Vindication", "Pauldrons of Vindication", A, None, None,
        [96438, 79939, 79940, 96449, 79945, 79946, 79963, 79970], []),
    ("warhorse", "Warhorse", "Summon Warhorse", A, None, (13819, 1279399),
        [(1661, 4485, 4486)], []),
    ("whisper", "Whisper of Aeonas", "Whisper", A, None, None,
        [81762, 81764, 81765, 81766, 96476, 81790, 81885, 82135], [81944]),
    ("mightstone", "The Mightstone", "Mightstone weapon", A, None, None,
        [8415, 8414, 8416, 8418], []),
    ("thane", "Hammer of the Fallen Thane", "Hammer of the Fallen Thane", A, None, None,
        [84318, 84319, 84330, 84414, 84332], []),
    ("charger", "Charger", "Summon Charger", A, None, (23214,),
        [(7638, 7670), 7637, 7639, 7640, 7641, 7642, 7643, 7644, 7646, 7647], [7645, 7648, 7666]),

    ("start", "Bandarion Keep", "Your first paladin lessons", H, None, None,
        [98601, 90902, 91208, 91209, 91282, 91285, 91294, 91316, 91317, 95803], []),
    ("redemption", "Redemption", "Learn Redemption", H, None, 7328,
        [94427, 94434, 94435, 94436, 94438, 94440, 94441], []),
    ("moonsilver", "Moonsilver Blade and Wolfsbane", "Moonsilver Blade, then Wolfsbane", H, None, None,
        [91858, 91859, 91860, 91861, 91862, 96204, 95034, 95036, 95111, 95125, 95126, 95140], [95042]),
    ("warhorse", "Warhorse", "Summon Warhorse", H, None, (13819, 1279399),
        [97022, 94971], []),
    ("mourning", "Sword of Mourning", "Sword of Mourning", H, None, None,
        [93030, 99187], []),
    ("charger", "Charger", "Forsaken Charger", H, None, (1296534,),
        [97174, 97175, 97177, 97176, 97182, 97178, 97179, 97183, 97184, 97185], [97186, 97180]),
]

# Reward items from the chain's last quest (Wowhead Forever quest pages, 2026-11-20).
# choice: the quest lets you pick one of them.
REWARD_ITEMS = {
    ("verigan", A): (6953,),                  # 1806 The Test of Righteousness
    ("divinestorm", A): (277205,),            # 78093 Return to Delgren
    ("vindication", A): (277236,),            # 79970 Aeonas the Vindicated
    ("whisper", A): (221518,),                # 82135 The Price of Hope
    ("mightstone", A): (20504, 20505, 20512), # 8418 Forging the Mightstone, pick one
    ("thane", A): (227935,),                  # 84332 A Thane's Gratitude
    ("moonsilver", H): (268484, 267369),      # 95126 The Moonsilver Blade, then 95140 Old Fire-Eye
    ("mourning", H): (286408,),               # 99187 The Reliquary of Tyr
}
CHOICE = {("mightstone", A)}
# Chains the game only offers after another chain is done. Vindication: its
# first quest needs Return to Delgren (78093, end of Divine Storm), level 35
# (Wowhead Forever quest 96438 comments, 2026-12-05; not in QuestieDB).
# Whisper: its first quest (81762) is given by Aeonas the Vindicated, and the
# last Vindication quest (79970) leads into it (Wowhead Forever, 2026-12-05).
AFTER = {("vindication", A): "divinestorm", ("whisper", A): "vindication"}

# Heads-ups: what to prepare before a chain. Hand-picked facts, each with its source.
# dungeons: area IDs (the addon asks the game for the names); only where every
#   source of a needed item is inside that dungeon (QuestieDB spawns marked -1,-1).
# gather: (item ID, count or None); the addon asks the game for the name and
#   whether it can be traded (AH) or only farmed.
# notes: plain text.
HEADS = {
    # QuestieDB objectives of 1644/1648 and 94434: Linen Cloth.
    ("redemption", A): {"gather": [(2589, None)]},
    ("redemption", H): {"gather": [(2589, None)]},
    # 1654: Whitestone Oak Lumber only from Goblin Woodcarvers in the Deadmines (1581),
    # Jordan's Hammer only inside Shadowfang Keep (209).
    ("verigan", A): {"dungeons": [1581, 209]},
    # 81790: Triple-Brewed Molten Lager is sold only by Plugger Spazzring, inside 1585.
    ("whisper", A): {"dungeons": [1585], "notes": ["Triple-Brewed Molten Lager is bought from Plugger Spazzring."]},
    # 8418: all Voodoo Feather sources are inside the Sunken Temple (1477).
    ("mightstone", A): {"dungeons": [1477]},
    # 84330: Necrotic Runestone only from Maleki the Pallid, inside Stratholme (2017).
    ("thane", A): {"dungeons": [2017]},
    # 7642: Stratholme Holy Water only from crates inside Stratholme (2017); 7647: Blessed
    # Arcanite Barding from Risen Constructs inside Scholomance (2057). Materials: 7642, 7646, 7645.
    ("charger", A): {"dungeons": [2017, 2057], "gather": [(14047, None), (12360, None), (8836, None),
        (12800, None), (18335, None), (13724, None)]},
    # 79946 is a dungeon quest: Aeonas (217996) stands in the Scarlet Monastery (796), behind
    # Whitemane's door in the Cathedral. Two comments on 96449 call the assassin at the hut
    # a level 40 elite (Wowhead Forever 79945, 79946, 96449, 2026-12-06).
    ("vindication", A): {"dungeons": [796], "notes": ["An elite assassin attacks at Aeonas's hut.",
        "Aeonas is behind Whitemane's door in the Cathedral."]},
    # 95036: Whitestone Oak Lumber only in the Deadmines. 95140: Old Fire-Eye is elite (QuestieDB rank 1).
    ("moonsilver", H): {"dungeons": [1581], "notes": ["Old Fire-Eye is elite."]},
    # Same items as the Alliance chain (QuestieDB 97179, 97185); counts, gold and reputation
    # from a Wowhead Forever comment on 97174 (2026-12-05).
    ("charger", H): {"dungeons": [2017, 2057], "gather": [(14047, 40), (12360, 6), (8836, 10),
        (12800, 1), (18335, 1), (13724, 20)], "notes": ["Costs 350 gold.", "Needs Friendly with the Argent Dawn."]},
}

# Steps that start from a looted item, not a quest giver (QuestieDB quest field 11:
# 79945 from item 216610, 81766 from item 219929).
STEP_ITEM = {79945: 216610, 81766: 219929}
# How to get a step that is easy to miss. Wowhead Forever comments, 2026-12-06:
# 96449: Harold Riggs shows no quest until you pick the chat option about Aeonas;
#   the Old Dinghy south of the docks takes you to the hut.
# 79945: the Orders drop from the assassin who attacks at the hut.
STEP_NOTE = {
    96449: "Ask him about Aeonas (a chat option). The Old Dinghy just south of the docks takes you to the hut.",
    79945: "Looted from the assassin who attacks at Aeonas's hut.",
}

def heads_lua(h):
    parts = []
    if h.get("dungeons"):
        parts.append("dungeons = { " + ", ".join(map(str, h["dungeons"])) + " }")
    if h.get("gather"):
        parts.append("gather = { " + ", ".join("{ %d%s }" % (i, ", %d" % n if n else "") for i, n in h["gather"]) + " }")
    if h.get("notes"):
        parts.append("notes = { " + ", ".join(map(lua_str, h["notes"])) + " }")
    return "heads = { " + ", ".join(parts) + " },"

def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'

def step_lua(step):
    ids = list(step) if isinstance(step, tuple) else [step]
    name, lvl, giver = info(ids[0])
    parts = ["ids = { " + ", ".join(map(str, ids)) + " }", "name = " + lua_str(name), "level = %d" % lvl]
    if giver and giver.get("name"):
        parts.append("giver = " + lua_str(giver["name"]))
        sp = giver.get("spawn")
        if sp:
            parts.append("zone = %s, x = %.1f, y = %.1f" % (sp[0], sp[1][0], sp[1][1]))
        elif giver.get("zone"):
            parts.append("zone = %s" % giver["zone"])
    if ids[0] in STEP_ITEM:
        nm = entity(store, "Item", STEP_ITEM[ids[0]], [1])[1]
        parts.append("item = " + lua_str(nm.decode() if isinstance(nm, bytes) else nm))
    if ids[0] in STEP_NOTE:
        parts.append("note = " + lua_str(STEP_NOTE[ids[0]]))
    return "{ " + ", ".join(parts) + " }"

used = set()
out = ["-- Zyrumi's Libram: paladin class quest data (generated, do not edit by hand)",
       "-- Quest IDs, names, levels, order and quest givers for World of Warcraft: Forever,",
       "-- from Wowhead's Forever database (quest pages, 2026-11-20), QuestieDB 1.1.3 (Forever) where",
       "-- Wowhead names no quest giver.",
       "-- A step lists one or more quest IDs; any one of them counts (different",
       "-- trainers or branches). zone is an area ID; x, y are map coordinates.",
       "", "local ADDON_NAME, root = ...", "", "root.QUEST_DATA = {"]
for key, title, reward, fac, races, spell, steps, side in M:
    lvl = min(info(list(s)[0] if isinstance(s, tuple) else s)[1] for s in steps)
    out.append("    {")
    out.append("        key = %s, title = %s, reward = %s, faction = %s, level = %d,"
               % (lua_str(key), lua_str(title), lua_str(reward), lua_str(fac), lvl))
    if races: out.append("        races = %d," % races)
    if (key, fac) in AFTER: out.append("        after = %s," % lua_str(AFTER[(key, fac)]))
    if (key, fac) in HEADS: out.append("        " + heads_lua(HEADS[(key, fac)]))
    if (key, fac) in REWARD_ITEMS:
        out.append("        items = { " + ", ".join(map(str, REWARD_ITEMS[(key, fac)])) + " },")
        if (key, fac) in CHOICE: out.append("        choice = true,")
    if isinstance(spell, tuple): out.append("        spell = { " + ", ".join(map(str, spell)) + " },")
    elif spell: out.append("        spell = %d," % spell)
    out.append("        steps = {")
    for s in steps:
        out.append("            " + step_lua(s) + ",")
        used.update(s if isinstance(s, tuple) else [s])
    out.append("        },")
    if side:
        out.append("        side = {")
        for s in side:
            out.append("            " + step_lua(s) + ",")
            used.add(s)
        out.append("        },")
    out.append("    },")
out.append("}")
open("G:/Claude/ZyrumisLibram/QuestData.lua", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

wh = json.load(open("wowhead_ids.json"))
unused_names = {1659, 1660, 1662, 1663, 1664, 3023}
missing = [i for i in wh if i not in used and i not in unused_names]
print("milestones:", len(M), "quests used:", len(used))
print("Wowhead paladin quests not in the checklist:", [(i, info(i)[0]) for i in missing])
