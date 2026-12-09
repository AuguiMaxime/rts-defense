"""Actes 2 et 3 de la campagne (missions 11 à 30), importés par build_campaign.py.

Acte 1 (missions 1 à 10)  : « Alerte rouge »       — tenir l'avant-poste Kharon.
Acte 2 (missions 11 à 20) : « Contre-offensive »    — repousser la Ruche et les Déserteurs (bots).
Acte 3 (missions 21 à 30) : « Le cœur de la Ruche » — porter la guerre jusqu'à la Ruche Originelle.

Les ennemis qui construisent leur base (objets « bot_start ») sont pilotés par BotAI, comme en escarmouche.
"""
from build_campaign import Map, Mission, msg, alert, notify, give, spawn, spawn_ally, marker, wave, var_is


def _map(w, h, base=(3, 13), spawns=(), rocks=(), metal=(), essence=()):
    mp = Map(w, h)
    mp.base(*base)
    for (x0, y0, x1, y1) in rocks:
        mp.rect(x0, y0, x1, y1, "#")
    for c in metal:
        mp.deposit(c[0], c[1], "M", c[2] if len(c) > 2 else 4)
    for c in essence:
        mp.deposit(c[0], c[1], "E", c[2] if len(c) > 2 else 3)
    for (x, y) in spawns:
        mp.put(x, y, "S")
    return mp


def _count(m, var, event, name):
    m.var(var)
    m.trig(name, event, [{"type": "var_add", "var": var, "value": 1}], once=False)


def _bot(m, cell, faction="ruche", level="medium", name="QG ennemi", team=1, **kw):
    """QG d'un adversaire qui construit sa base (ses gisements doivent être à moins de 12 cases)."""
    return m.ent("bot_start", cell, team=team, faction_bot=faction, level=level, name=name, **kw)


# ============================================================================================
# ACTE 2 — CONTRE-OFFENSIVE
# ============================================================================================
def m11():
    mp = _map(50, 30, metal=[(7, 8), (7, 19), (24, 3)], essence=[(11, 14)],
              rocks=[(20, 10, 23, 13), (20, 17, 23, 20), (32, 0, 34, 4), (32, 25, 34, 29)])
    mp.deposit(44, 7, "M", 6)
    mp.deposit(44, 20, "M", 6)
    m = Mission("Le nid qui grandit", "grass", mp, "destroy_base", waves=0, difficulty=1.0)
    m.mission.update({"briefing": "Pour la première fois, la Ruche ne se contente plus d'attaquer : elle construit. Un nid "
                                  "s'installe à l'est, récolte le métal et forme ses propres armées. Frappe avant qu'il ne grandisse.",
                      "waves_enabled": False})
    hq = _bot(m, (44, 12), "ruche", "easy", "Nid de l'est", first_attack=300.0)
    _count(m, "batiments", {"type": "killed", "who": "enemy", "obj": -1}, "Compter les pertes ennemies")
    m.obj("o1", "Détruire le nid de l'est", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Le détruire en moins de 10 minutes", "destroy", kind="secondary", deadline=600.0,
          desc="Avant qu'il ne devienne trop gros. Bonus : 200 métal.", reward={"metal": 200, "essence": 0},
          what="targets", targets=[hq], count=0)
    m.obj("o3", "Éliminer 40 ennemis", "condition", kind="secondary", desc="Bonus : 100 essence.",
          reward={"metal": 0, "essence": 100}, cond={"op": "and", "items": [var_is("batiments", ">=", 40)]})
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("Le nid est à l'est. Ses ouvriers récoltent : chaque minute, il devient plus fort."), marker(hq, "Nid", 15.0)])
    m.trig("Première attaque", {"type": "time", "seconds": 290.0}, [alert("Le nid lance sa première attaque !")])
    return m


def m12():
    mp = _map(48, 30, spawns=[(47, 4), (47, 25)], metal=[(6, 8), (6, 19)], essence=[(10, 14)])
    mp.line([(22, 0), (21, 10), (23, 19), (22, 29)], "~", 3)
    mp.line([(16, 7), (29, 7)], "=", 1, over={"~": "H"})
    mp.line([(16, 22), (29, 22)], "=", 1, over={"~": "H"})
    m = Mission("Le pont de fer", "sand", mp, "waves", waves=10, difficulty=1.05, interval=34.0)
    m.mission.update({"briefing": "Deux ponts franchissent le fleuve. Prends-les, puis tiens le pont nord pendant 90 secondes "
                                  "le temps que le génie le mine.", "waves_enabled": True})
    zn = m.zone((22, 7), "capture", "Pont nord", 2.5, time=15.0)
    zs = m.zone((22, 22), "capture", "Pont sud", 2.5, time=15.0)
    m.squad("normal", [(24, 6), (24, 8)])
    m.squad("spitter", [(27, 21), (27, 23)])
    m.struct("e_tower_gun", (27, 7), name="Tourelle du pont nord")
    m.obj("o1", "Prendre les deux ponts", "capture", zones=[zn, zs], need=0, time=0.0, obj=-1)
    m.obj("o2", "Tenir le pont nord 90 secondes", "hold", start="after", after=["o1"], zone=zn, time=90.0,
          desc="Garde des unités sur le pont : le génie pose les charges.")
    m.obj("o3", "Survivre aux vagues", "survive_waves", waves=0)
    m.obj("o4", "Perdre moins de 5 unités", "condition", kind="secondary", desc="Bonus : 150 métal.",
          reward={"metal": 150, "essence": 0}, at_end=True, cond={"op": "and", "items": [var_is("pertes", "<", 5)]})
    _count(m, "pertes", {"type": "killed", "who": "player", "obj": -1}, "Compter les pertes")
    m.trig("Pont pris", {"type": "zone_captured", "zone": zn}, [notify("Pont nord pris"), give("metal", 80)])
    m.trig("Charges posées", {"type": "objective_done", "objective": "o2"}, [msg("Charges posées ! Le pont est à nous.", "Génie")])
    return m


def m13():
    mp = _map(50, 32, spawns=[(49, 3), (49, 28), (25, 31)], metal=[(7, 9), (7, 20)], essence=[(11, 15)],
              rocks=[(18, 4, 21, 8), (18, 23, 21, 27), (30, 13, 33, 18)])
    m = Mission("Réserves d'essence", "dirt", mp, "waves", waves=12, difficulty=1.05, interval=32.0)
    m.mission.update({"briefing": "Un dépôt d'essence a été pillé : ses caisses sont éparpillées dans la plaine. Récupère-les "
                                  "pendant que les vagues frappent ta base.", "waves_enabled": True})
    for i, c in enumerate([(24, 3), (38, 8), (38, 23), (26, 28), (44, 15)]):
        m.ent("pickup", c, label="Caisse d'essence", name="Caisse %d" % (i + 1))
    m.squad("normal", [(37, 7), (39, 9)])
    m.squad("armored", [(43, 14)])
    m.squad("spitter", [(37, 22)])
    m.obj("o1", "Récupérer 4 caisses d'essence", "collect", count=4)
    m.obj("o2", "Survivre aux 12 vagues", "survive_waves", waves=0)
    m.obj("o3", "Récupérer les 5 caisses", "collect", kind="secondary", count=5, desc="Bonus : 200 essence.",
          reward={"metal": 0, "essence": 200})
    m.trig("Caisse", {"type": "interaction", "obj": -1}, [give("essence", 40), notify("Caisse récupérée : +40 essence")], once=False)
    return m


def m14():
    mp = _map(54, 30, base=(3, 3), spawns=[(53, 2), (30, 29)], metal=[(8, 2), (2, 9)], essence=[(9, 9)])
    mp.frame(20, 10, 34, 20, "W", gaps=[(20, 14), (20, 15)])
    mp.rect(34, 14, 34, 15, "W")
    for (x0, y0, x1, y1) in [(40, 2, 44, 7), (40, 22, 44, 27), (12, 18, 15, 24)]:
        mp.rect(x0, y0, x1, y1, "#")
    m = Mission("Évasion", "metal", mp, "escort", waves=10, difficulty=1.05, interval=40.0)
    m.mission.update({"briefing": "L'ingénieure Okafor est piégée dans le complexe. Rejoins-la, pirate le terminal qui ouvre "
                                  "la porte est, puis escorte-la jusqu'à l'hélicoptère.", "waves_enabled": False})
    vip = m.ent("vip", (27, 15), type="medic", name="Ingénieure Okafor", hp_mul=3.0)
    term = m.ent("terminal", (31, 12), time=7.0, name="Terminal du complexe")
    m.ent("door", (34, 14), len=2, vertical=True, link=term, name="Porte est")
    goal = m.zone((49, 15), "goal", "Hélicoptère", 2.5)
    m.squad("normal", [(22, 12), (22, 18), (29, 18)])
    m.squad("spitter", [(38, 12), (38, 18)])
    nest = m.struct("e_barracks", (45, 13), name="Nid du col")
    m.obj("o1", "Pirater le terminal du complexe", "interact", targets=[term], count=0)
    m.obj("o2", "Escorter l'ingénieure jusqu'à l'hélicoptère", "escort", start="after", after=["o1"], obj=vip, zone=goal,
          desc="Si elle meurt, la mission est perdue.")
    m.obj("o3", "Détruire le nid du col", "destroy", kind="secondary", what="targets", targets=[nest], count=0,
          desc="Bonus : 150 métal.", reward={"metal": 150, "essence": 0})
    m.trig("Contact", {"type": "time", "seconds": 3.0}, [msg("Je suis coincée au centre ! Le terminal ouvre la porte est.", "Okafor")])
    m.trig("Porte", {"type": "interaction", "obj": term}, [alert("Porte ouverte : en route vers l'hélicoptère !"), marker(goal, "Hélicoptère", 15.0)])
    return m


def m15():
    mp = _map(48, 30, base=(4, 13), spawns=[(47, 2), (47, 15), (47, 27), (24, 0), (24, 29)],
              metal=[(8, 8), (8, 19)], essence=[(3, 4), (16, 14, 2)],
              rocks=[(13, 3, 15, 7), (13, 22, 15, 26), (36, 12, 37, 17)])
    m = Mission("Le siège de l'hôpital", "grass", mp, "survive", waves=40, difficulty=1.1, interval=26.0)
    m.mission.update({"briefing": "L'hôpital de campagne soigne les blessés de la contre-offensive. Il doit tenir 8 minutes, "
                                  "le temps d'évacuer tout le monde.", "waves_enabled": True, "time": 480.0})
    hos = m.ent("defend", (22, 13), type="barracks", name="Hôpital de campagne", hp_mul=2.5)
    m.ent("ally_tower", (20, 11), type="gun", level=1)
    m.ent("ally_tower", (26, 16), type="cannon", level=1)
    m.obj("o1", "Tenir 8 minutes", "survive_time", time=480.0)
    m.obj("o2", "Protéger l'hôpital", "protect", targets=[], time=0.0)
    m.obj("o3", "Construire 8 tourelles", "condition", kind="secondary", desc="Bonus : 150 métal.",
          reward={"metal": 150, "essence": 0}, cond={"op": "and", "items": [var_is("tours", ">=", 8)]})
    _count(m, "tours", {"type": "building_built", "kind": "tower"}, "Compter les tourelles")
    m.trig("Évacuation 1", {"type": "time", "seconds": 160.0}, [notify("Premier groupe évacué"), give("metal", 100)])
    m.trig("Évacuation 2", {"type": "time", "seconds": 320.0}, [notify("Deuxième groupe évacué"), give("metal", 100)])
    m.trig("Dernière minute", {"type": "time", "seconds": 420.0}, [alert("Dernier groupe ! Encore une minute !")])
    return m


def m16():
    mp = _map(50, 30, spawns=[(49, 27)], metal=[(6, 8), (6, 19)], essence=[(10, 14)],
              rocks=[(16, 0, 18, 7), (16, 22, 18, 29), (34, 10, 36, 19)])
    route = [(49, 3), (38, 4), (28, 9), (24, 15), (28, 21), (38, 26), (49, 26)]
    mp.line(route, "=", 1)
    m = Mission("Chasse aux convois", "sand", mp, "convoy", waves=8, difficulty=1.0, interval=40.0)
    m.mission.update({"briefing": "La Ruche ravitaille ses nids par la route du désert. Intercepte ses convois : il en faut "
                                  "au moins 3 sur 4.", "waves_enabled": True,
                      "convoy_count": 4, "convoy_need": 3, "convoy_start": 40.0, "convoy_interval": 60.0})
    for i, c in enumerate(route):
        m.ent("waypoint", c, order=i, pause=3.0 if i == 3 else 0.0, name="Point %d" % (i + 1))
    tw = m.struct("e_tower_cannon", (30, 6), name="Canon d'escorte")
    m.squad("armored", [(29, 12)])
    m.obj("o1", "Détruire 3 convois ennemis", "convoys_destroyed", count=0)
    m.obj("o2", "Détruire le canon d'escorte", "destroy", kind="secondary", what="targets", targets=[tw], count=0,
          desc="Bonus : 120 métal.", reward={"metal": 120, "essence": 0})
    m.obj("o3", "Détruire les 4 convois", "convoys_destroyed", kind="secondary", count=4, desc="Bonus : 150 essence.",
          reward={"metal": 0, "essence": 150})
    m.trig("Ordres", {"type": "time", "seconds": 3.0}, [msg("Premier convoi dans 40 secondes. Place tes tourelles près de la route.")])
    return m


def m17():
    mp = _map(56, 34, base=(3, 15), metal=[(8, 10), (8, 22)], essence=[(12, 16)],
              rocks=[(24, 6, 27, 10), (24, 23, 27, 27), (30, 15, 32, 18)])
    mp.deposit(49, 3, "M", 6)
    mp.deposit(49, 28, "M", 6)
    m = Mission("Les Déserteurs", "dirt", mp, "destroy_base", waves=0, difficulty=1.0)
    m.mission.update({"briefing": "Une unité de la colonie a déserté et pille nos dépôts. Elle a monté une base au nord-est, "
                                  "pendant qu'un nid de la Ruche grandit au sud-est. Détruis les deux.", "waves_enabled": False})
    h1 = _bot(m, (49, 7), "human", "easy", "Base des Déserteurs", first_attack=360.0)
    h2 = _bot(m, (49, 23), "ruche", "easy", "Nid du sud-est", team=2, first_attack=420.0)
    relay = m.zone((30, 4), "capture", "Relais radio", 2.5, time=20.0)
    m.obj("o1", "Détruire la base des Déserteurs et le nid", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Prendre le relais radio", "capture", kind="secondary", zones=[relay], need=0, time=0.0, obj=-1,
          desc="Il révèle leurs plans. Bonus : 150 métal.", reward={"metal": 150, "essence": 0})
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("Deux adversaires qui construisent : frappe le plus faible d'abord."), marker(h1, "Déserteurs", 12.0), marker(h2, "Nid", 12.0)])
    m.trig("Relais", {"type": "zone_captured", "zone": relay}, [msg("Ils vont attaquer par le centre !", "Radio")])
    return m


def m18():
    mp = _map(50, 32, base=(3, 14), spawns=[(49, 2), (49, 29), (49, 16)], metal=[(8, 9), (8, 21)],
              essence=[(13, 4), (13, 26), (28, 15)])
    m = Mission("Tempête d'essence", "mars", mp, "waves", waves=12, difficulty=0.95, interval=36.0)
    m.mission.update({"briefing": "Deux extracteurs pompent l'essence dont la contre-offensive a besoin. La Ruche le sait. "
                                  "Protège-les jusqu'à la fin des vagues.", "waves_enabled": True})
    for i, c in enumerate([(15, 7), (15, 22)]):
        m.ent("defend", c, type="forge", name="Extracteur %d" % (i + 1), hp_mul=3.5)
        m.ent("ally_tower", (c[0] + 3, c[1]), type="gun", level=1)
        m.ent("ally_tower", (c[0] + 3, c[1] + 2), type="cannon", level=1)
    m.obj("o1", "Survivre aux 12 vagues", "survive_waves", waves=0)
    m.obj("o2", "Protéger les extracteurs", "protect", targets=[], time=0.0)
    m.obj("o3", "Avoir 600 essence en réserve", "condition", kind="secondary", desc="Bonus : 200 métal.",
          reward={"metal": 200, "essence": 0}, cond={"op": "and", "items": [{"type": "resources", "res": "essence", "cmp": ">=", "value": 600}]})
    m.trig("Débit", {"type": "every", "seconds": 30.0}, [give("essence", 30)], once=False)
    return m


def m19():
    mp = _map(52, 30, base=(3, 13), spawns=[(51, 15)], metal=[(7, 8), (7, 19)], essence=[(11, 14)],
              rocks=[(16, 0, 19, 11), (16, 18, 19, 29), (30, 5, 33, 24)])
    m = Mission("Infiltration", "metal", mp, "waves", waves=6, difficulty=1.0, interval=50.0)
    m.mission.update({"briefing": "Une petite équipe doit passer par les trois points de repère jusqu'au terminal ennemi, "
                                  "le pirater, puis revenir. Si l'alarme sonne, tout le secteur se réveille.", "waves_enabled": True})
    for i, c in enumerate([(8, 12), (9, 14), (8, 16), (10, 12)]):
        m.ent("ally_unit", c, type="sniper" if i < 2 else "soldier")
    z1 = m.zone((22, 14), "trigger", "Repère 1", 2.0)
    z2 = m.zone((27, 3), "trigger", "Repère 2", 2.0)
    z3 = m.zone((38, 3), "trigger", "Repère 3", 2.0)
    term = m.ent("terminal", (44, 6), time=8.0, name="Terminal ennemi")
    alarm = m.zone((36, 15), "trigger", "Zone d'alarme", 4.0)
    m.squad("normal", [(42, 8), (46, 6)])
    m.var("alarme")
    m.obj("o1", "Passer par les 3 repères", "route", zones=[z1, z2, z3], who="player", obj=-1)
    m.obj("o2", "Pirater le terminal ennemi", "interact", start="after", after=["o1"], targets=[term], count=0)
    m.obj("o3", "Ne pas déclencher l'alarme", "condition", kind="secondary", desc="Bonus : 200 essence.",
          reward={"metal": 0, "essence": 200}, at_end=True, cond={"op": "and", "items": [var_is("alarme", "==", 0)]})
    m.trig("Alarme", {"type": "enter_zone", "zone": alarm, "who": "player", "obj": -1},
           [alert("Alarme ! Tout le secteur arrive."), {"type": "var_set", "var": "alarme", "value": 1},
            spawn("fast", 8, alarm, "aggressive"), {"type": "obj_fail", "objective": "o3"}])
    return m


def m20():
    mp = _map(56, 34, base=(3, 15), metal=[(8, 9), (8, 23)], essence=[(12, 16)],
              rocks=[(20, 4, 23, 9), (20, 24, 23, 29), (30, 14, 33, 19)])
    mp.deposit(47, 9, "M", 6)
    mp.deposit(47, 22, "M", 6)
    mp.deposit(52, 15, "E", 3)
    m = Mission("Le général déserteur", "grass", mp, "destroy_base", waves=0, difficulty=1.15)
    m.mission.update({"briefing": "Le général Kessler dirige les Déserteurs. Sa base est solide et son armée bien entraînée. "
                                  "Rase son QG pour terminer la contre-offensive.", "waves_enabled": False})
    hq = _bot(m, (48, 14), "human", "medium", "QG de Kessler", hp_mul=1.3, first_attack=240.0)
    pris = m.ent("prisoners", (30, 26), count=3, unit="grenadier", name="Prisonniers")
    m.squad("h_soldier", [(29, 25), (31, 27)])
    m.obj("o1", "Détruire le QG de Kessler", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Libérer les prisonniers", "interact", kind="secondary", targets=[pris], count=0,
          desc="Trois grenadiers rejoignent ton armée.")
    m.obj("o3", "Détruire toutes ses structures", "destroy", kind="secondary", what="structures", targets=[], count=0,
          desc="Bonus : 250 métal.", reward={"metal": 250, "essence": 0})
    m.trig("Kessler", {"type": "time", "seconds": 4.0},
           [msg("Tu crois pouvoir m'arrêter ? Mes hommes sont les meilleurs de la colonie.", "Gén. Kessler"), marker(hq, "QG", 12.0)])
    return m


# ============================================================================================
# ACTE 3 — LE CŒUR DE LA RUCHE
# ============================================================================================
def m21():
    mp = _map(52, 32, base=(3, 14), spawns=[(51, 2), (51, 29), (35, 31)], metal=[(8, 9), (8, 21)], essence=[(12, 15)])
    mp.line([(26, 0), (25, 12), (27, 20), (26, 31)], "~", 2)
    mp.line([(18, 15), (34, 15)], "=", 1, over={"~": "H"})
    m = Mission("Débarquement", "mars", mp, "waves", waves=10, difficulty=1.15, interval=32.0)
    m.mission.update({"briefing": "L'acte final commence : il faut un pied de l'autre côté du fleuve. Prends la plage, "
                                  "puis amène 8 unités sur la zone de débarquement.", "waves_enabled": True})
    beach = m.zone((32, 15), "capture", "Plage", 3.0, time=25.0)
    land = m.zone((40, 15), "goal", "Zone de débarquement", 3.0)
    m.squad("brute", [(31, 13), (31, 17)])
    m.squad("spitter", [(35, 12), (35, 18)])
    m.struct("e_bunker", (37, 14), name="Bunker de la plage")
    m.obj("o1", "Prendre la plage", "capture", zones=[beach], need=0, time=0.0, obj=-1)
    m.obj("o2", "Amener 8 unités sur la zone de débarquement", "reach", start="after", after=["o1"], zone=land,
          who="player", obj=-1, count=8, extract=False)
    m.obj("o3", "Survivre aux 10 vagues", "survive_waves", waves=0)
    m.obj("o4", "Détruire le bunker", "destroy", kind="secondary", what="structures", targets=[], count=0,
          desc="Bonus : 150 métal.", reward={"metal": 150, "essence": 0})
    return m


def m22():
    mp = _map(50, 32, base=(3, 14), spawns=[(49, 3), (49, 28)], metal=[(8, 9), (8, 21)], essence=[(12, 15)])
    for c in [(24, 6), (24, 25), (36, 15)]:
        mp.deposit(c[0] + 2, c[1] + 2, "E", 2)
    m = Mission("Champs de cristaux", "mars", mp, "waves", waves=12, difficulty=1.15, interval=30.0)
    m.mission.update({"briefing": "Les cristaux d'essence nourrissent la Ruche. Contrôle les trois champs en même temps "
                                  "pendant une minute pour poser les brouilleurs.", "waves_enabled": True})
    zs = [m.zone(c, "capture", n, 2.5, time=15.0) for c, n in [((24, 6), "Champ nord"), ((24, 25), "Champ sud"), ((36, 15), "Champ est")]]
    for z, c in zip(zs, [(26, 5), (26, 26), (38, 14)]):
        m.squad("normal", [c])
    m.obj("o1", "Contrôler les 3 champs ensemble pendant 60 s", "control", zones=zs, time=60.0)
    m.obj("o2", "Survivre aux vagues", "survive_waves", waves=0)
    m.obj("o3", "Garder 400 essence", "condition", kind="secondary", desc="Bonus : 200 métal.",
          reward={"metal": 200, "essence": 0}, cond={"op": "and", "items": [{"type": "resources", "res": "essence", "cmp": ">=", "value": 400}]})
    return m


def m23():
    mp = _map(52, 32, base=(3, 14), spawns=[(30, 0), (30, 31)], metal=[(8, 9), (8, 21)], essence=[(12, 15)])
    for x in (18, 26, 34, 42):
        gap = 4 if x in (18, 34) else 26
        mp.rect(x, 0, x, 31, "W")
        mp.rect(x, gap, x, gap + 2, ".")
    route = [(51, 27), (43, 27), (38, 5), (30, 5), (22, 27), (14, 27), (8, 16)]
    m = Mission("Le labyrinthe", "metal", mp, "escort_defend", waves=10, difficulty=1.1, interval=34.0)
    m.mission.update({"briefing": "Les derniers camions de munitions traversent la cité en ruines. Le trajet serpente : "
                                  "protège-les à chaque virage.", "waves_enabled": True,
                      "convoy_count": 3, "convoy_start": 30.0, "convoy_interval": 60.0})
    m.ent("escortee", (51, 27), name="Entrée de la cité")
    for i, c in enumerate(route[1:]):
        m.ent("waypoint", c, order=i, pause=0.0, name="Virage %d" % (i + 1))
    m.squad("spitter", [(30, 8), (22, 24)])
    m.obj("o1", "Faire arriver les 3 convois", "convoys", count=0)
    m.obj("o2", "Aucune tourelle détruite", "condition", kind="secondary", desc="Bonus : 200 métal.",
          reward={"metal": 200, "essence": 0}, at_end=True, cond={"op": "and", "items": [var_is("perdues", "==", 0)]})
    _count(m, "perdues", {"type": "building_destroyed", "obj": -1}, "Compter les bâtiments perdus")
    return m


def m24():
    mp = _map(54, 34, base=(3, 15), spawns=[(53, 16)], metal=[(8, 10), (8, 22)], essence=[(12, 16)],
              rocks=[(22, 10, 25, 13), (22, 20, 25, 23)])
    m = Mission("Nids profonds", "mars", mp, "destroy_base", waves=8, difficulty=1.15, interval=45.0)
    m.mission.update({"briefing": "Cinq nids creusés dans la roche alimentent les vagues. Détruis-les tous.", "waves_enabled": True})
    nests = [m.struct("e_barracks", c, name="Nid %d" % (i + 1)) for i, c in enumerate([(30, 3), (44, 6), (48, 16), (44, 26), (30, 29)])]
    for c in [(29, 6), (42, 9), (46, 19), (42, 24), (29, 27)]:
        m.squad("armored", [c])
    m.struct("e_tower_laser", (40, 16))
    m.obj("o1", "Détruire les 5 nids", "destroy", what="targets", targets=nests, count=0)
    m.obj("o2", "En moins de 12 minutes", "destroy", kind="secondary", deadline=720.0, what="targets", targets=nests, count=0,
          desc="Bonus : 250 essence.", reward={"metal": 0, "essence": 250})
    m.trig("Nid détruit", {"type": "killed", "who": "enemy", "obj": nests[0]}, [notify("Premier nid détruit")])
    return m


def m25():
    mp = _map(52, 32, base=(3, 14), metal=[(8, 9), (8, 21)], essence=[(12, 15)],
              rocks=[(22, 4, 26, 8), (22, 24, 26, 28), (24, 14, 26, 17)])
    mp.deposit(45, 8, "M", 6)
    mp.deposit(45, 22, "M", 6)
    m = Mission("Duel au crépuscule", "dirt", mp, "destroy_base", waves=0, difficulty=1.2)
    m.mission.update({"briefing": "Les restes des Déserteurs se sont alliés à un stratège de la Ruche. Une seule base, "
                                  "une armée redoutable : un vrai duel.", "waves_enabled": False})
    _bot(m, (45, 14), "human", "hard", "Bastion du stratège", first_attack=260.0)
    _count(m, "perdus", {"type": "building_destroyed", "obj": -1}, "Compter les bâtiments perdus")
    m.obj("o1", "Détruire le bastion", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Perdre au plus 3 bâtiments", "condition", kind="secondary", desc="Bonus : 300 métal.", at_end=True,
          reward={"metal": 300, "essence": 0}, cond={"op": "and", "items": [var_is("perdus", "<=", 3)]})
    m.obj("o3", "Détruire toutes ses structures", "destroy", kind="secondary", what="structures", targets=[], count=0,
          desc="Bonus : 200 essence.", reward={"metal": 0, "essence": 200})
    return m


def m26():
    mp = _map(50, 32, base=(3, 14), spawns=[(49, 2), (49, 15), (49, 29), (25, 0), (25, 31)],
              metal=[(8, 9), (8, 21)], essence=[(12, 15)], rocks=[(16, 4, 18, 8), (16, 24, 18, 28)])
    m = Mission("La marée", "mars", mp, "waves", waves=15, difficulty=1.25, interval=28.0)
    m.mission.update({"briefing": "La Ruche jette tout ce qu'elle a. Quinze vagues, et un monstre à la fin.", "waves_enabled": True})
    m.wave_plan = {"mode": "custom", "list": [
        wave("w%d" % i, "Marée %d" % i, g, delay=40.0, hp=1.0 + i * 0.06) for i, g in enumerate([
            [("normal", 10)], [("fast", 12)], [("spitter", 6), ("normal", 6)], [("armored", 4), ("swarmer", 12)],
            [("flying", 8)], [("shell", 5), ("normal", 10)], [("brute", 3), ("fast", 10)], [("siege", 3), ("spitter", 6)],
            [("swarmer", 24)], [("armored", 6), ("flying", 8)], [("brute", 5), ("shell", 5)], [("normal", 20), ("siege", 3)],
            [("flying", 14), ("fast", 14)], [("brute", 6), ("armored", 6), ("spitter", 8)], [("boss", 1), ("normal", 16)]], 1)]}
    m.obj("o1", "Survivre aux 15 vagues", "survive_waves", waves=0)
    m.obj("o2", "Abattre le monstre de la dernière vague", "destroy", kind="secondary", what="boss", targets=[], count=0,
          desc="Bonus : 300 essence.", reward={"metal": 0, "essence": 300})
    m.trig("Monstre", {"type": "wave_started", "wave": "", "n": 15}, [alert("Le monstre de la Ruche arrive !")])
    return m


def m27():
    mp = _map(54, 32, base=(3, 14), spawns=[(53, 2), (53, 29)], metal=[(8, 9), (8, 21)], essence=[(12, 15)])
    mp.frame(38, 8, 52, 23, "W", gaps=[(38, 15), (38, 16)])
    m = Mission("Sabotage", "metal", mp, "destroy_base", waves=10, difficulty=1.2, interval=40.0)
    m.mission.update({"briefing": "La forteresse de la Ruche est protégée par un bouclier. Sabote les trois terminaux de "
                                  "contrôle : le générateur deviendra vulnérable. Détruis-le, puis la forteresse.", "waves_enabled": True})
    terms = [m.ent("terminal", c, time=6.0, name="Terminal %d" % (i + 1)) for i, c in enumerate([(22, 4), (30, 15), (22, 27)])]
    gen = m.struct("e_generator", (34, 26), name="Générateur")
    hq = m.struct("e_hq", (45, 14), name="Forteresse")
    m.ent("shield", (46, 15), radius=7.0, link=gen, name="Bouclier")
    m.struct("e_tower_laser", (41, 12))
    m.struct("e_tower_laser", (41, 19))
    for c in [(21, 6), (31, 13), (21, 25)]:
        m.squad("spitter", [c])
    m.obj("o1", "Saboter les 3 terminaux", "interact", targets=terms, count=0)
    m.obj("o2", "Détruire le générateur", "destroy", start="after", after=["o1"], what="targets", targets=[gen], count=0)
    m.obj("o3", "Raser la forteresse", "destroy", start="after", after=["o2"], what="bases", targets=[], count=0)
    m.trig("Sabotage complet", {"type": "objective_done", "objective": "o1"},
           [alert("Les défenses du générateur sont tombées : détruis-le !"), marker(gen, "Générateur", 15.0)])
    return m


def m28():
    mp = _map(52, 34, base=(3, 15), spawns=[(51, 2), (51, 16), (51, 31)], metal=[(8, 10), (8, 22)], essence=[(12, 16)])
    m = Mission("Les trois fronts", "grass", mp, "capture", waves=12, difficulty=1.2, interval=34.0)
    m.mission.update({"briefing": "Trois positions à prendre, deux dépôts à protéger, et la Ruche qui frappe partout.",
                      "waves_enabled": True})
    zs = [m.zone(c, "capture", n, 2.5, time=20.0) for c, n in [((30, 5), "Front nord"), ((36, 17), "Front central"), ((30, 29), "Front sud")]]
    m.ent("defend", (16, 6), type="factory", name="Dépôt nord", hp_mul=2.0)
    m.ent("defend", (16, 26), type="factory", name="Dépôt sud", hp_mul=2.0)
    for c in [(31, 4), (37, 16), (31, 28)]:
        m.squad("brute", [c])
    m.obj("o1", "Prendre les 3 fronts", "capture", zones=zs, need=0, time=0.0, obj=-1)
    m.obj("o2", "Protéger les dépôts", "protect", targets=[], time=0.0)
    m.obj("o3", "Prendre le front central en premier", "capture", kind="secondary", zones=[zs[1]], need=0, time=0.0, obj=-1,
          deadline=240.0, desc="Avant 4 minutes. Bonus : 200 métal.", reward={"metal": 200, "essence": 0})
    return m


def m29():
    mp = _map(56, 34, base=(3, 15), metal=[(8, 9), (8, 23)], essence=[(12, 16)],
              rocks=[(24, 13, 27, 20)])
    mp.deposit(48, 3, "M", 6)
    mp.deposit(48, 28, "M", 6)
    m = Mission("Alliance fragile", "mars", mp, "destroy_base", waves=0, difficulty=1.25)
    m.mission.update({"briefing": "Deux ruches gardent la route de la Ruche Originelle. Un poste allié tient le centre : "
                                  "s'il tombe, nous perdons nos yeux sur le secteur.", "waves_enabled": False})
    _bot(m, (48, 7), "ruche", "hard", "Ruche nord", first_attack=240.0)
    _bot(m, (48, 23), "ruche", "medium", "Ruche sud", team=2, first_attack=300.0)
    post = m.ent("building", (30, 15), type="barracks", building=False, name="Poste allié")
    m.ent("ally_tower", (29, 13), type="missile", level=2)
    m.ent("ally_tower", (33, 18), type="cannon", level=2)
    m.obj("o1", "Détruire les deux ruches", "destroy", what="bases", targets=[], count=0)
    m.obj("o2", "Garder le poste allié en vie", "protect", kind="secondary", targets=[post], time=0.0,
          desc="Bonus : 300 essence.", reward={"metal": 0, "essence": 300})
    return m


def m30():
    mp = _map(60, 36, base=(3, 16), spawns=[(59, 2), (59, 33)], metal=[(8, 10), (8, 24)], essence=[(12, 17)])
    mp.deposit(52, 10, "M", 6)
    mp.deposit(52, 24, "M", 6)
    mp.line([(24, 0), (25, 12), (23, 24), (24, 35)], "~", 2)
    mp.line([(14, 17), (36, 17)], "=", 1, over={"~": "H"})
    mp.line([(14, 5), (36, 5)], "=", 1, over={"~": "H"})
    mp.line([(14, 30), (36, 30)], "=", 1, over={"~": "H"})
    m = Mission("La Ruche Originelle", "mars", mp, "destroy_base", waves=8, difficulty=1.35, interval=45.0)
    m.mission.update({"briefing": "Voici la source de tout. La Ruche Originelle construit, récolte et produit sans fin, "
                                  "protégée par trois pylônes. Détruis les pylônes, abats son gardien, puis éteins-la pour toujours.",
                      "waves_enabled": True})
    pyl = [m.struct("e_generator", c, name="Pylône %s" % n) for c, n in [((38, 4), "nord"), ((40, 17), "central"), ((38, 30), "sud")]]
    hive = _bot(m, (52, 16), "ruche", "titan", "Ruche Originelle", hp_mul=1.5, first_attack=300.0)
    for i, g in enumerate(pyl):
        m.ent("shield", (53 + i, 17), radius=8.0, link=g, name="Bouclier %d" % (i + 1))
    m.wave_plan = {"mode": "custom", "list": [
        wave("w1", "Garde", [("normal", 10), ("fast", 8)], delay=60.0),
        wave("w2", "Carapaces", [("shell", 5), ("spitter", 8)], delay=60.0, hp=1.2),
        wave("w3", "Nuée", [("swarmer", 20), ("flying", 8)], delay=60.0, hp=1.3),
        wave("gardien", "Le gardien", [("mothership", 1), ("boss", 1)], start="trigger", hp=1.4),
    ]}
    m.obj("o1", "Détruire les 3 pylônes", "destroy", what="targets", targets=pyl, count=0)
    m.obj("o2", "Abattre le gardien", "destroy", start="after", after=["o1"], what="boss", targets=[], count=0)
    m.obj("o3", "Éteindre la Ruche Originelle", "destroy", start="after", after=["o2"], what="bases", targets=[], count=0)
    m.obj("o4", "Finir en moins de 20 minutes", "destroy", kind="secondary", deadline=1200.0, what="bases", targets=[], count=0,
          desc="Bonus : 500 métal.", reward={"metal": 500, "essence": 0})
    m.trig("Ordres", {"type": "time", "seconds": 3.0},
           [msg("C'est la fin, commandant. Elle se défend comme un joueur : ne lui laisse pas le temps de grandir."),
            marker(pyl[0], "Pylône", 12.0), marker(pyl[1], "Pylône", 12.0), marker(pyl[2], "Pylône", 12.0)])
    m.trig("Pylônes", {"type": "objective_done", "objective": "o1"},
           [alert("Les boucliers tombent… le gardien se réveille !"), {"type": "wave_launch", "wave": "gardien"}])
    m.trig("Victoire proche", {"type": "objective_done", "objective": "o2"}, [msg("Le gardien est mort ! Finis-en !"), marker(hive, "Ruche", 15.0)])
    return m


MISSIONS = [m11, m12, m13, m14, m15, m16, m17, m18, m19, m20, m21, m22, m23, m24, m25, m26, m27, m28, m29, m30]
DRESS = {i: {"decos": 28, "rocks": 5} for i in range(11, 31)}
