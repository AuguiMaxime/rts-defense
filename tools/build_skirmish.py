#!/usr/bin/env python3
"""Génère les cartes d'escarmouche (maps/campaign/skirmish_*.json) : joueur(s) contre bot(s).

Chaque carte contient la base du joueur (B), la base du joueur 2 en coop (b, cartes 2v2),
et un objet « bot_start » par adversaire (team 1, team 2 en 2v2). On peut ensuite les ouvrir
et les retoucher dans l'éditeur de missions (type de mission « Escarmouche »).
Lancer : python3 tools/build_skirmish.py
"""
import json
import os

from build_campaign import Map, Mission, dress, ROOT

OUT = os.path.join(ROOT, "maps", "campaign")  # même dossier que la campagne : déjà inclus dans l'export Android


def base_block(m, x, y, ch="B"):
    """Base 3x3 du joueur avec ses gisements de départ."""
    m.map.base(x, y, ch)


def mines(m, x, y, n=6, essence=False):
    m.map.deposit(x, y, "M", n)
    if essence:
        m.map.deposit(x, y + 3, "E", 2)


def bot(m, x, y, team=1):
    # QG du bot (3x3) posé à partir de la case (x, y), plus ses gisements.
    m.ent("bot_start", (x, y), team=team, name="QG du bot %d" % team)


def s01():
    """Plaine centrale : deux bases face à face, un passage central et deux contournements."""
    mp = Map(50, 30)
    m = Mission("Plaine de Kharon", "grass", mp, mtype="skirmish", waves=0)
    base_block(m, 4, 13)
    mines(m, 2, 8, 6, essence=True)
    mines(m, 2, 19, 6)
    bot(m, 43, 13)
    mines(m, 45, 8, 6, essence=True)
    mines(m, 45, 19, 6)
    # Rochers au centre : trois couloirs.
    mp.rect(22, 6, 27, 10, "#")
    mp.rect(22, 19, 27, 23, "#")
    mines(m, 24, 14, 4)
    mines(m, 12, 2, 4)
    mines(m, 36, 25, 4)
    m.mission["briefing"] = "Un adversaire s'installe de l'autre côté de la plaine. Développe ton économie et rase son QG."
    return m


def s02():
    """Canyon : une rivière coupe la carte, deux ponts seulement."""
    mp = Map(46, 34)
    m = Mission("Canyon rouge", "mars", mp, mtype="skirmish", waves=0)
    base_block(m, 5, 5)
    mines(m, 2, 10, 6, essence=True)
    mines(m, 10, 2, 4)
    bot(m, 38, 26)
    mines(m, 42, 20, 6, essence=True)
    mines(m, 33, 31, 4)
    for y in range(mp.h):
        x = 22 + (1 if y % 8 < 4 else 0)
        mp.put(x, y, "~")
        mp.put(x + 1, y, "~")
    for y in (8, 9, 24, 25):
        for x in range(21, 26):
            if mp.get(x, y) == "~":
                mp.put(x, y, ".")
    mines(m, 14, 26, 4)
    mines(m, 30, 5, 4)
    m.mission["briefing"] = "La rivière ne se traverse que par deux ponts. Tiens-les et l'ennemi devra passer sous tes canons."
    return m


def s03():
    """Plateaux : bases dans les coins, beaucoup de rochers, des richesses au centre."""
    mp = Map(52, 36)
    m = Mission("Plateaux de cendre", "dirt", mp, mtype="skirmish", waves=0)
    base_block(m, 4, 28)
    mines(m, 2, 23, 6, essence=True)
    mines(m, 10, 32, 4)
    bot(m, 45, 4)
    mines(m, 47, 9, 6, essence=True)
    mines(m, 39, 1, 4)
    mp.rect(14, 12, 18, 16, "#")
    mp.rect(33, 19, 37, 23, "#")
    mp.rect(20, 26, 24, 29, "#")
    mp.rect(28, 6, 32, 9, "#")
    mines(m, 24, 16, 6, essence=True)
    m.mission["briefing"] = "Le centre regorge de métal et d'essence. Celui qui le contrôle gagnera la course."
    return m


def s04():
    """2v2 : deux joueurs à gauche (B et b), deux bots à droite."""
    mp = Map(58, 40)
    m = Mission("Front double (2v2)", "grass", mp, mtype="skirmish", waves=0)
    base_block(m, 4, 7)
    mines(m, 2, 2, 6, essence=True)
    base_block(m, 4, 29, "b")
    mines(m, 2, 35, 6, essence=True)
    bot(m, 51, 7, team=1)
    mines(m, 53, 2, 6, essence=True)
    bot(m, 51, 29, team=2)
    mines(m, 53, 35, 6, essence=True)
    mp.rect(26, 15, 31, 24, "#")
    mines(m, 20, 18, 4)
    mines(m, 36, 18, 4)
    mines(m, 28, 3, 4)
    mines(m, 28, 34, 4)
    m.mission["briefing"] = "En coop, chaque joueur tient sa base. Seul, la seconde base reste vide et tu affrontes un bot."
    m.mission["params"] = {"armies": "separate"}
    return m


def s05():
    """Encerclement : le joueur à l'ouest, jusqu'à 3 bots répartis à l'est (1 contre 1, 2 ou 3)."""
    mp = Map(60, 40)
    m = Mission("Encerclement", "mars", mp, mtype="skirmish", waves=0)
    base_block(m, 5, 18)
    mines(m, 2, 12, 6, essence=True)
    mines(m, 2, 25, 6)
    mines(m, 12, 30, 4)
    bot(m, 52, 18, team=1)
    mines(m, 56, 12, 6, essence=True)
    bot(m, 46, 4, team=2)
    mines(m, 52, 2, 6)
    bot(m, 46, 32, team=3)
    mines(m, 52, 35, 6)
    mp.rect(24, 8, 28, 13, "#")
    mp.rect(24, 26, 28, 31, "#")
    mp.rect(34, 17, 37, 22, "#")
    mines(m, 30, 19, 4, essence=True)
    mines(m, 18, 6, 4)
    mines(m, 18, 33, 4)
    m.mission["briefing"] = "Jusqu'à trois adversaires t'encerclent depuis l'est. Ils sont alliés entre eux : tiens bon."
    return m


def s06():
    """Le triangle : le joueur au sud, trois bots au nord, à l'est et à l'ouest."""
    mp = Map(56, 44)
    m = Mission("Le triangle", "grass", mp, mtype="skirmish", waves=0)
    base_block(m, 26, 37)
    mines(m, 20, 40, 6, essence=True)
    mines(m, 33, 40, 6)
    bot(m, 26, 3, team=1)
    mines(m, 20, 1, 6, essence=True)
    mines(m, 33, 1, 4)
    bot(m, 4, 20, team=2)
    mines(m, 1, 14, 6)
    bot(m, 48, 20, team=3)
    mines(m, 53, 14, 6)
    mp.rect(14, 28, 18, 32, "#")
    mp.rect(37, 28, 41, 32, "#")
    mp.rect(25, 18, 30, 22, "#")
    mines(m, 16, 22, 4, essence=True)
    mines(m, 38, 22, 4)
    m.mission["briefing"] = "Trois camps te regardent depuis le nord. Choisis bien ta première cible."
    return m


MAPS = [s01, s02, s03, s04, s05, s06]


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, build in enumerate(MAPS, 1):
        m = build()
        dress(m, 5000 + i, decos=30, rocks=8)
        d = m.to_dict()
        rows = d["layout"]
        assert all(len(r) == len(rows[0]) for r in rows), m.name
        path = os.path.join(OUT, "skirmish_%02d.json" % i)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent="\t")
        print("skirmish_%02d.json  %-22s %dx%d" % (i, m.name, len(rows[0]), len(rows)))


if __name__ == "__main__":
    main()
