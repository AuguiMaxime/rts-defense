class_name BotAI
extends RefCounted
## Adversaire contrôlé par l'ordinateur en escarmouche (façon StarCraft).
##
## Le bot joue avec les mêmes règles qu'un joueur : ses ouvriers récoltent le métal des gisements
## proches de son QG, il construit casernes, usines et tourelles (un ouvrier doit rester sur le
## chantier), forme des unités, défend sa base et lance des attaques de plus en plus grosses.
## Ses unités et bâtiments sont des `Enemy` (camp ennemi) : les tourelles et unités du joueur les
## combattent comme n'importe quel ennemi. Le bot est battu quand son QG est détruit.
##
## Deux armées : « ruche » (aliens) et « human » (armée humaine miroir).
## Quatre niveaux : easy, medium, hard, titan.

const FACTIONS := {
	"human": {
		"name": "Humains", "hq": "b_hq", "worker": "h_worker",
		"roles": {"barracks": "b_barracks", "factory": "b_factory", "tower": "b_tower", "cannon": "b_cannon"},
		"produces": {"b_barracks": ["h_soldier", "h_grenadier", "h_sniper"], "b_factory": ["h_buggy", "h_tank", "h_thor"]},
	},
	"ruche": {
		"name": "La Ruche", "hq": "r_hive", "worker": "drone",
		"roles": {"barracks": "r_nest", "factory": "r_den", "tower": "r_spine", "cannon": "r_acid"},
		"produces": {"r_nest": ["z_ling", "z_roach", "z_hydra"], "r_den": ["z_lurker", "z_muta", "z_ultra", "z_brood"]},
	},
}
## Coût en métal et temps de production / construction (secondes).
const COST := {
	"h_worker": [50, 6.0], "drone": [50, 6.0],
	# Coûts de StarCraft II (minerais + gaz, le bot n'a que du métal), temps × 0,28.
	"h_soldier": [50, 5.0], "h_grenadier": [125, 6.0], "h_sniper": [130, 8.0], "h_buggy": [100, 6.0], "h_tank": [275, 9.0],
	"h_aa": [250, 9.0], "h_thor": [500, 12.0],
	"z_ling": [25, 3.0], "z_roach": [100, 5.3], "z_hydra": [150, 6.7], "z_lurker": [300, 5.0], "z_muta": [200, 6.7],
	"z_ultra": [475, 11.0], "z_brood": [550, 9.0],
	"barracks": [150, 18.0], "factory": [250, 25.0], "tower": [100, 12.0], "cannon": [150, 16.0],
}
## Ordre de construction (rôles), rejoué en boucle après la fin avec des tourelles en plus.
const BUILD_ORDER := ["barracks", "tower", "factory", "barracks", "cannon", "tower", "factory", "cannon", "tower", "barracks"]
## Styles de jeu : ordre de construction, ce qu'on construit ensuite en boucle, et réglages du niveau
## multipliés (attaque = taille de la première attaque, first_attack = heure de la première attaque).
const STYLES := {
	"normal": {"name": "Équilibré", "order": BUILD_ORDER, "after": ["tower", "cannon"],
			"first_attack": 1.0, "attack": 1.0, "build_cap": 0, "garrison": 0.0, "harass": false},
	"offensive": {"name": "Offensif", "order": ["barracks", "barracks", "factory", "tower", "barracks", "factory", "cannon", "barracks"],
			"after": ["barracks", "factory", "tower"], "first_attack": 0.6, "attack": 0.7, "build_cap": 1, "garrison": 0.0, "harass": true},
	"defensive": {"name": "Défensif", "order": ["tower", "barracks", "cannon", "tower", "factory", "cannon", "tower", "cannon", "barracks", "tower"],
			"after": ["tower", "cannon", "cannon"], "first_attack": 1.5, "attack": 1.4, "build_cap": 4, "garrison": 0.4, "harass": false},
}
const STYLE_ORDER := ["normal", "offensive", "defensive"]
## brain : niveau de réflexion (voir BotBrain). engage : rapport de forces minimum pour attaquer
## (0 = attaque sans réfléchir). retreat : repli si la force locale tombe sous ce rapport.
## raid_* : petites attaques régulières (taille, intervalle, début).
const LEVELS := {
	"easy": {"name": "Facile", "think": 3.0, "income": 0.6, "workers": 7, "first_attack": 480.0, "attack": 6, "growth": 2,
			"army_cap": 12, "build_cap": 4, "build_speed": 0.6, "start": 0, "hp": 0.9,
			"brain": 0, "engage": 0.0, "retreat": 0.0, "raid_size": 3, "raid_every": 110.0, "raid_from": 240.0},
	"medium": {"name": "Moyen", "think": 2.0, "income": 1.1, "workers": 13, "first_attack": 270.0, "attack": 8, "growth": 3,
			"army_cap": 30, "build_cap": 7, "build_speed": 0.95, "start": 100, "hp": 1.0,
			"brain": 1, "engage": 0.9, "retreat": 0.45, "raid_size": 4, "raid_every": 100.0, "raid_from": 200.0},
	"hard": {"name": "Difficile", "think": 1.2, "income": 1.1, "workers": 14, "first_attack": 220.0, "attack": 9, "growth": 4,
			"army_cap": 34, "build_cap": 9, "build_speed": 1.0, "start": 150, "hp": 1.1,
			"brain": 2, "engage": 1.15, "retreat": 0.65, "raid_size": 5, "raid_every": 80.0, "raid_from": 150.0},
	"titan": {"name": "Titanesque", "think": 0.8, "income": 1.5, "workers": 18, "first_attack": 160.0, "attack": 11, "growth": 5,
			"army_cap": 55, "build_cap": 13, "build_speed": 1.35, "start": 300, "hp": 1.2,
			"brain": 2, "engage": 1.05, "retreat": 0.6, "raid_size": 6, "raid_every": 70.0, "raid_from": 120.0},
}
## Unités humaines du bot : statistiques recopiées de l'armée du joueur (miroir parfait).
const HUMAN_MIRROR := {"h_soldier": "soldier", "h_grenadier": "grenadier", "h_sniper": "sniper", "h_buggy": "buggy",
		"h_tank": "tank", "h_aa": "aa_mech", "h_thor": "heavy_tank"}
const LEVEL_ORDER := ["easy", "medium", "hard", "titan"]

var id := 0
var faction := "ruche"
var level := "medium"
var lv: Dictionary
var style := "normal"
var st: Dictionary
var _harass_t := 0.0
var _raid_t := 0.0
var intel: BotBrain.Intel = null
var _attack_group: Array[Enemy] = []
var _threat_dirs: Array[Vector2] = []
var _extra_need := 0
var fd: Dictionary
var metal := 0
var hq: Enemy = null
var hq_cell := Vector2i.ZERO
var workers: Array[Enemy] = []
var army: Array[Enemy] = []
var structures: Array[Enemy] = []
var defeated := false
var time := 0.0
var _think := 0.0
var _order_i := 0
var _attacks := 0
var _attacking := false
var _attack_t := 0.0
var _worker_queue := 0.0 # temps restant pour l'ouvrier en cours de formation (0 = aucun)
var _deposits: Array[Vector2i] = []
var stats := {"workers": 0, "units": 0, "built": 0, "attacks": 0, "metal": 0}


static func create(w: GameWorld, bot_id: int, cell: Vector2i, faction_id: String, level_id: String, style_id := "normal") -> BotAI:
	var b := BotAI.new()
	b.id = bot_id
	b.faction = faction_id if FACTIONS.has(faction_id) else "ruche"
	b.level = level_id if LEVELS.has(level_id) else "medium"
	b.style = style_id if STYLES.has(style_id) else "normal"
	b.st = STYLES[b.style]
	b.lv = LEVELS[b.level].duplicate()
	b.lv.first_attack = float(b.lv.first_attack) * float(b.st.first_attack)
	b.lv.attack = maxi(3, roundi(float(b.lv.attack) * float(b.st.attack)))
	b.lv.build_cap = int(b.lv.build_cap) + int(b.st.build_cap)
	b.fd = FACTIONS[b.faction]
	b.metal = 200 + int(b.lv.start)
	b.hq_cell = cell
	b.hq = b._make_structure(w, str(b.fd.hq), cell, false)
	for c in w.grid.metal_deposits:
		if Vector2(c).distance_to(b.hq.pos) <= 12.0:
			b._deposits.append(c)
	for i in 4:
		b._spawn_worker(w)
	return b


func tick(w: GameWorld, delta: float) -> void:
	if defeated:
		return
	time += delta
	_prune()
	if hq == null or hq.hp <= 0:
		_collapse(w)
		return
	for e in workers:
		_tick_worker(w, e, delta)
	for s in structures:
		_tick_structure(w, s, delta)
	if _worker_queue > 0.0:
		_worker_queue -= delta * float(lv.build_speed)
		if _worker_queue <= 0.0:
			_worker_queue = 0.0
			_spawn_worker(w)
	_think -= delta
	if _think <= 0.0:
		_think = float(lv.think)
		_decide(w)


# --- Décisions ---------------------------------------------------------------------------------

func _decide(w: GameWorld) -> void:
	# 1. Économie : des ouvriers jusqu'au plafond du niveau.
	if _worker_queue <= 0.0 and workers.size() < int(lv.workers) and metal >= int(COST.drone[0]):
		metal -= int(COST.drone[0])
		_worker_queue = float(COST.drone[1])
	# 2. Construction : un chantier à la fois, selon l'ordre de construction.
	var building := structures.any(func(s: Enemy) -> bool: return s.build_left > 0.0)
	if not building and structures.size() < int(lv.build_cap) and workers.size() >= 4:
		var role := _next_role()
		if metal >= int(COST[role][0]):
			if _start_building(w, role):
				metal -= int(COST[role][0])
				_order_i += 1
	# 3. Production : chaque bâtiment terminé garde une unité en file, mais on met de côté le prix
	#    du prochain bâtiment (sinon l'armée mange tout le métal et la base ne grandit plus).
	var reserve := 0
	if structures.size() < int(lv.build_cap) and not building:
		reserve = int(COST[_next_role()][0])
	if army.size() < int(lv.army_cap):
		for s in structures:
			if s.build_left > 0.0 or not fd.produces.has(s.type) or not s.prod_queue.is_empty():
				continue
			var t := _choose_unit(fd.produces[s.type], s)
			if metal - reserve >= int(COST[t][0]):
				metal -= int(COST[t][0])
				s.prod_queue.append(t)
				s.prod_t = float(COST[t][1])
	# 4. Perception (moyen et plus).
	if int(lv.brain) >= 1:
		intel = BotBrain.observe(w, self, int(lv.brain) >= 2)
	# 5. Défense : des intrus près de la base attirent l'armée qui n'attaque pas ; si la menace est
	#    sérieuse, un bot réfléchi rappelle aussi les troupes parties à l'attaque.
	var threat := _threat(w)
	if threat != Vector2.INF:
		_note_threat(threat)
		var serious := int(lv.brain) >= 1 and BotBrain.local_enemy_strength(w, threat, 7.0) > BotBrain.group_strength(army) * 0.6
		for u in army:
			if u.mode != "attack_zone" or not _attacking or serious:
				_send(u, threat)
		if serious:
			_attacking = false
			_attack_group.clear()
		return
	var idle := army.filter(func(u: Enemy) -> bool: return u.mode == "guard" and u.pos.distance_to(hq.pos) < 16.0)
	# 6. Attaque en cours : repli si le combat est perdu d'avance, fin d'attaque sinon.
	if _attacking:
		_attack_group = _attack_group.filter(func(u: Enemy) -> bool: return u.hp > 0)
		var still := _attack_group.filter(func(u: Enemy) -> bool: return u.mode == "attack_zone")
		var c := BotBrain.centroid(_attack_group)
		var engaged := c != Vector2.INF and time - _attack_t > 8.0 and c.distance_to(_attack_group[0].goal_pos) < 10.0
		if float(lv.retreat) > 0.0 and engaged:
			var mine := BotBrain.group_strength(_attack_group)
			var theirs := BotBrain.local_enemy_strength(w, c, 7.0)
			if theirs > 0.0 and mine < theirs * float(lv.retreat):
				_retreat(w)
				return
		if time - _attack_t > 100.0 or still.size() < 2:
			_attacking = false # l'attaque est finie : les survivants continuent seuls
			for u in _attack_group:
				if u.mode == "attack_zone":
					u.mode = "aggressive"
					u.guard_pos = u.goal_pos
			_attack_group.clear()
		return
	# 7. Grosse attaque quand l'armée est prête… et (si le bot réfléchit) qu'il pense gagner.
	var need := int(lv.attack) + _attacks * int(lv.growth) + _extra_need
	var ready := time >= float(lv.first_attack) and idle.size() >= mini(need, int(lv.army_cap) - 2)
	if ready:
		var keep := int(idle.size() * float(st.garrison))
		var group := idle.slice(keep)
		var own := BotBrain.group_strength(group)
		var goal := BotBrain.pick_target(w, self, own, int(lv.brain) >= 2) if int(lv.brain) >= 1 else _attack_goal(w)
		var capped := army.size() >= int(lv.army_cap) - 2
		if float(lv.engage) <= 0.0 or capped or own >= _defense_at(w, goal) * float(lv.engage):
			_launch(w, group, _edge_goal(w, goal))
			return
	# 8. Petites attaques régulières (facile : sur la base ; plus malin : sur les ouvriers).
	var raids := int(lv.brain) == 0 or bool(st.harass) or int(lv.brain) >= 2
	if raids and time >= float(lv.raid_from) and time - _raid_t >= float(lv.raid_every) and idle.size() >= int(lv.raid_size) + 1:
		_raid_t = time
		var squad := _raid_squad(idle)
		var target := _attack_goal(w) if int(lv.brain) == 0 else _harass_goal(w)
		if int(lv.brain) >= 1 and BotBrain.local_enemy_strength(w, target, 6.0) > BotBrain.group_strength(squad) * 1.2:
			return # raid suicidaire : on attend
		for u in squad:
			_send(u, target)
		w._emit({"type": "bot_attack", "bot": id, "pos": target, "size": squad.size()})
		return
	# En attendant, l'armée se regroupe devant la base.
	var rally := _rally(w)
	for u in idle:
		if u.guard_pos.distance_to(rally) > 3.0:
			u.guard_pos = rally + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))


## Lance une grosse attaque avec ce groupe.
func _launch(w: GameWorld, group: Array, goal: Vector2) -> void:
	_attacking = true
	_attack_t = time
	_attacks += 1
	stats.attacks += 1
	_attack_group.assign(group)
	for u in group:
		_send(u, goal)
	w._emit({"type": "bot_attack", "bot": id, "pos": goal, "size": group.size()})


## Repli : tout le groupe rentre ; la prochaine attaque attendra une armée plus grosse.
func _retreat(w: GameWorld) -> void:
	var rally := _rally(w)
	for u in _attack_group:
		if u.hp > 0:
			u.mode = "guard"
			u.guard_pos = rally + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
			u.home = u.guard_pos
			u.path.clear()
			u.repath_timer = 0.0
	_attacking = false
	_attack_group.clear()
	_extra_need += 3
	stats.retreats = int(stats.get("retreats", 0)) + 1
	w._emit({"type": "bot_retreat", "bot": id, "pos": rally})


## Défense du joueur autour d'une cible (tourelles proches + unités qui peuvent venir aider).
func _defense_at(w: GameWorld, goal: Vector2) -> float:
	return BotBrain.local_enemy_strength(w, goal, 9.0)


## Raid : les unités les plus rapides (ou les premières venues si le bot ne réfléchit pas).
func _raid_squad(idle: Array) -> Array:
	var pool := idle.duplicate()
	if int(lv.brain) >= 1:
		pool.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.speed > b.speed)
	return pool.slice(0, int(lv.raid_size))


## Une case libre à côté du point visé (le centre d'un bâtiment est bloqué).
func _edge_goal(w: GameWorld, p: Vector2) -> Vector2:
	var c := Vector2i(p.floor())
	if w.pathfinder.is_free(c):
		return p
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cc := c + Vector2i(dx, dy)
				if cc.x >= 0 and cc.y >= 0 and cc.x < w.grid.width and cc.y < w.grid.height and w.pathfinder.is_free(cc):
					return Vector2(cc) + Vector2(0.5, 0.5)
	return p


## Production : facile = au hasard ; moyen = tirage pondéré par l'efficacité contre le joueur ;
## difficile = la meilleure option (avec un peu de variété).
func _choose_unit(opts: Array, s: Enemy) -> String:
	if int(lv.brain) == 0 or intel == null:
		return opts[(stats.units + s.id + randi() % 2) % opts.size()]
	var scores: Array[float] = []
	var total := 0.0
	var have := {}
	for u in army:
		have[u.type] = have.get(u.type, 0) + 1
	for t in opts:
		var sc := BotBrain.counter_score(t, intel)
		# Rentabilité (force par métal dépensé) et variété : on évite l'armée d'un seul type.
		var d: Dictionary = Balance.ENEMIES.get(t, {})
		sc *= 0.6 + sqrt(float(d.get("hp", 50)) * float(d.get("damage", 5)) / maxf(0.2, float(d.get("cooldown", 1.0)))) / float(COST[t][0]) * 0.8
		sc /= 1.0 + float(have.get(t, 0)) / maxf(1.0, float(army.size())) * 2.5
		# Les unités très chères attendent que l'économie suive.
		if int(COST[t][0]) > 300 and metal < int(COST[t][0]) and time < 300.0:
			sc *= 0.3
		scores.append(sc)
		total += sc * sc
	if int(lv.brain) >= 2 and randf() > 0.15:
		var bi := 0
		for i in scores.size():
			if scores[i] > scores[bi]:
				bi = i
		return opts[bi]
	var roll := randf() * total
	for i in scores.size():
		roll -= scores[i] * scores[i]
		if roll <= 0.0:
			return opts[i]
	return opts[opts.size() - 1]


func _note_threat(p: Vector2) -> void:
	_threat_dirs.append((p - hq.pos).normalized())
	if _threat_dirs.size() > 6:
		_threat_dirs.remove_at(0)


func _next_role() -> String:
	var order: Array = st.order
	if _order_i >= order.size():
		var after: Array = st.after
		return after[(_order_i - order.size()) % after.size()]
	return order[_order_i]


## Raid : le groupe d'ouvriers du joueur le plus proche (sinon sa base).
func _harass_goal(w: GameWorld) -> Vector2:
	var best := Vector2.INF
	for wk in w.workers:
		if wk.alive and (best == Vector2.INF or wk.pos.distance_to(hq.pos) < best.distance_to(hq.pos)):
			best = wk.pos
	return best if best != Vector2.INF else _attack_goal(w)


func _send(u: Enemy, goal: Vector2) -> void:
	u.mode = "attack_zone"
	u.goal_pos = goal
	u.path.clear()
	u.repath_timer = 0.0


## Cible d'attaque : une case libre au bord de la base d'un joueur (en 2v2, alterne entre les deux).
func _attack_goal(w: GameWorld) -> Vector2:
	var cells: Array[Vector2i] = []
	if w.hq_site != null and w.hq_site.alive and (_attacks + id) % 2 == 1:
		cells.assign(w.hq_site.cells())
	else:
		cells.assign(w.grid.base_cells)
	var around := w.pathfinder.free_cells_around(cells)
	var best := w.base_center()
	var bd := INF
	for c in around:
		var d := Vector2(c).distance_to(hq.pos)
		if d < bd:
			bd = d
			best = Vector2(c) + Vector2(0.5, 0.5)
	return best


func _rally(w: GameWorld) -> Vector2:
	var dir := (w.base_center() - hq.pos).normalized()
	var p := hq.pos + dir * 5.0
	return p.clamp(Vector2(1, 1), Vector2(w.grid.width - 2, w.grid.height - 2))


## Unité ou ouvrier du joueur trop près de la base du bot (sinon Vector2.INF).
func _threat(w: GameWorld) -> Vector2:
	for u in w.units:
		if u.alive and u.pos.distance_to(hq.pos) < 11.0:
			return u.pos
	for s in w.sites:
		if s.alive and s.center().distance_to(hq.pos) < 10.0:
			return s.center()
	return Vector2.INF


# --- Construction ------------------------------------------------------------------------------

func _start_building(w: GameWorld, role: String) -> bool:
	var kind: String = fd.roles[role]
	var size := int(Balance.ENEMY_STRUCTURES[kind].size)
	var cell := _find_spot(w, size, role in ["tower", "cannon"])
	if cell.x < 0:
		return false
	var s := _make_structure(w, kind, cell, true)
	s.build_total = float(COST[role][1])
	s.build_left = s.build_total
	s.hp = maxi(1, int(s.max_hp * 0.1))
	stats.built += 1
	var builder := _closest_worker(s.pos)
	if builder != null:
		builder.job = "build"
		builder.job_site = s
	return true


## Case libre autour du QG (les tourelles vers le joueur), avec un couloir libre autour.
func _find_spot(w: GameWorld, size: int, front: bool) -> Vector2i:
	var toward := (w.base_center() - hq.pos).normalized()
	if int(lv.brain) >= 1 and not _threat_dirs.is_empty():
		# Les défenses vont du côté d'où le joueur est déjà venu.
		var acc := Vector2.ZERO
		for d in _threat_dirs:
			acc += d
		if acc.length() > 0.1:
			toward = (toward + acc.normalized() * 2.0).normalized()
	var best := Vector2i(-1, -1)
	var best_score := -INF
	for r in range(4, 11):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := hq_cell + Vector2i(dx, dy)
				if not _area_free(w, c, size):
					continue
				var center := Vector2(c) + Vector2(size, size) * 0.5
				var off := (center - hq.pos).normalized()
				var score := -float(r) * 0.6 + (off.dot(toward) * 4.0 if front else -absf(off.dot(toward)) * 1.5)
				score += randf() * 0.8
				if score > best_score:
					best_score = score
					best = c
		if best.x >= 0 and r >= 6:
			break
	return best


func _area_free(w: GameWorld, c: Vector2i, size: int) -> bool:
	# Le bâtiment + une case de marge tout autour, pour ne jamais fermer un passage.
	for dy in range(-1, size + 1):
		for dx in range(-1, size + 1):
			var cc := c + Vector2i(dx, dy)
			if cc.x < 0 or cc.y < 0 or cc.x >= w.grid.width or cc.y >= w.grid.height:
				return false
			if not w.pathfinder.is_free(cc) or w.is_deposit(cc) or w.is_base_cell(cc):
				return false
	for e in w.enemies:
		if e.hp > 0 and not e.is_structure() and e.bot_id < 0 and Rect2(Vector2(c), Vector2(size, size)).grow(0.5).has_point(e.pos):
			return false
	return true


func _make_structure(w: GameWorld, kind: String, cell: Vector2i, _under_construction: bool) -> Enemy:
	var e := Enemy.create(kind, Vector2(cell), float(lv.hp))
	var sz := int(Balance.ENEMY_STRUCTURES[kind].size)
	e.pos = Vector2(cell) + Vector2(sz, sz) * 0.5
	e.guard_pos = e.pos
	e.home = e.pos
	e.id = w._next_enemy_id
	w._next_enemy_id += 1
	e.bot_id = id
	w.enemies.append(e)
	for cc in w._structure_cells(e):
		w.pathfinder.set_solid(cc, true)
	w._flow_dirty = true
	structures.append(e)
	return e


func _tick_structure(w: GameWorld, s: Enemy, delta: float) -> void:
	if s.build_left > 0.0:
		var builder_here := workers.any(func(x: Enemy) -> bool:
			return x.job == "build" and x.job_site == s and _touches(x, s))
		if builder_here:
			var k := delta * float(lv.build_speed)
			s.build_left = maxf(0.0, s.build_left - k)
			s.hp = mini(s.max_hp, s.hp + ceili(s.max_hp * 0.9 * k / s.build_total))
			if s.build_left <= 0.0:
				w._emit({"type": "bot_built", "bot": id, "pos": s.pos, "kind": s.type})
				for x in workers:
					if x.job_site == s:
						x.job = ""
						x.job_site = null
		elif not workers.any(func(x: Enemy) -> bool: return x.job_site == s):
			var b := _closest_worker(s.pos)
			if b != null:
				b.job = "build"
				b.job_site = s
		return
	if s.prod_queue.is_empty():
		return
	s.prod_t -= delta * float(lv.build_speed)
	if s.prod_t > 0.0:
		return
	var t: String = s.prod_queue.pop_front()
	var spots := w.pathfinder.free_cells_around(w._structure_cells(s))
	if spots.is_empty():
		return
	var u := w.spawn_enemy(t, spots[randi() % spots.size()], float(lv.hp))
	if HUMAN_MIRROR.has(t):
		_mirror_stats(u, Content.UNITS[HUMAN_MIRROR[t]])
	u.bot_id = id
	u.mode = "guard"
	u.guard_pos = _rally(w) + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
	u.home = u.guard_pos
	army.append(u)
	stats.units += 1


func _mirror_stats(u: Enemy, d: Dictionary) -> void:
	u.max_hp = roundi(float(d.hp) * float(lv.hp))
	u.hp = u.max_hp
	u.speed = float(d.speed)
	u.damage = int(d.damage)
	u.attack_range = float(d.range)
	u.cooldown = float(d.delay)
	u.armor = int(d.armor)
	u.tags = d.get("tags", ["light", "bio"])
	u.bonus = d.get("bonus", {})


# --- Ouvriers ----------------------------------------------------------------------------------

func _spawn_worker(w: GameWorld) -> void:
	var spots := w.pathfinder.free_cells_around(w._structure_cells(hq))
	if spots.is_empty():
		return
	var e := w.spawn_enemy(str(fd.worker), spots[randi() % spots.size()], float(lv.hp))
	e.bot_id = id
	e.mode = "bot" # piloté entièrement par le bot
	e.job = "harvest"
	workers.append(e)
	stats.workers += 1


func _closest_worker(p: Vector2) -> Enemy:
	var best: Enemy = null
	for x in workers:
		if x.job == "build":
			continue
		if best == null or x.pos.distance_to(p) < best.pos.distance_to(p):
			best = x
	return best


func _tick_worker(w: GameWorld, e: Enemy, delta: float) -> void:
	e.repath_timer -= delta
	if e.job == "build":
		if e.job_site == null or e.job_site.hp <= 0 or e.job_site.build_left <= 0.0:
			e.job = "harvest"
			e.job_site = null
		elif not _touches(e, e.job_site):
			_walk(w, e, _beside(w, e, e.job_site), delta)
		return
	e.job = "harvest"
	if e.carry > 0:
		# Retour au QG pour déposer.
		if _touches(e, hq):
			var gain := int(round(e.carry * float(lv.income)))
			metal += gain
			stats.metal += gain
			e.carry = 0
		else:
			_walk(w, e, _beside(w, e, hq), delta)
		return
	if e.job_cell.x < 0 or not w.is_deposit(e.job_cell):
		e.job_cell = _pick_deposit(w, e)
		e.work_t = 0.0
		if e.job_cell.x < 0:
			return
	var dp := Vector2(e.job_cell) + Vector2(0.5, 0.5)
	if not Rect2(Vector2(e.job_cell), Vector2.ONE).grow(0.75).has_point(e.pos):
		_walk(w, e, dp, delta)
		return
	e.work_t += delta
	if e.work_t >= Balance.HARVEST_TIME:
		e.work_t = 0.0
		var left := int(w.deposit_left.get(e.job_cell, 0))
		var take := mini(Balance.CARRY_CAPACITY, left)
		e.carry = take
		w.deposit_left[e.job_cell] = left - take
		if left - take <= 0:
			w._deplete(e.job_cell)


## Case libre au bord d'un bâtiment, la plus proche de l'ouvrier (le centre d'un bâtiment est
## bloqué : on ne peut pas y tracer de chemin).
func _beside(w: GameWorld, e: Enemy, s: Enemy) -> Vector2:
	var best := s.pos
	var bd := INF
	for c in w.pathfinder.free_cells_around(w._structure_cells(s)):
		var p := Vector2(c) + Vector2(0.5, 0.5)
		var d := p.distance_to(e.pos)
		if d < bd:
			bd = d
			best = p
	return best


## L'ouvrier est collé au bâtiment (y compris en diagonale d'un coin).
func _touches(e: Enemy, s: Enemy) -> bool:
	var half := Vector2(s.size, s.size) * 0.5
	return Rect2(s.pos - half, half * 2.0).grow(1.05).has_point(e.pos)


## Marche vers un point ; si le chemin est vide (déjà à côté d'une case bloquée), on avance tout droit.
func _walk(w: GameWorld, e: Enemy, goal: Vector2, delta: float) -> void:
	var before := e.pos
	w._enemy_walk(e, goal, delta)
	if e.pos == before and e.path.is_empty():
		var d := goal - e.pos
		if d.length() > 0.05:
			var step := (d.normalized() * e.speed * delta).limit_length(d.length())
			var nxt := e.pos + step
			if w.pathfinder.is_free(Vector2i(nxt.floor())):
				e.facing = d.normalized()
				e.pos = nxt


## Gisement de métal le moins occupé, près du QG.
func _pick_deposit(w: GameWorld, e: Enemy) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := INF
	for c in _deposits:
		if not w.is_deposit(c) or w.pathfinder.free_cells_around([c]).is_empty():
			continue # épuisé, ou enfermé au milieu du gisement : inaccessible
		var n_load := workers.filter(func(x: Enemy) -> bool: return x.job_cell == c).size()
		var score := Vector2(c).distance_to(e.pos) + n_load * 3.0
		if score < best_score:
			best_score = score
			best = c
	if best.x < 0:
		# Plus rien près de la base : on étend la zone de récolte.
		for c in w.grid.metal_deposits:
			if Vector2(c).distance_to(hq.pos) <= 22.0 and not _deposits.has(c):
				_deposits.append(c)
		if not _deposits.is_empty() and _deposits.any(func(c: Vector2i) -> bool: return w.is_deposit(c)):
			return _pick_deposit(w, e)
	return best


# --- Fin ---------------------------------------------------------------------------------------

func _prune() -> void:
	workers = workers.filter(func(x: Enemy) -> bool: return x.hp > 0)
	army = army.filter(func(x: Enemy) -> bool: return x.hp > 0)
	structures = structures.filter(func(x: Enemy) -> bool: return x.hp > 0)


## QG détruit : le bot abandonne, ses bâtiments s'effondrent et ses unités se dispersent.
func _collapse(w: GameWorld) -> void:
	defeated = true
	for e in structures + workers:
		if e.hp > 0:
			e.hp = 0
			w._emit({"type": "death", "pos": e.pos, "big": e.is_structure(), "boss": false})
	for u in army:
		u.mode = "aggressive"
	w._emit({"type": "bot_defeated", "bot": id, "pos": hq.pos if hq != null else Vector2.ZERO})
	structures.clear()
	workers.clear()


func dispose() -> void:
	hq = null
	for e in workers:
		e.job_site = null
	workers.clear()
	army.clear()
	structures.clear()


static func level_name(level_id: String) -> String:
	return str(LEVELS.get(level_id, LEVELS.medium).name)


static func style_name(style_id: String) -> String:
	return str(STYLES.get(style_id, STYLES.normal).name)


static func faction_name(faction_id: String) -> String:
	return str(FACTIONS.get(faction_id, FACTIONS.ruche).name)
