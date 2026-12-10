class_name Content
extends RefCounted
## Catalogue du jeu : tourelles, bâtiments, technos, augments, skins, niveaux.
## Tout ce qui se règle sans toucher aux mécaniques est ici ou dans Balance.

## Outils de développement (éditeur, toutes les missions ouvertes). Coupés automatiquement dans
## la version Google Play : son preset d'export ajoute la fonctionnalité « play ».
static var DEV_TOOLS := not OS.has_feature("play")

## targets : "ground", "air" ou "both". splash : rayon de dégâts de zone en cases.
## unlock : "default" ou "gold" (à acheter dans la boutique).
const TOWERS := {
	"gun": {
		"name": "Mitrailleuse", "desc": "Tir rapide, touche le sol et l'air.",
		"metal": 75, "essence": 0, "range": 4.0, "damage": 12, "delay": 0.5,
		"targets": "both", "splash": 0.0, "hp": 200, "unlock": "default", "bonus": {"light": 3},
	},
	"cannon": {
		"name": "Canon lourd", "desc": "Gros dégâts de zone, perce l'armure. Sol uniquement.",
		"metal": 100, "essence": 20, "range": 4.5, "damage": 45, "delay": 1.6,
		"targets": "ground", "splash": 0.9, "hp": 260, "unlock": "default", "bonus": {"armored": 15},
	},
	"missile": {
		"name": "Anti-air", "desc": "Missiles longue portée contre les volants.",
		"metal": 80, "essence": 15, "range": 6.5, "damage": 34, "delay": 0.9,
		"targets": "air", "splash": 0.0, "hp": 180, "unlock": "default",
	},
	"laser": {
		"name": "Laser", "desc": "Rayon continu, courte portée. Sol et air.",
		"metal": 90, "essence": 30, "range": 3.2, "damage": 4, "delay": 0.1,
		"targets": "both", "splash": 0.0, "hp": 180, "unlock": "gold", "price_gold": 300,
	},
	"flame": {
		"name": "Lance-flammes", "desc": "Cône de feu à courte portée : brûle tous les ennemis au sol devant lui.",
		"metal": 90, "essence": 20, "range": 2.6, "damage": 7, "delay": 0.2,
		"targets": "ground", "splash": 0.0, "hp": 260, "unlock": "default", "effect": "cone",
	},
	"sniper_tower": {
		"name": "Tour sniper", "desc": "Portée immense, un tir dévastateur toutes les 3 s.",
		"metal": 110, "essence": 30, "range": 9.0, "damage": 95, "delay": 2.8,
		"targets": "both", "splash": 0.0, "hp": 160, "unlock": "default", "bonus": {"armored": 25},
	},
	"tesla": {
		"name": "Tour électrique", "desc": "Arc électrique qui rebondit sur 4 ennemis proches.",
		"metal": 100, "essence": 25, "range": 4.0, "damage": 20, "delay": 1.1,
		"targets": "both", "splash": 0.0, "hp": 200, "unlock": "default", "effect": "chain", "chain": 4, "chain_range": 2.2,
	},
	"cryo": {
		"name": "Tour cryo", "desc": "Gèle une zone : -50 % de vitesse pendant 2 s.",
		"metal": 85, "essence": 20, "range": 4.0, "damage": 5, "delay": 0.9,
		"targets": "both", "splash": 1.1, "hp": 200, "unlock": "default", "effect": "slow", "slow": 0.5, "slow_time": 2.0,
	},
	"stun": {
		"name": "Tour à impulsion", "desc": "Onde de choc qui étourdit les ennemis 1 s (0,5 s pour un boss).",
		"metal": 120, "essence": 40, "range": 3.5, "damage": 12, "delay": 3.5,
		"targets": "both", "splash": 1.5, "hp": 220, "unlock": "default", "effect": "stun", "stun": 1.0,
	},
}

const TOWER_ORDER: Array[String] = ["gun", "cannon", "missile", "laser", "flame", "sniper_tower", "tesla", "cryo", "stun"]
const BUILDING_ORDER: Array[String] = ["house", "barracks", "factory", "forge", "research", "lab"]

const HOUSE := {"name": "Habitat", "desc": "+10 de population max.", "metal": 60, "essence": 0, "hp": 150, "pop": 10, "size": 1, "build": 6.0}
const BASE_POP := 10

## Bâtiments de production (2x2 cases). produces = unités formées.
const PRODUCTION := {
	"barracks": {
		"name": "Caserne", "desc": "Forme l'infanterie : soldat, guerrier, grenadier, sniper, médic.",
		"metal": 150, "essence": 0, "hp": 500, "size": 2, "build": 14.0,
		"produces": ["soldier", "warrior", "grenadier", "sniper", "medic"],
	},
	"factory": {
		"name": "Usine", "desc": "Fabrique les unités mécaniques : buggy, char, mécha anti-air, mastodonte.",
		"metal": 200, "essence": 60, "hp": 650, "size": 2, "build": 18.0,
		"produces": ["buggy", "tank", "aa_mech", "heavy_tank"],
	},
	"hq": {
		"name": "Base du joueur 2", "desc": "Deuxième base (coop) : forme des ouvriers, reçoit les ressources.",
		"metal": 0, "essence": 0, "hp": 1000, "size": 3, "build": 1.0,
		"produces": ["worker"],
	},
	"forge": {
		"name": "Forge", "desc": "Recherche des améliorations pour l'infanterie de la caserne.",
		"metal": 125, "essence": 0, "hp": 450, "size": 2, "build": 14.0,
		"produces": [], "researches": ["inf_weapons", "inf_armor", "inf_health"],
	},
	"research": {
		"name": "Centre de recherche", "desc": "Recherche des améliorations pour les unités de l'usine.",
		"metal": 150, "essence": 50, "hp": 450, "size": 2, "build": 16.0,
		"produces": [], "researches": ["mech_weapons", "mech_armor", "mech_engines"],
	},
	"lab": {
		"name": "Labo", "desc": "Recherche des améliorations pour toutes les tourelles.",
		"metal": 150, "essence": 75, "hp": 400, "size": 2, "build": 16.0,
		"produces": [], "researches": ["tw_damage", "tw_range", "tw_rate"],
	},
}

## Recherches : 3 niveaux, coût et durée par niveau.
const RESEARCH := {
	"inf_weapons": {"name": "Armes d'infanterie", "short": "ARMES", "desc": "+15 % de dégâts de l'infanterie par niveau", "icon": "#⚔"},
	"inf_armor": {"name": "Armure d'infanterie", "short": "ARMURE", "desc": "+1 d'armure à l'infanterie par niveau", "icon": "#⛨"},
	"inf_health": {"name": "Combinaisons renforcées", "short": "SANTÉ", "desc": "+10 % de PV max à l'infanterie par niveau", "icon": "#✚"},
	"mech_weapons": {"name": "Canons de véhicules", "short": "CANONS", "desc": "+15 % de dégâts des véhicules par niveau", "icon": "#⚔"},
	"mech_armor": {"name": "Blindage de véhicules", "short": "BLINDAGE", "desc": "+2 d'armure aux véhicules par niveau", "icon": "#⛨"},
	"mech_engines": {"name": "Moteurs", "short": "MOTEURS", "desc": "+10 % de vitesse des véhicules par niveau", "icon": "#»"},
	"tw_damage": {"name": "Munitions avancées", "short": "MUNITIONS", "desc": "+10 % de dégâts des tourelles par niveau", "icon": "#✹"},
	"tw_range": {"name": "Optiques", "short": "PORTÉE", "desc": "+0,3 case de portée des tourelles par niveau", "icon": "#◎"},
	"tw_rate": {"name": "Servomoteurs", "short": "CADENCE", "desc": "-8 % de temps entre deux tirs par niveau", "icon": "#≋"},
}
const RESEARCH_MAX := 3
const RESEARCH_METAL: Array[int] = [100, 175, 250]
const RESEARCH_ESSENCE: Array[int] = [50, 100, 150]
const RESEARCH_TIME: Array[float] = [25.0, 35.0, 45.0]
const BUILD_ORDER: Array[String] = TOWER_ORDER + BUILDING_ORDER

## Ce que forme la base.
const BASE_PRODUCES: Array[String] = ["worker"] # les soldats sortent uniquement de la caserne

## Unités du joueur. time = secondes de formation ; pop = place occupée ;
## targets : "ground", "air", "both" ("none" = ne combat pas) ; splash = rayon de zone en cases.
## ability : pouvoir activable (id dans ABILITIES) ; passive : effet permanent.
const UNITS := {
	"worker": {"name": "Ouvrier", "desc": "Récolte et construit.", "metal": 50, "essence": 0, "time": 4.0, "pop": 1},
	# Statistiques inspirées de StarCraft II (Legacy of the Void), ramenées à l'échelle du jeu :
	# PV × 1,33 · dégâts × 1,15 · cadence identique · portée et vitesse × 0,7 · coût minerais → métal,
	# gaz → essence · temps × 0,28. tags = attributs ; bonus = dégâts en plus contre un attribut.
	"soldier": {
		"name": "Soldat", "desc": "Infanterie polyvalente (Marine), sol et air. Efficace en nombre.", "metal": 50, "essence": 0, "time": 5.0, "pop": 1,
		"hp": 60, "speed": 2.2, "damage": 7, "range": 3.5, "delay": 0.61, "armor": 0, "targets": "both", "splash": 0.0,
		"ability": "stim", "tags": ["light", "bio"],
	},
	"warrior": {
		"name": "Guerrier", "desc": "Fantassin de corps à corps, solide et pas cher. Sol uniquement.", "metal": 50, "essence": 0, "time": 5.0, "pop": 1,
		"hp": 100, "speed": 2.4, "damage": 10, "range": 0.9, "delay": 0.7, "armor": 1, "targets": "ground", "splash": 0.0,
		"ability": "charge", "melee": true, "tags": ["light", "bio"],
	},
	"grenadier": {
		"name": "Grenadier", "desc": "Lance-grenades lourd (Marauder) : double dégâts contre les blindés. Sol uniquement.", "metal": 100, "essence": 25, "time": 6.0, "pop": 2,
		"hp": 166, "speed": 2.2, "damage": 12, "range": 4.2, "delay": 1.07, "armor": 1, "targets": "ground", "splash": 0.0,
		"ability": "bastion", "tags": ["armored", "bio"], "bonus": {"armored": 12},
	},
	"sniper": {
		"name": "Sniper", "desc": "Très longue portée, gros dégâts contre les unités légères. Passif : son premier tir sur une cible est critique (x3).", "metal": 90, "essence": 40, "time": 8.0, "pop": 1,
		"hp": 45, "speed": 2.0, "damage": 30, "range": 6.5, "delay": 1.8, "armor": 0, "targets": "both", "splash": 0.0,
		"passive": "first_crit", "tags": ["light", "bio"], "bonus": {"light": 15},
	},
	"medic": {
		"name": "Médic", "desc": "Soigne en continu les unités proches (10 PV/s).", "metal": 60, "essence": 20, "time": 6.0, "pop": 1,
		"hp": 55, "speed": 2.2, "damage": 0, "range": 3.0, "delay": 1.0, "armor": 0, "targets": "none", "splash": 0.0,
		"heal": 10.0, "ability": "nanoheal", "tags": ["light", "bio"],
	},
	"buggy": {
		"name": "Buggy", "desc": "Véhicule très rapide (Hellion) : lance-flammes qui grille les unités légères en groupe. Sol uniquement.", "metal": 100, "essence": 0, "time": 6.0, "pop": 2,
		"hp": 120, "speed": 4.2, "damage": 9, "range": 3.5, "delay": 1.79, "armor": 0, "targets": "ground", "splash": 0.8,
		"ability": "nitro", "tags": ["light", "mech"], "bonus": {"light": 7},
	},
	"tank": {
		"name": "Char", "desc": "Blindé (Siege Tank), efficace contre les blindés. Mode siège : immobile, portée 9 et obus dévastateurs. Sol uniquement.", "metal": 150, "essence": 125, "time": 9.0, "pop": 3,
		"hp": 233, "speed": 2.2, "damage": 17, "range": 4.9, "delay": 0.74, "armor": 1, "targets": "ground", "splash": 0.0,
		"ability": "siege", "tags": ["armored", "mech"], "bonus": {"armored": 12},
		"siege": {"damage": 46, "bonus": {"armored": 35}, "range": 9.1, "delay": 2.14, "splash": 1.0},
	},
	"aa_mech": {
		"name": "Mécha AA", "desc": "Marcheur anti-aérien (Cyclone), rafales de missiles rapides.", "metal": 150, "essence": 100, "time": 9.0, "pop": 3,
		"hp": 160, "speed": 3.3, "damage": 21, "range": 4.2, "delay": 0.71, "armor": 1, "targets": "air", "splash": 0.0,
		"ability": "salvo", "tags": ["armored", "mech"],
	},
	"commander": {
		"name": "Commandant", "desc": "Unité à escorter. Sa perte fait échouer la mission.", "metal": 0, "essence": 0, "time": 1.0, "pop": 0,
		"hp": 260, "speed": 2.0, "damage": 14, "range": 3.5, "delay": 0.8, "armor": 2, "targets": "both", "splash": 0.0,
	},
	"escort_truck": {
		"name": "Convoi allié", "desc": "Véhicule allié à protéger jusqu'au bout de son trajet.", "metal": 0, "essence": 0, "time": 1.0, "pop": 0,
		"hp": 600, "speed": 0.9, "damage": 0, "range": 0.0, "delay": 1.0, "armor": 3, "targets": "none", "splash": 0.0,
	},
	"heavy_tank": {
		"name": "Mastodonte", "desc": "Colosse mécanique (Thor) : énorme résistance, double canon dévastateur. Mode siège. Sol uniquement.", "metal": 300, "essence": 200, "time": 12.0, "pop": 4,
		"hp": 532, "speed": 1.8, "damage": 69, "range": 4.9, "delay": 0.91, "armor": 1, "targets": "ground", "splash": 0.0,
		"ability": "siege", "tags": ["armored", "mech", "massive"],
		"siege": {"damage": 90, "bonus": {"armored": 20}, "range": 8.0, "delay": 2.0, "splash": 1.0},
	},
}

## Pouvoirs des unités. cd = recharge (s), dur = durée (s). toggle = bascule (mode siège).
const ABILITIES := {
	"stim": {"name": "Stimulant", "short": "STIM", "desc": "+25 % de dégâts et de vitesse pendant 5 s", "cd": 30.0, "dur": 5.0},
	"charge": {"name": "Charge", "short": "CHARGE", "desc": "+60 % de vitesse pendant 4 s", "cd": 20.0, "dur": 4.0},
	"bastion": {"name": "Bastion", "short": "BASTION", "desc": "+4 armure et +50 % de PV max pendant 5 s", "cd": 30.0, "dur": 5.0},
	"nanoheal": {"name": "Nanosoin", "short": "NANOSOIN", "desc": "Soigne 60 PV aux unités dans un rayon de 3 cases", "cd": 25.0, "dur": 0.0, "amount": 60, "radius": 3.0},
	"siege": {"name": "Mode siège", "short": "SIÈGE", "desc": "Immobile mais portée 9 et +40 % de dégâts", "cd": 2.0, "dur": 0.0, "toggle": true},
	"nitro": {"name": "Nitro", "short": "NITRO", "desc": "+80 % de vitesse pendant 4 s", "cd": 20.0, "dur": 4.0},
	"salvo": {"name": "Salve", "short": "SALVE", "desc": "Cadence de tir doublée pendant 5 s", "cd": 30.0, "dur": 5.0},
}
const SIEGE_RANGE := 9.0

const ORBITAL := {"name": "Frappe orbitale", "damage": 140, "radius": 2.0, "cooldown": 40.0}

## Arbre de technos (crédits). value = bonus par niveau.
const TECH: Array[Dictionary] = [
	{"id": "hull", "name": "Coque renforcée", "desc": "+15 % de PV pour la base", "costs": [60, 140, 260], "value": 0.15},
	{"id": "ammo", "name": "Munitions perforantes", "desc": "+10 % de dégâts des tourelles", "costs": [80, 180, 320], "value": 0.10},
	{"id": "logistics", "name": "Logistique", "desc": "+10 % de vitesse et +1 de charge des ouvriers", "costs": [70, 160, 300], "value": 0.10},
	{"id": "reserves", "name": "Réserves", "desc": "+50 de métal au départ", "costs": [50, 120, 220], "value": 50},
	{"id": "orbital", "name": "Frappe orbitale", "desc": "Débloque le pouvoir de base : rayon depuis l'orbite", "costs": [250], "value": 1},
]

## Augments : bonus à usage unique, consommés au lancement d'une partie (crédits).
const AUGMENTS: Array[Dictionary] = [
	{"id": "starter_kit", "name": "Kit de démarrage", "desc": "+150 de métal au début de la prochaine partie", "cost": 40},
	{"id": "extra_workers", "name": "Équipe de renfort", "desc": "+2 ouvriers au début de la prochaine partie", "cost": 60},
	{"id": "shield", "name": "Bouclier de base", "desc": "+300 PV de base pour la prochaine partie", "cost": 75},
]

## Skins de tourelles (or) : purement cosmétiques.
const SKINS: Array[Dictionary] = [
	{"id": "skin_classic", "name": "Classique", "tint": Color(1, 1, 1), "price_gold": 0},
	{"id": "skin_cobalt", "name": "Cobalt", "tint": Color(0.55, 0.80, 1.0), "price_gold": 120},
	{"id": "skin_magma", "name": "Magma", "tint": Color(1.0, 0.62, 0.45), "price_gold": 120},
	{"id": "skin_spectre", "name": "Spectre", "tint": Color(0.85, 0.65, 1.0), "price_gold": 200},
]

## Packs d'or (achat réel, à brancher sur le Play Store plus tard).
const GOLD_PACKS: Array[Dictionary] = [
	{"gold": 100, "price": "0,99 €"},
	{"gold": 550, "price": "4,99 €"},
	{"gold": 1200, "price": "9,99 €"},
]
const AD_REWARD_GOLD := 25

## Missions du jour : 3 tirées au hasard chaque jour. stat = compteur de partie (GameWorld.stats).
const MISSIONS: Array[Dictionary] = [
	{"id": "kills", "text": "Détruis %d ennemis", "stat": "kills", "goal": 150, "reward": 40},
	{"id": "kills_big", "text": "Détruis %d ennemis", "stat": "kills", "goal": 400, "reward": 90},
	{"id": "towers", "text": "Construis %d tourelles", "stat": "towers_built", "goal": 15, "reward": 40},
	{"id": "upgrades", "text": "Améliore %d tourelles", "stat": "upgrades", "goal": 5, "reward": 45},
	{"id": "workers", "text": "Forme %d ouvriers", "stat": "workers_trained", "goal": 10, "reward": 35},
	{"id": "waves", "text": "Survis à %d vagues", "stat": "waves", "goal": 20, "reward": 50},
	{"id": "boss", "text": "Détruis %d boss", "stat": "boss_kills", "goal": 2, "reward": 70},
	{"id": "win", "text": "Gagne %d partie(s)", "stat": "wins", "goal": 1, "reward": 60},
	{"id": "houses", "text": "Construis %d habitats", "stat": "houses_built", "goal": 4, "reward": 35},
	{"id": "metal", "text": "Récolte %d métal", "stat": "metal_harvested", "goal": 1500, "reward": 45},
]
const DAILY_LOGIN_GOLD := 10

## Actes de la campagne (titre affiché au-dessus des missions).
const ACTS := {1: "ACTE 1 · ALERTE ROUGE", 2: "ACTE 2 · CONTRE-OFFENSIVE", 3: "ACTE 3 · LE CŒUR DE LA RUCHE"}
const LEVELS: Array[Dictionary] = [
	{"id": 1, "act": 1, "map": "res://maps/campaign/mission_01.json", "waves": 8, "difficulty": 0.9, "interval": 34.0},
	{"id": 2, "act": 1, "map": "res://maps/campaign/mission_02.json", "waves": 9, "difficulty": 0.9, "interval": 32.0},
	{"id": 3, "act": 1, "map": "res://maps/campaign/mission_03.json", "waves": 12, "difficulty": 1.0, "interval": 36.0},
	{"id": 4, "act": 1, "map": "res://maps/campaign/mission_04.json", "waves": 6, "difficulty": 1.0, "interval": 40.0},
	{"id": 5, "act": 1, "map": "res://maps/campaign/mission_05.json", "waves": 40, "difficulty": 1.1, "interval": 24.0},
	{"id": 6, "act": 1, "map": "res://maps/campaign/mission_06.json", "waves": 10, "difficulty": 1.0, "interval": 40.0},
	{"id": 7, "act": 1, "map": "res://maps/campaign/mission_07.json", "waves": 10, "difficulty": 1.0, "interval": 40.0},
	{"id": 8, "act": 1, "map": "res://maps/campaign/mission_08.json", "waves": 10, "difficulty": 1.0, "interval": 40.0},
	{"id": 9, "act": 1, "map": "res://maps/campaign/mission_09.json", "waves": 30, "difficulty": 0.95, "interval": 32.0},
	{"id": 10, "act": 1, "map": "res://maps/campaign/mission_10.json", "waves": 8, "difficulty": 1.2, "interval": 45.0},
	{"id": 11, "act": 2, "map": "res://maps/campaign/mission_11.json", "waves": 0, "difficulty": 1.0, "interval": 30.0},
	{"id": 12, "act": 2, "map": "res://maps/campaign/mission_12.json", "waves": 10, "difficulty": 1.05, "interval": 34.0},
	{"id": 13, "act": 2, "map": "res://maps/campaign/mission_13.json", "waves": 12, "difficulty": 1.05, "interval": 32.0},
	{"id": 14, "act": 2, "map": "res://maps/campaign/mission_14.json", "waves": 10, "difficulty": 1.05, "interval": 40.0},
	{"id": 15, "act": 2, "map": "res://maps/campaign/mission_15.json", "waves": 40, "difficulty": 1.1, "interval": 26.0},
	{"id": 16, "act": 2, "map": "res://maps/campaign/mission_16.json", "waves": 8, "difficulty": 1.0, "interval": 40.0},
	{"id": 17, "act": 2, "map": "res://maps/campaign/mission_17.json", "waves": 0, "difficulty": 1.0, "interval": 30.0},
	{"id": 18, "act": 2, "map": "res://maps/campaign/mission_18.json", "waves": 12, "difficulty": 1.1, "interval": 30.0},
	{"id": 19, "act": 2, "map": "res://maps/campaign/mission_19.json", "waves": 6, "difficulty": 1.0, "interval": 50.0},
	{"id": 20, "act": 2, "map": "res://maps/campaign/mission_20.json", "waves": 0, "difficulty": 1.15, "interval": 30.0},
	{"id": 21, "act": 3, "map": "res://maps/campaign/mission_21.json", "waves": 10, "difficulty": 1.15, "interval": 32.0},
	{"id": 22, "act": 3, "map": "res://maps/campaign/mission_22.json", "waves": 12, "difficulty": 1.15, "interval": 30.0},
	{"id": 23, "act": 3, "map": "res://maps/campaign/mission_23.json", "waves": 10, "difficulty": 1.1, "interval": 34.0},
	{"id": 24, "act": 3, "map": "res://maps/campaign/mission_24.json", "waves": 8, "difficulty": 1.15, "interval": 45.0},
	{"id": 25, "act": 3, "map": "res://maps/campaign/mission_25.json", "waves": 0, "difficulty": 1.2, "interval": 30.0},
	{"id": 26, "act": 3, "map": "res://maps/campaign/mission_26.json", "waves": 15, "difficulty": 1.25, "interval": 28.0},
	{"id": 27, "act": 3, "map": "res://maps/campaign/mission_27.json", "waves": 10, "difficulty": 1.2, "interval": 40.0},
	{"id": 28, "act": 3, "map": "res://maps/campaign/mission_28.json", "waves": 12, "difficulty": 1.2, "interval": 34.0},
	{"id": 29, "act": 3, "map": "res://maps/campaign/mission_29.json", "waves": 0, "difficulty": 1.25, "interval": 30.0},
	{"id": 30, "act": 3, "map": "res://maps/campaign/mission_30.json", "waves": 8, "difficulty": 1.35, "interval": 45.0},
]


static func level(id: int) -> Dictionary:
	for l in LEVELS:
		if l.id == id:
			return l
	return LEVELS[0]


static func tech(id: String) -> Dictionary:
	for t in TECH:
		if t.id == id:
			return t
	return {}


static func skin(id: String) -> Dictionary:
	for s in SKINS:
		if s.id == id:
			return s
	return SKINS[0]


## Fiche d'un bâtiment : tourelle, "house", "barracks" ou "factory".
static func building(kind: String) -> Dictionary:
	if kind == "house":
		return HOUSE
	if PRODUCTION.has(kind):
		return PRODUCTION[kind]
	return TOWERS[kind]


static func is_tower(kind: String) -> bool:
	return TOWERS.has(kind)
