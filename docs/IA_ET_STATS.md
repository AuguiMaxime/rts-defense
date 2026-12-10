# IA des bots et statistiques des unités

## Statistiques inspirées de StarCraft II

Les unités suivent les rapports de StarCraft II (Legacy of the Void), mis à l'échelle du jeu :

| Règle | Conversion |
|---|---|
| PV | SC2 × 1,33 |
| Dégâts (et bonus) | SC2 × 1,15 |
| Cadence de tir | identique |
| Portée, vitesse | SC2 × 0,7 |
| Coût | minerais → métal, gaz → essence |
| Temps de formation | SC2 × 0,28 |

Attributs : léger, blindé, biologique, mécanique, massif. Une attaque avec « +12 contre blindés »
ajoute 12 dégâts aux cibles blindées (avant l'armure).

| Unité du jeu | Modèle SC2 | Rôle |
|---|---|---|
| Soldat | Marine | polyvalent, sol et air |
| Grenadier | Marauder | anti-blindés |
| Buggy | Hellion | rapide, brûle les unités légères en groupe |
| Char | Siege Tank | anti-blindés, mode siège portée 9 |
| Mastodonte | Thor | énorme résistance |
| Mécha AA | Cyclone | anti-aérien |
| Sniper | (propre au jeu) | longue portée, anti-légers |

La Ruche des bots : z_ling (Zergling), z_roach (Roach), z_hydra (Hydralisk), z_lurker (Lurker),
z_muta (Mutalisk), z_ultra (Ultralisk), z_brood (Brood Lord). L'armée humaine des bots recopie
exactement les statistiques du joueur. Les aliens des vagues de la campagne gardent leurs
statistiques, avec des attributs (léger / blindé) pour que les bonus comptent.

Tourelles : mitrailleuse +3 contre légers, canon +15 contre blindés, tour sniper +25 contre blindés.

## Cerveau des bots (scripts/sim/bot_brain.gd)

| Niveau | Ce qu'il fait |
|---|---|
| Facile | se développe lentement, quelques défenses, petites attaques régulières sans réfléchir |
| Moyen | observe ce que ses unités croisent, adapte en partie sa production, n'attaque que s'il pense gagner, se replie quand le combat tourne mal |
| Difficile | voit toute l'armée du joueur, produit les contres (bonus, rentabilité, variété), vise le point le plus rentable et le moins défendu (ouvriers, bâtiments isolés), concentre le feu, se replie tôt, pose ses tourelles du côté d'où vient le joueur |
| Titanesque | cerveau du difficile + économie et armée bien plus grosses |

Force d'un groupe (loi de Lanchester) : racine de (PV totaux × dégâts par seconde totaux).

Banc d'essai : `tests/skirmish_duel.gd` fait jouer un joueur automatique « correct » contre chaque niveau.
