#!/usr/bin/env python3
"""Génère les 30 missions de la campagne (maps/campaign/mission_XX.json) : acte 1 ici, actes 2 et 3
dans campaign_acts.py.

Chaque mission est décrite ici (carte, objets, objectifs, déclencheurs, vagues) puis écrite au format
de l'éditeur : on peut ensuite l'ouvrir et la retoucher dans l'éditeur de missions.
Lancer : python3 tools/build_campaign.py
"""
import json
import os
import random
import re
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "maps", "campaign")


# --------------------------------------------------------------------------------------------
# Carte
# --------------------------------------------------------------------------------------------
class Map:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [["."] * w for _ in range(h)]

    def put(self, x, y, ch):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = ch

    def get(self, x, y):
        return self.g[y][x]

    def rect(self, x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, ch)

    def frame(self, x0, y0, x1, y1, ch, gaps=()):
        for x in range(x0, x1 + 1):
            self.put(x, y0, ch)
            self.put(x, y1, ch)
        for y in range(y0, y1 + 1):
            self.put(x0, y, ch)
            self.put(x1, y, ch)
        for (x, y) in gaps:
            self.put(x, y, ".")

    def line(self, pts, ch, width=1, over=None):
        """Ligne 4-connexe par segments ; `over` : {ancien: nouveau} (ex. pont sur l'eau)."""
        cells = []
        for (a, b) in zip(pts, pts[1:]):
            (x0, y0), (x1, y1) = a, b
            n = max(abs(x1 - x0), abs(y1 - y0), 1)
            last = (x0, y0)
            cells.append(last)
            for k in range(1, n + 1):
                c = (round(x0 + (x1 - x0) * k / n), round(y0 + (y1 - y0) * k / n))
                if c[0] != last[0] and c[1] != last[1]:
                    cells.append((c[0], last[1]))
                cells.append(c)
                last = c
        r = width // 2
        for (x, y) in cells:
            for dy in range(-r, width - r):
                for dx in range(-r, width - r):
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < self.w and 0 <= yy < self.h:
                        cur = self.g[yy][xx]
                        if over and cur in over:
                            self.g[yy][xx] = over[cur]
                        elif cur in ".#" or cur == ch:
                            self.g[yy][xx] = ch

    def base(self, x, y, ch="B"):
        self.rect(x, y, x + 2, y + 2, ch)

    def deposit(self, x, y, ch, n=4):
        shape = [(0, 0), (1, 0), (0, 1), (1, 1), (2, 0), (2, 1)]
        for (dx, dy) in shape[:n]:
            self.put(x + dx, y + dy, ch)

    def rows(self):
        return ["".join(r) for r in self.g]

    @staticmethod
    def from_rows(rows):
        m = Map(len(rows[0]), len(rows))
        m.g = [list(r) for r in rows]
        return m


def layout_of_gd(path):
    s = open(os.path.join(ROOT, path)).read()
    body = re.search(r'LAYOUT := """\n(.*?)"""', s, re.S).group(1)
    return [r for r in body.split("\n") if r.strip()]


# --------------------------------------------------------------------------------------------
# Mission
# --------------------------------------------------------------------------------------------
class Mission:
    def __init__(self, name, ground, m, mtype="waves", waves=10, difficulty=1.0, interval=30.0):
        self.name, self.ground, self.map = name, ground, m
        self.mission = {"type": mtype, "briefing": "", "params": {}}
        self.waves, self.difficulty, self.interval = waves, difficulty, interval
        self.entities, self.objectives, self.triggers, self.variables = [], [], [], []
        self.wave_plan, self.factions = {}, {}
        self.rules = {}
        self._id = 0

    # --- objets ---
    def ent(self, kind, cell, **kw):
        self._id += 1
        e = {"id": self._id, "kind": kind, "cell": [cell[0], cell[1]]}
        e.update(kw)
        self.entities.append(e)
        return self._id

    # Difficulté des ennemis posés sur la carte (gardes, structures) : plus nombreux et plus solides.
    GUARD_HP, GUARD_DMG, GUARD_EXTRA, STRUCT_HP = 1.4, 1.2, 1, 1.35

    def _free(self, c):
        x, y = c
        if not (0 <= x < self.map.w and 0 <= y < self.map.h) or self.map.get(x, y) not in WALK:
            return False
        return all(tuple(e["cell"]) != (x, y) for e in self.entities)

    def enemy(self, t, cell, behavior="guard", **kw):
        kw.setdefault("hp_mul", self.GUARD_HP)
        kw.setdefault("dmg_mul", self.GUARD_DMG)
        return self.ent("enemy", cell, type=t, behavior=behavior, **kw)

    def squad(self, t, cells, behavior="guard", **kw):
        """Groupe de gardes : chaque position reçoit un renfort à côté (si la case est libre)."""
        ids = [self.enemy(t, c, behavior, **kw) for c in cells]
        for c in cells:
            added = 0
            for d in [(1, 0), (0, 1), (-1, 0), (0, -1), (1, 1)]:
                if added >= self.GUARD_EXTRA:
                    break
                n = (c[0] + d[0], c[1] + d[1])
                if self._free(n):
                    ids.append(self.enemy(t, n, behavior, **kw))
                    added += 1
        return ids

    def struct(self, t, cell, **kw):
        kw.setdefault("hp_mul", self.STRUCT_HP)
        return self.ent("structure", cell, type=t, **kw)

    def zone(self, cell, role, name, radius=2.5, **kw):
        return self.ent("zone", cell, role=role, name=name, radius=radius, **kw)

    def deco(self, sprite, cell, block=False, **kw):
        return self.ent("deco", cell, sprite=sprite, block=block, **kw)

    # --- objectifs ---
    def obj(self, oid, name, otype, kind="main", desc="", start="visible", after=None, deadline=0.0,
            reward=None, **params):
        o = {"id": oid, "name": name, "desc": desc, "kind": kind, "start": start, "after": after or [],
             "type": otype, "deadline": deadline, "fail_dead": [],
             "reward": reward or {"metal": 0, "essence": 0}}
        o.update(params)
        self.objectives.append(o)
        return oid

    # --- déclencheurs ---
    def trig(self, name, event, actions, cond=None, once=True, delay=0.0, else_=None):
        tid = "t%d" % (len(self.triggers) + 1)
        self.triggers.append({"id": tid, "name": name, "enabled": True, "once": once, "priority": 0,
                              "delay": delay, "event": event,
                              "cond": {"op": "and", "items": cond or []},
                              "actions": actions, "else": else_ or []})
        return tid

    def var(self, name, value=0, vtype="int"):
        self.variables.append({"name": name, "type": vtype, "value": value})

    def to_dict(self):
        scenario = {"objectives": self.objectives, "triggers": self.triggers, "variables": self.variables}
        if self.rules:
            scenario["rules"] = self.rules
        return {"version": 2, "name": self.name, "ground": self.ground, "waves": self.waves,
                "difficulty": self.difficulty, "interval": self.interval, "objectives": [],
                "mission": self.mission, "entities": self.entities, "scenario": scenario,
                "wave_plan": self.wave_plan, "factions": self.factions, "layout": self.map.rows()}


# --- Habillage des cartes : décors et reliefs ------------------------------------------------
WALK = set(".=HTYS")
DECOS = {
    "grass": ["plante", "buisson_sec", "rocher_petit", "rocher_petit_2", "rocher_petit_3", "cailloux", "cratere_petit", "rocher"],
    "sand": ["buisson_sec", "os_creature", "os_creature_2", "rocher_petit_4", "cailloux", "cratere", "cratere_petit_2", "rocher"],
    "dirt": ["debris_metal", "debris_metal_2", "cratere_petit_3", "barils_2", "caisses_3", "cailloux", "ruine_2", "rocher_petit"],
    "mars": ["champignon_alien", "champignon_alien_2", "plante_alien", "plante_alien_2", "plante_alien_3", "flaque_acide_3",
             "os_creature_3", "cristal_essence_3", "cratere"],
    "metal": ["debris_metal", "debris_metal_2", "plaque_egout", "plaque_egout_2", "lampadaire_2", "barils_3", "caisses", "generateur_2"],
}


def _reachable(mp, starts):
    seen = set(starts)
    q = deque(starts)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and 0 <= n[0] < mp.w and 0 <= n[1] < mp.h and mp.get(*n) in WALK | set("MEB"):
                seen.add(n)
                q.append(n)
    return seen


def dress(m, seed, decos=28, rocks=10, ponds=0):
    """Ajoute des décors, des amas rocheux et des mares sans jamais couper un passage :
    chaque bloc est retiré s'il isole un point d'apparition ou un objet de la base."""
    rng = random.Random(seed)
    mp = m.map
    base = [(x, y) for y in range(mp.h) for x in range(mp.w) if mp.get(x, y) == "B"]
    keep = [tuple(e["cell"]) for e in m.entities if e["kind"] not in ("deco", "structure", "shield")]
    keep += [(x, y) for y in range(mp.h) for x in range(mp.w) if mp.get(x, y) == "S"]
    busy = set(tuple(e["cell"]) for e in m.entities)

    def near_important(x, y, r):
        for (a, b) in base + keep:
            if abs(a - x) <= r and abs(b - y) <= r:
                return True
        return False

    def ok():
        reach = _reachable(mp, base)
        return all(k in reach or mp.get(*k) not in WALK for k in keep)

    for kind, count in (("#", rocks), ("~", ponds)):
        for _ in range(count * 6):
            if count <= 0:
                break
            x, y = rng.randrange(1, mp.w - 2), rng.randrange(1, mp.h - 2)
            shape = [(0, 0), (1, 0), (0, 1), (1, 1), (2, 0), (0, 2)][: rng.randint(3, 6)]
            cells = [(x + dx, y + dy) for dx, dy in shape]
            if any(not (0 < a < mp.w - 1 and 0 < b < mp.h - 1) or mp.get(a, b) != "." or (a, b) in busy
                   or near_important(a, b, 3) for a, b in cells):
                continue
            for a, b in cells:
                mp.put(a, b, kind)
            if ok():
                count -= 1
            else:
                for a, b in cells:
                    mp.put(a, b, ".")
    names = DECOS.get(m.ground, DECOS["grass"])
    placed = 0
    for _ in range(decos * 8):
        if placed >= decos:
            break
        x, y = rng.randrange(1, mp.w - 1), rng.randrange(1, mp.h - 1)
        if mp.get(x, y) != "." or (x, y) in busy or near_important(x, y, 2):
            continue
        m.deco(rng.choice(names), (x, y))
        busy.add((x, y))
        placed += 1


# --- raccourcis d'actions -------------------------------------------------------------------
def msg(text, speaker="QG", seconds=7.0):
    return {"type": "message", "speaker": speaker, "text": text, "seconds": seconds}


def alert(text):
    return {"type": "alert", "text": text}


def notify(text):
    return {"type": "notify", "text": text}


def give(res, amount):
    return {"type": "give", "res": res, "amount": amount}


def spawn(etype, count, zone, behavior="march", faction="", target=-1):
    a = {"type": "spawn", "team": "enemy", "enemy_type": etype, "unit_type": "soldier", "count": count,
         "zone": zone, "behavior": behavior, "faction": faction}
    if target >= 0:
        a["target"] = target
    return a


def spawn_ally(utype, count, zone):
    return {"type": "spawn", "team": "player", "enemy_type": "normal", "unit_type": utype, "count": count,
            "zone": zone, "behavior": "march", "faction": ""}


def marker(obj, text, seconds=12.0):
    return {"type": "marker", "obj": obj, "text": text, "seconds": seconds}


def wave(wid, name, groups, start="auto", delay=30.0, hp=1.0, **kw):
    w = {"id": wid, "name": name, "start": start, "delay": delay, "objective": "", "order": "progressive",
         "spacing": 0.9, "hp": hp, "behavior": "base", "target": -1, "zone": -1, "repeat": 0, "every": 30.0,
         "groups": [dict({"type": t, "count": c, "spawn": "", "escort": 0, "escort_type": "normal"}) for (t, c) in groups]}
    w.update(kw)
    return w


def var_is(name, cmp, value):
    return {"type": "var", "var": name, "cmp": cmp, "value": value}


# ============================================================================================
# 1. Premier contact — défense classique (tutoriel)
# ============================================================================================
def m01():
    m = Mission("Premier contact", "grass", Map.from_rows(layout_of_gd("maps/map_01.gd")), "waves",
                waves=8, difficulty=0.9, interval=34.0)
    m.mission["briefing"] = ("Une colonie d'aliens rampants a repéré notre avant-poste. Fais travailler tes ouvriers, "
                             "construis des tourelles sur leur passage et tiens bon jusqu'à la dernière vague.")
    m.var("tours")
    m.var("unites")
    m.obj("o1", "Repousser les 8 vagues", "survive_waves", waves=0)
    m.obj("o2", "Construire 4 tourelles", "condition", kind="secondary",
          desc="Bonus : 100 métal.", reward={"metal": 100, "essence": 0},
          cond={"op": "and", "items": [var_is("tours", ">=", 4)]})
    m.obj("o3", "Former 3 soldats à la caserne", "condition", kind="secondary",
          desc="Construis une caserne, puis forme 3 soldats. Bonus : 60 métal.", reward={"metal": 60, "essence": 0},
          cond={"op": "and", "items": [var_is("unites", ">=", 3)]})
    m.trig("Compter les tourelles", {"type": "building_built", "kind": "tower"},
           [{"type": "var_add", "var": "tours", "value": 1}], once=False)
    m.trig("Compter les unités", {"type": "created", "team": "player"},
           [{"type": "var_add", "var": "unites", "value": 1}], once=False)
    m.trig("Mi-parcours", {"type": "wave_ended", "wave": "", "n": 4},
           [msg("Bien joué, commandant. Les prochaines vagues seront plus nombreuses : pense à améliorer tes tourelles.")])
    m.trig("Dernière vague", {"type": "wave_started", "wave": "", "n": 8},
           [alert("Dernière vague ! Tout ce qu'ils ont en réserve arrive.")])
    m.deco("antenne", (2, 2))
    m.deco("caisses", (10, 4))
    m.deco("sacs_sable", (12, 13))
    return m


# ============================================================================================
# 2. Ligne de ravitaillement — escorter 3 convois alliés jusqu'à la base
# ============================================================================================
def m02():
    mp = Map(48, 30)
    # Canyon : falaises en haut et en bas, une route qui serpente d'est en ouest.
    mp.rect(0, 0, 47, 1, "#")
    mp.rect(0, 28, 47, 29, "#")
    for (x0, y0, x1, y1) in [(14, 2, 17, 9), (26, 20, 30, 27), (34, 2, 37, 8), (20, 11, 22, 14), (40, 18, 43, 22)]:
        mp.rect(x0, y0, x1, y1, "#")
    route = [(47, 6), (38, 10), (31, 10), (25, 17), (18, 17), (12, 14), (8, 14)]
    mp.line(route, "=", 2)
    mp.base(4, 13)
    mp.deposit(4, 8, "M")
    mp.deposit(9, 20, "M")
    mp.deposit(3, 19, "E", 3)
    mp.deposit(22, 23, "M")
    mp.put(24, 2, "S")
    mp.put(30, 27, ".")
    mp.put(33, 27, "S")
    m = Mission("Ligne de ravitaillement", "sand", mp, "escort_defend", waves=9, difficulty=0.9, interval=32.0)
    m.mission.update({"briefing": "Trois camions de munitions traversent le canyon jusqu'à la base. Les aliens vont tenter de les "
                                  "arrêter. Garde la route dégagée : chaque camion doit arriver.",
                      "waves_enabled": True, "convoy_count": 3, "convoy_start": 35.0, "convoy_interval": 55.0})
    m.ent("escortee", (47, 6), name="Entrée du canyon")
    for i, c in enumerate([(38, 10), (31, 10), (25, 17), (18, 17), (8, 14)]):
        m.ent("waypoint", c, order=i, pause=4.0 if i == 2 else 0.0, name="Point %d" % (i + 1))
    nest = m.struct("e_barracks", (38, 23), name="Nid des pillards")
    m.squad("normal", [(36, 22), (36, 25), (41, 26)])
    m.obj("o1", "Faire arriver les 3 convois", "convoys", desc="Un convoi détruit = mission échouée.", count=0)
    m.obj("o2", "Détruire le nid des pillards", "destroy", kind="secondary", desc="Il envoie des renforts sur la route. Bonus : 150 métal.",
          reward={"metal": 150, "essence": 0}, what="targets", targets=[nest], count=0)
    m.trig("Annonce", {"type": "time", "seconds": 4.0},
           [msg("Premier convoi dans 30 secondes. Place des tourelles le long de la route !")])
    m.trig("Convoi arrivé", {"type": "convoy_arrived"}, [notify("Convoi arrivé à la base : +80 métal"), give("metal", 80)], once=False)
    m.trig("Convoi en danger", {"type": "convoy_destroyed"}, [alert("Un convoi a été détruit !")])
    m.trig("Nid repéré", {"type": "spotted", "obj": nest, "radius": 7.0},
           [marker(nest, "Nid des pillards", 10.0), msg("Un nid au sud ! Le détruire coupera leurs renforts.", "Éclaireur")])
    m.deco("chantier", (44, 4))
    m.deco("os_creature", (28, 14))
    m.deco("barils", (10, 11))
    return m


# ============================================================================================
# 3. Têtes de pont — capturer 3 positions
# ============================================================================================
def m03():
    mp = Map(48, 30)
    mp.base(3, 13)
    # Rivière nord-sud avec deux ponts.
    mp.line([(20, 0), (19, 8), (21, 15), (19, 22), (20, 29)], "~", 2)
    mp.line([(14, 6), (27, 6)], "=", 1, over={"~": "H"})
    mp.line([(14, 23), (27, 23)], "=", 1, over={"~": "H"})
    for (x0, y0, x1, y1) in [(30, 12, 33, 17), (38, 3, 40, 6), (38, 23, 40, 26), (8, 2, 10, 4), (8, 25, 10, 27)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(6, 8, "M")
    mp.deposit(6, 19, "M")
    mp.deposit(10, 14, "E", 3)
    mp.deposit(26, 14, "M")
    mp.put(47, 4, "S")
    mp.put(47, 25, "S")
    m = Mission("Têtes de pont", "grass", mp, "capture", waves=12, difficulty=1.0, interval=36.0)
    m.mission.update({"briefing": "Pour avancer vers l'est, il faut tenir les trois positions clés de la vallée. "
                                  "Chasse les gardes, puis reste sur chaque zone le temps de l'occuper. "
                                  "Chaque position prise te rapporte des renforts.",
                      "waves_enabled": True})
    z1 = m.zone((25, 6), "capture", "Pont nord", 2.5, time=20.0)
    z2 = m.zone((36, 15), "capture", "Colline", 3.0, time=25.0)
    z3 = m.zone((25, 23), "capture", "Pont sud", 2.5, time=20.0)
    m.squad("normal", [(26, 5), (27, 7), (24, 7)])
    m.squad("spitter", [(37, 13), (37, 17)])
    m.enemy("brute", (35, 15))
    m.squad("armored", [(26, 22), (24, 24)])
    m.struct("e_tower_gun", (38, 15), name="Tourelle de la colline")
    m.obj("o1", "Prendre les 3 positions", "capture", zones=[], need=0, time=0.0, obj=-1)
    m.obj("o2", "Tout prendre en moins de 7 minutes", "capture", kind="secondary", deadline=420.0,
          desc="Bonus : 150 essence.", reward={"metal": 0, "essence": 150}, zones=[], need=0, time=0.0, obj=-1)
    for z, label in [(z1, "Pont nord"), (z2, "Colline"), (z3, "Pont sud")]:
        m.trig("%s prise" % label, {"type": "zone_captured", "zone": z},
               [notify("%s prise : une tourelle est déployée" % label), {"type": "build", "build_type": "gun", "zone": z},
                give("metal", 100)])
    m.trig("Contre-attaque", {"type": "zone_captured", "zone": z2},
           [alert("Contre-attaque sur la colline !"), spawn("fast", 6, z2, "attack_zone", target=z2)], delay=12.0)
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("Trois zones à prendre : le pont nord, la colline et le pont sud. Les gardes doivent tomber d'abord.")])
    m.deco("ruine_1", (31, 20))
    m.deco("plante", (13, 11))
    m.deco("rocher", (43, 12))
    return m


# ============================================================================================
# 4. Libération — pirater la prison, libérer les prisonniers, les évacuer
# ============================================================================================
def m04():
    mp = Map(48, 30)
    mp.base(3, 13)
    # Enceinte de la prison (murs), une porte à l'ouest.
    mp.frame(30, 6, 44, 23, "W")
    mp.rect(37, 6, 37, 14, "W")
    mp.rect(37, 16, 37, 23, "W")
    for y in (13, 14, 15):
        mp.put(30, y, ".")
    mp.put(37, 15, ".")
    for (x0, y0, x1, y1) in [(16, 2, 19, 6), (16, 23, 19, 27), (24, 12, 25, 17)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(7, 7, "M")
    mp.deposit(8, 20, "M")
    mp.deposit(12, 13, "E", 3)
    mp.put(47, 2, "S")
    mp.put(47, 27, "S")
    m = Mission("Libération", "dirt", mp, "waves", waves=6, difficulty=1.0, interval=40.0)
    m.mission.update({"briefing": "Nos soldats sont retenus dans la prison alien à l'est. Pirate le terminal pour ouvrir "
                                  "la porte, libère les trois cellules puis ramène au moins 6 hommes à la zone d'évacuation.",
                      "waves_enabled": True})
    term = m.ent("terminal", (27, 9), time=8.0, name="Terminal de la prison")
    door = m.ent("door", (30, 13), len=3, vertical=True, link=term, name="Porte de la prison")
    cells = [m.ent("prisoners", c, count=3, unit="soldier", name="Cellule %d" % (i + 1))
             for i, c in enumerate([(34, 9), (34, 20), (41, 15)])]
    m.squad("normal", [(28, 8), (28, 11), (26, 10)])
    m.squad("spitter", [(33, 14), (33, 16)], behavior="guard")
    m.squad("armored", [(40, 10), (40, 20)])
    laser = m.struct("e_tower_laser", (35, 15), name="Laser du mirador")
    ex = m.zone((7, 4), "extraction", "Zone d'évacuation", 2.5)
    m.wave_plan = {"mode": "custom", "list": [
        wave("w1", "Patrouille", [("normal", 6)], start="auto", delay=70.0),
        wave("w2", "Éclaireurs", [("fast", 8)], start="auto", delay=45.0),
        wave("alarme", "Alarme de la prison", [("armored", 3), ("fast", 10), ("spitter", 4)], start="trigger", hp=1.1),
        wave("w3", "Renforts", [("normal", 10), ("brute", 2)], start="auto", delay=50.0),
    ]}
    m.obj("o1", "Pirater le terminal de la prison", "interact", desc="Une unité doit rester 8 s à côté du terminal.",
          targets=[term], count=0)
    m.obj("o2", "Libérer les 3 cellules", "interact", start="after", after=["o1"], targets=cells, count=0)
    m.obj("o3", "Évacuer 6 soldats", "reach", start="after", after=["o2"],
          desc="Amène 6 unités dans la zone d'évacuation au nord-ouest.", zone=ex, who="player", obj=-1, count=6, extract=True)
    m.obj("o4", "Détruire le laser du mirador", "destroy", kind="secondary", desc="Bonus : 120 essence.",
          reward={"metal": 0, "essence": 120}, what="targets", targets=[laser], count=0)
    m.trig("Repérage", {"type": "time", "seconds": 3.0},
           [msg("Le terminal est au nord-ouest de l'enceinte. Il faut des soldats : construis une caserne pour les former."), marker(term, "Terminal", 15.0)])
    m.trig("Porte ouverte", {"type": "interaction", "obj": term},
           [alert("Porte ouverte ! L'alarme retentit."), {"type": "wave_launch", "wave": "alarme"}])
    m.trig("Évacuation", {"type": "objective_done", "objective": "o2"},
           [msg("Tout le monde dehors ! Direction la zone d'évacuation."), marker(ex, "Évacuation", 20.0)])
    m.deco("projecteur", (31, 5))
    m.deco("herse", (29, 17))
    m.deco("caisses_2", (12, 6))
    return m


# ============================================================================================
# 5. Nuit des nuées — tenir 6 minutes en protégeant le labo
# ============================================================================================
def m05():
    mp = Map(48, 30)
    mp.base(4, 13)
    for (x0, y0, x1, y1) in [(12, 3, 14, 8), (12, 21, 14, 26), (30, 0, 32, 5), (30, 24, 32, 29), (38, 12, 39, 17)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 8, "M")
    mp.deposit(8, 19, "M")
    mp.deposit(3, 4, "E", 3)
    mp.deposit(18, 14, "E", 2)
    for c in [(47, 3), (47, 15), (47, 26), (24, 0)]:
        mp.put(c[0], c[1], "S")
    m = Mission("Nuit des nuées", "mars", mp, "survive", waves=40, difficulty=1.1, interval=24.0)
    m.mission.update({"briefing": "Le labo avancé analyse un échantillon de la Ruche. Il lui faut 6 minutes. Cette nuit, "
                                  "les nuées volantes arrivent de partout : protège le labo à tout prix.",
                      "waves_enabled": True, "time": 360.0})
    lab = m.ent("defend", (24, 13), type="lab", name="Labo avancé", hp_mul=2.5)
    m.ent("ally_tower", (22, 11), type="missile", level=1)
    m.ent("ally_tower", (27, 12), type="missile", level=1)
    m.ent("ally_tower", (27, 16), type="gun", level=1)
    north = m.zone((24, 3), "trigger", "Nord", 2.0)
    south = m.zone((24, 26), "trigger", "Sud", 2.0)
    m.var("abattus")
    m.obj("o1", "Tenir 6 minutes", "survive_time", time=360.0)
    m.obj("o2", "Protéger la base et le labo avancé", "protect", desc="Si le labo tombe, l'échantillon est perdu.", targets=[], time=0.0)
    m.obj("o3", "Abattre 120 ennemis", "condition", kind="secondary", desc="Bonus : 200 métal.",
          reward={"metal": 200, "essence": 0}, cond={"op": "and", "items": [var_is("abattus", ">=", 120)]})
    m.trig("Compter", {"type": "killed", "who": "enemy", "obj": -1}, [{"type": "var_add", "var": "abattus", "value": 1}], once=False)
    m.trig("Nuée nord", {"type": "every", "seconds": 50.0},
           [spawn("flying", 5, north, "attack_zone", target=lab), spawn("swarmer", 6, north, "march")], once=False,
           cond=[{"type": "time", "cmp": ">=", "value": 60}])
    m.trig("Nuée sud", {"type": "every", "seconds": 65.0},
           [spawn("flying", 5, south, "attack_zone", target=lab), spawn("swarmer", 6, south, "march")], once=False,
           cond=[{"type": "time", "cmp": ">=", "value": 60}])
    m.trig("Début", {"type": "time", "seconds": 3.0},
           [msg("Des volants vont viser le labo : construis de l'anti-air autour de lui.", "Dr Vance")])
    m.trig("Mi-temps", {"type": "time", "seconds": 180.0}, [msg("Analyse à 50 %. Tenez bon !", "Dr Vance")])
    m.trig("Vaisseau-mère", {"type": "time", "seconds": 270.0},
           [alert("Un vaisseau-mère approche par le nord !"), spawn("mothership", 1, north, "attack_zone", target=lab)])
    m.trig("Dernière minute", {"type": "time", "seconds": 300.0}, [alert("Plus qu'une minute !")])
    m.deco("cristal_essence", (20, 20))
    m.deco("champignon_alien", (34, 8))
    m.deco("flaque_acide", (36, 22))
    return m


# ============================================================================================
# 6. Le docteur — escorter le VIP à travers la forêt
# ============================================================================================
def m06():
    mp = Map(52, 30)
    mp.base(3, 3)
    mp.line([(30, 0), (28, 10), (31, 19), (29, 29)], "~", 2)
    mp.line([(6, 7), (12, 12), (22, 14), (36, 14), (44, 20), (47, 24)], "=", 1, over={"~": "H"})
    for (x0, y0, x1, y1) in [(14, 2, 18, 9), (14, 17, 20, 27), (36, 2, 40, 9), (38, 21, 41, 27), (23, 20, 26, 24), (44, 10, 50, 14)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 2, "M")
    mp.deposit(2, 9, "M")
    mp.deposit(9, 9, "E", 3)
    mp.put(51, 2, "S")
    mp.put(34, 29, "S")
    m = Mission("Le docteur", "grass", mp, "escort", waves=10, difficulty=1.0, interval=40.0)
    m.mission.update({"briefing": "Le Dr Vance a trouvé une faiblesse de la Ruche. Escorte-le jusqu'à la navette au sud-est. "
                                  "La route traverse la forêt et le fleuve : les aliens tendent des embuscades. "
                                  "Le docteur suit tes ordres comme une unité.",
                      "waves_enabled": False})
    vip = m.ent("vip", (7, 8), type="medic", name="Dr Vance", hp_mul=4.0)
    m.ent("ally_unit", (8, 9), type="soldier")
    m.ent("ally_unit", (6, 9), type="soldier")
    m.ent("ally_unit", (8, 7), type="soldier")
    goal = m.zone((48, 25), "goal", "Navette", 2.5)
    amb1 = m.zone((22, 14), "trigger", "Lisière", 3.0)
    amb2 = m.zone((31, 14), "trigger", "Pont", 2.5)
    amb3 = m.zone((42, 18), "trigger", "Clairière", 3.0)
    s1 = m.zone((21, 11), "trigger", "Bosquet", 1.5)
    s2 = m.zone((34, 18), "trigger", "Rive", 1.5)
    s3 = m.zone((45, 16), "trigger", "Rochers", 1.5)
    nest = m.struct("e_barracks", (42, 3), name="Nid de la forêt")
    m.squad("normal", [(33, 12), (33, 16)])
    m.struct("e_tower_gun", (35, 11), name="Tourelle du pont")
    m.obj("o1", "Escorter le Dr Vance jusqu'à la navette", "escort", desc="S'il meurt, la mission est perdue.", obj=vip, zone=goal)
    m.obj("o2", "Détruire le nid de la forêt", "destroy", kind="secondary", desc="Bonus : 150 métal et 50 essence.",
          reward={"metal": 150, "essence": 50}, what="targets", targets=[nest], count=0)
    m.trig("Départ", {"type": "time", "seconds": 3.0},
           [msg("Je suis prêt. Restez près de moi, je ne sais pas me battre !", "Dr Vance"), marker(goal, "Navette", 15.0)])
    m.trig("Embuscade 1", {"type": "enter_zone", "zone": amb1, "who": "vip", "obj": -1},
           [alert("Embuscade !"), spawn("fast", 6, s1, "aggressive")])
    m.trig("Embuscade 2", {"type": "enter_zone", "zone": amb2, "who": "vip", "obj": -1},
           [alert("Ils sortent de la rive !"), spawn("spitter", 4, s2, "aggressive"), spawn("normal", 4, s2, "aggressive")])
    m.trig("Embuscade 3", {"type": "enter_zone", "zone": amb3, "who": "vip", "obj": -1},
           [alert("Dernière embuscade, la navette est proche !"), spawn("brute", 2, s3, "aggressive"), spawn("fast", 6, s3, "aggressive")])
    m.trig("Docteur blessé", {"type": "time", "seconds": 1.0}, [], once=True)
    m.deco("plante_alien", (12, 20))
    m.deco("os_creature_2", (25, 9))
    m.deco("antenne_2", (49, 27))
    return m


# ============================================================================================
# 7. Briser le bouclier — détruire les générateurs, puis la base
# ============================================================================================
def m07():
    mp = Map(52, 32)
    mp.base(3, 14)
    mp.frame(33, 5, 49, 26, "W", gaps=[(33, 14), (33, 15), (33, 16), (33, 17), (41, 5), (42, 5), (41, 26), (42, 26)])
    for (x0, y0, x1, y1) in [(15, 4, 18, 8), (15, 23, 18, 27), (24, 13, 26, 18)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 9, "M")
    mp.deposit(8, 21, "M")
    mp.deposit(12, 15, "E", 3)
    mp.deposit(22, 3, "M")
    mp.deposit(22, 27, "E", 3)
    mp.put(51, 1, "S")
    mp.put(51, 30, "S")
    m = Mission("Briser le bouclier", "metal", mp, "destroy_base", waves=10, difficulty=1.0, interval=40.0)
    m.mission.update({"briefing": "La base ennemie est protégée par un bouclier : tant qu'il tient, rien ne la touche. "
                                  "Deux générateurs l'alimentent, hors de l'enceinte. Détruis-les, puis rase la base.",
                      "waves_enabled": False})
    gen_n = m.struct("e_generator", (26, 3), name="Générateur nord")
    gen_s = m.struct("e_generator", (26, 27), name="Générateur sud")
    hq = m.struct("e_hq", (43, 14), name="Base ennemie")
    m.ent("shield", (44, 15), radius=7.0, link=gen_n, name="Bouclier nord")
    m.ent("shield", (44, 16), radius=7.0, link=gen_s, name="Bouclier sud")
    siege = m.struct("e_siege_tank", (36, 15), name="Char de siège")
    m.struct("e_tower_cannon", (35, 10))
    m.struct("e_tower_missile", (35, 21))
    m.struct("e_barracks", (45, 8))
    m.struct("e_tower_gun", (28, 5))
    m.struct("e_tower_gun", (28, 26))
    m.squad("normal", [(25, 6), (29, 3), (24, 3)])
    m.squad("armored", [(25, 26), (29, 28)])
    m.squad("spitter", [(40, 12), (40, 19)])
    m.obj("o1", "Détruire les 2 générateurs de bouclier", "destroy", what="targets", targets=[gen_n, gen_s], count=0)
    m.obj("o2", "Raser la base ennemie", "destroy", start="after", after=["o1"], what="bases", targets=[], count=0)
    m.obj("o3", "Détruire le char de siège", "destroy", kind="secondary", desc="Bonus : 200 métal.",
          reward={"metal": 200, "essence": 0}, what="targets", targets=[siege], count=0)
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("Générateurs au nord et au sud. N'attaque pas l'enceinte tant que le bouclier tient."),
            marker(gen_n, "Générateur", 15.0), marker(gen_s, "Générateur", 15.0)])
    m.trig("Nord tombé", {"type": "killed", "who": "obj", "obj": gen_n}, [notify("Générateur nord détruit")])
    m.trig("Sud tombé", {"type": "killed", "who": "obj", "obj": gen_s}, [notify("Générateur sud détruit")])
    yard = m.zone((38, 16), "trigger", "Cour de la base", 2.0)
    m.trig("Bouclier tombé", {"type": "objective_done", "objective": "o1"},
           [alert("Le bouclier est tombé ! À l'assaut !"), marker(hq, "Base ennemie", 15.0),
            spawn("armored", 4, yard, "march")])
    m.trig("Riposte", {"type": "every", "seconds": 75.0},
           [spawn("normal", 6, yard, "march")], once=False,
           cond=[{"type": "time", "cmp": ">=", "value": 60}])
    m.deco("generateur", (30, 9))
    m.deco("debris_metal", (20, 12))
    m.deco("lampadaire", (31, 13))
    return m


# ============================================================================================
# 8. Guerre des clans — deux ruches rivales qui se battent entre elles
# ============================================================================================
def m08():
    mp = Map(52, 32)
    mp.base(3, 14)
    for (x0, y0, x1, y1) in [(14, 4, 17, 9), (14, 22, 17, 27), (26, 14, 29, 17), (36, 0, 38, 4), (36, 27, 38, 31)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 9, "M")
    mp.deposit(8, 21, "M")
    mp.deposit(12, 15, "E", 3)
    mp.deposit(30, 9, "E", 3)
    mp.deposit(30, 22, "M")
    mp.put(51, 15, "S")
    mp.put(30, 0, "S")
    m = Mission("Guerre des clans", "mars", mp, "destroy_base", waves=10, difficulty=1.0, interval=40.0)
    m.mission.update({"briefing": "Deux ruches rivales se disputent la vallée : la Ruche verte au nord-est, le Clan écarlate "
                                  "au sud-est. Leurs essaims s'entretuent au centre. Profites-en pour détruire les deux ruches… "
                                  "mais si l'une tombe, l'autre pourrait changer d'avis.",
                      "waves_enabled": False})
    m.factions = {"list": [{"id": "f1", "name": "Clan écarlate", "camp": "enemy", "color": "ff4d5e"}],
                  "rel": {"enemy|f1": "enemy"}}
    hq_g = m.struct("e_hq", (45, 4), name="Ruche verte")
    hq_r = m.struct("e_hq", (45, 25), name="Ruche écarlate", faction="f1")
    m.struct("e_barracks", (40, 8))
    m.struct("e_barracks", (40, 21), faction="f1")
    m.struct("e_tower_gun", (42, 10))
    m.struct("e_tower_laser", (42, 22), faction="f1")
    m.squad("normal", [(39, 6), (41, 4)])
    m.squad("brute", [(40, 26)], faction="f1")
    m.squad("spitter", [(38, 24), (42, 27)], faction="f1")
    gz = m.zone((38, 7), "trigger", "Camp vert", 2.0)
    rz = m.zone((38, 24), "trigger", "Camp écarlate", 2.0)
    mid = m.zone((33, 16), "trigger", "Centre", 3.0)
    m.obj("o1", "Détruire les deux ruches", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Détruire le Clan écarlate en premier", "destroy", kind="secondary",
          desc="Le plus dangereux des deux. Bonus : 200 essence.", reward={"metal": 0, "essence": 200},
          what="targets", targets=[hq_r], count=0)
    m.trig("Briefing", {"type": "time", "seconds": 3.0},
           [msg("Regarde-les s'entretuer au centre. Attaque quand ils sont affaiblis.", "Éclaireur"), marker(mid, "Combats", 12.0)])
    m.trig("Essaim vert", {"type": "every", "seconds": 35.0}, [spawn("normal", 5, gz, "attack_zone", target=mid)], once=False)
    m.trig("Essaim écarlate", {"type": "every", "seconds": 40.0},
           [spawn("fast", 4, rz, "attack_zone", "f1", target=mid), spawn("spitter", 2, rz, "attack_zone", "f1", target=mid)], once=False)
    m.trig("Assaut sur la base", {"type": "every", "seconds": 90.0},
           [spawn("normal", 4, gz, "march"), spawn("fast", 4, rz, "march", "f1")], once=False,
           cond=[{"type": "time", "cmp": ">=", "value": 120}])
    m.trig("Ruche verte détruite", {"type": "killed", "who": "obj", "obj": hq_g},
           [{"type": "set_relation", "a": "enemy", "b": "f1", "rel": "ally"},
            alert("Les écarlates se retournent tous contre toi !"), spawn("fast", 8, rz, "march", "f1")])
    m.trig("Ruche écarlate détruite", {"type": "killed", "who": "obj", "obj": hq_r},
           [alert("Le Clan écarlate est tombé ! La Ruche verte envoie tout ce qu'elle a."), spawn("armored", 4, gz, "march")])
    m.trig("Ordre raté", {"type": "killed", "who": "obj", "obj": hq_g},
           [{"type": "obj_fail", "objective": "o2"}], cond=[{"type": "alive", "obj": hq_r}])
    m.deco("champignon_alien_2", (24, 6))
    m.deco("os_creature_3", (34, 13))
    m.deco("flaque_acide_2", (22, 25))
    return m


# ============================================================================================
# 9. Course aux données — récupérer 3 noyaux en temps limité, puis extraire
# ============================================================================================
def m09():
    mp = Map(50, 32)
    mp.base(3, 14)
    # Ruines : îlots de murs.
    for (x0, y0, x1, y1, gaps) in [(14, 3, 22, 9, [(18, 9)]), (30, 2, 38, 8, [(30, 5)]), (28, 22, 36, 28, [(32, 22)]),
                                   (40, 12, 47, 19, [(40, 15), (40, 16)])]:
        mp.frame(x0, y0, x1, y1, "W", gaps=gaps)
    for (x0, y0, x1, y1) in [(12, 22, 15, 26), (23, 14, 25, 18)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 8, "M")
    mp.deposit(8, 22, "M")
    mp.deposit(10, 15, "E", 3)
    mp.put(49, 2, "S")
    mp.put(49, 29, "S")
    mp.put(25, 31, "S")
    m = Mission("Course aux données", "dirt", mp, "waves", waves=30, difficulty=0.95, interval=32.0)
    m.mission.update({"briefing": "Une station de recherche abandonnée cache 4 noyaux de données sur la Ruche. Récupères-en 3 "
                                  "avant 9 minutes, puis amène 4 unités à la plateforme d'extraction. Plus tu en prends, "
                                  "plus les vagues s'accélèrent.",
                      "waves_enabled": True, "params": {"time_limit": 540.0, "time_out": "defeat"}})
    cores = [m.ent("pickup", c, label="Noyau de données", name="Noyau %d" % (i + 1))
             for i, c in enumerate([(18, 6), (34, 5), (32, 25), (44, 15)])]
    m.squad("normal", [(17, 5), (19, 7)])
    m.squad("spitter", [(33, 4), (35, 6)])
    m.squad("armored", [(31, 24), (33, 26)])
    m.squad("brute", [(43, 14)])
    m.enemy("spitter", (45, 17))
    m.struct("e_tower_gun", (38, 15))
    pad = m.zone((46, 27), "extraction", "Plateforme d'extraction", 2.5)
    m.obj("o1", "Récupérer 3 noyaux de données", "collect", desc="Une unité doit passer dessus.", count=3)
    m.obj("o2", "Extraire 4 unités", "reach", start="after", after=["o1"], desc="Plateforme au sud-est.",
          zone=pad, who="player", obj=-1, count=4, extract=True)
    m.obj("o3", "Récupérer les 4 noyaux", "collect", kind="secondary", desc="Bonus : 250 métal.",
          reward={"metal": 250, "essence": 0}, count=4)
    m.trig("Départ", {"type": "time", "seconds": 3.0},
           [msg("Les noyaux sont dans les ruines. Le chrono tourne : 9 minutes."),
            {"type": "timer_start", "timer": "limite", "seconds": 540.0, "label": "Extraction possible pendant", "show": True}])
    m.trig("Noyau pris", {"type": "interaction", "obj": -1},
           [notify("Noyau récupéré : les aliens s'agitent"), {"type": "wave_speed", "factor": 1.3}], once=False)
    m.trig("Plateforme", {"type": "objective_done", "objective": "o1"},
           [msg("Assez de données ! Tout le monde à la plateforme d'extraction."), marker(pad, "Extraction", 20.0)])
    m.deco("ruine_2", (25, 10))
    m.deco("conteneur_essence", (37, 11))
    m.deco("plaque_egout", (20, 18))
    return m


# ============================================================================================
# 10. La Ruche-Mère — assaut final en plusieurs phases
# ============================================================================================
def m10():
    mp = Map(56, 34)
    mp.base(3, 15)
    mp.line([(22, 0), (24, 9), (21, 17), (24, 25), (22, 33)], "~", 2)
    mp.line([(10, 16), (40, 16)], "=", 1, over={"~": "H"})
    mp.line([(14, 6), (30, 6)], "=", 1, over={"~": "H"})
    mp.line([(14, 27), (30, 27)], "=", 1, over={"~": "H"})
    mp.frame(40, 8, 54, 25, "W", gaps=[(40, 15), (40, 16), (40, 17), (47, 8), (47, 25)])
    for (x0, y0, x1, y1) in [(12, 2, 14, 4), (12, 29, 14, 31), (31, 12, 33, 14), (31, 19, 33, 21)]:
        mp.rect(x0, y0, x1, y1, "#")
    mp.deposit(8, 10, "M")
    mp.deposit(8, 22, "M")
    mp.deposit(12, 16, "E", 3)
    mp.deposit(28, 3, "M")
    mp.deposit(28, 29, "E", 3)
    mp.put(55, 2, "S")
    mp.put(55, 31, "S")
    mp.put(36, 0, "S")
    m = Mission("La Ruche-Mère", "mars", mp, "destroy_base", waves=8, difficulty=1.2, interval=45.0)
    m.mission.update({"briefing": "Grâce aux données du Dr Vance, nous connaissons le cœur de la Ruche. Trois pylônes protègent "
                                  "la Ruche-Mère. Détruis-les, abats le vaisseau-mère qui viendra la défendre, puis rase la Ruche. "
                                  "C'est l'assaut final, commandant.",
                      "waves_enabled": True})
    pyl = [m.struct("e_generator", c, name="Pylône %s" % n) for (c, n) in [((34, 3), "nord"), ((36, 16), "central"), ((34, 29), "sud")]]
    hq = m.struct("e_hq", (48, 15), name="Ruche-Mère", hp_mul=2.0)
    for i, g in enumerate(pyl):
        m.ent("shield", (48 + i, 16), radius=8.0, link=g, name="Bouclier %d" % (i + 1))
    m.struct("e_tower_laser", (44, 12))
    m.struct("e_tower_laser", (44, 20))
    m.struct("e_tower_cannon", (42, 16))
    m.struct("e_bunker", (37, 5))
    m.struct("e_bunker", (37, 27))
    m.struct("e_barracks", (51, 10))
    m.struct("e_siege_tank", (38, 16))
    m.squad("armored", [(33, 5), (35, 7)])
    m.squad("brute", [(35, 15), (35, 18)])
    m.squad("spitter", [(33, 28), (35, 30)])
    pris = m.ent("prisoners", (27, 22), count=2, unit="tank", name="Équipage capturé")
    m.squad("normal", [(26, 21), (28, 23), (26, 23)])
    m.wave_plan = {"mode": "custom", "list": [
        wave("w1", "Avant-garde", [("normal", 8), ("fast", 6)], delay=60.0),
        wave("w2", "Carapaces", [("shell", 4), ("normal", 8)], delay=60.0, hp=1.1),
        wave("w3", "Essaim", [("swarmer", 16), ("flying", 6)], delay=60.0, hp=1.2),
        wave("w4", "Siège", [("siege", 3), ("armored", 4)], delay=60.0, hp=1.3),
        wave("w5", "Marée", [("normal", 14), ("brute", 3), ("flying", 6)], delay=60.0, hp=1.4, repeat=3, every=70.0),
        wave("mere", "Vaisseau-mère", [("mothership", 1), ("flying", 10)], start="trigger", hp=1.3),
    ]}
    m.obj("o1", "Détruire les 3 pylônes", "destroy", what="targets", targets=pyl, count=0)
    m.obj("o2", "Abattre le vaisseau-mère", "destroy", start="after", after=["o1"], what="boss", targets=[], count=0)
    m.obj("o3", "Raser la Ruche-Mère", "destroy", start="after", after=["o2"], what="bases", targets=[], count=0)
    m.obj("o4", "Libérer l'équipage capturé", "interact", kind="secondary", desc="Deux chars rejoignent ton armée.",
          targets=[pris], count=0)
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("Pylônes au nord, au centre et au sud. Garde de quoi défendre la base : les vagues ne s'arrêtent pas."),
            marker(pyl[0], "Pylône", 15.0), marker(pyl[1], "Pylône", 15.0), marker(pyl[2], "Pylône", 15.0)])
    m.trig("Équipage repéré", {"type": "spotted", "obj": pris, "radius": 6.0},
           [msg("Un équipage de chars est retenu près du pont sud !", "Éclaireur"), marker(pris, "Équipage", 10.0)])
    m.trig("Pylônes détruits", {"type": "objective_done", "objective": "o1"},
           [alert("Les boucliers tombent… quelque chose d'énorme arrive !"), {"type": "wave_launch", "wave": "mere"}])
    m.trig("Vaisseau abattu", {"type": "objective_done", "objective": "o2"},
           [msg("Le vaisseau-mère est à terre ! Finis-en avec la Ruche !"), marker(hq, "Ruche-Mère", 20.0)])
    m.trig("Ruche à l'agonie", {"type": "time", "seconds": 1.0}, [], once=True)
    m.deco("cristal_essence_2", (18, 10))
    m.deco("os_creature", (30, 20))
    m.deco("champignon_alien_3", (45, 29))
    return m


# Habillage par mission : décors, amas rocheux, mares (les cartes à rivière n'ont pas de mares).
DRESS = {1: {"decos": 22, "rocks": 4}, 2: {"decos": 30, "rocks": 6}, 3: {"decos": 30, "rocks": 6},
         4: {"decos": 28, "rocks": 8}, 5: {"decos": 34, "rocks": 8, "ponds": 3}, 6: {"decos": 34, "rocks": 6},
         7: {"decos": 26, "rocks": 6}, 8: {"decos": 34, "rocks": 8, "ponds": 3}, 9: {"decos": 30, "rocks": 8},
         10: {"decos": 34, "rocks": 6}}

MISSIONS = [m01, m02, m03, m04, m05, m06, m07, m08, m09, m10]


def main():
    import campaign_acts  # actes 2 et 3 (missions 11 à 30)
    os.makedirs(OUT, exist_ok=True)
    levels = []
    dress_all = dict(DRESS)
    dress_all.update(campaign_acts.DRESS)
    for i, build in enumerate(MISSIONS + campaign_acts.MISSIONS, 1):
        m = build()
        dress(m, 1000 + i, **dress_all.get(i, {}))
        # Déclencheurs vides (gardés pour la lisibilité dans l'éditeur) : retirés.
        m.triggers = [t for t in m.triggers if t["actions"] or t["else"]]
        d = m.to_dict()
        rows = d["layout"]
        assert all(len(r) == len(rows[0]) for r in rows), m.name
        path = os.path.join(OUT, "mission_%02d.json" % i)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent="\t")
        levels.append('\t{"id": %d, "map": "res://maps/campaign/mission_%02d.json", "waves": %d, "difficulty": %s, "interval": %s},'
                      % (i, i, m.waves, m.difficulty, m.interval))
        print("mission_%02d.json  %-24s %dx%d  %d objets  %d objectifs  %d déclencheurs" % (
            i, m.name, len(rows[0]), len(rows), len(m.entities), len(m.objectives), len(m.triggers)))


    print("\nconst LEVELS (scripts/data/content.gd) :")
    print("\n".join(levels))


if __name__ == "__main__":
    main()
