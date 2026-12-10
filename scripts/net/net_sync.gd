class_name NetSync
extends RefCounted
## Photo de l'état du jeu envoyée par l'hôte, et application de cette photo côté client.
## Formats compacts (tableaux) pour limiter la taille des paquets.

const ENEMY_TYPES: Array[String] = ["normal", "fast", "armored", "flying", "boss",
		"swarmer", "spitter", "brute", "shell", "siege", "mothership", "train", "truck", "boat",
		"e_tower_gun", "e_tower_cannon", "e_tower_missile", "e_tower_laser", "e_siege_tank", "e_bunker", "e_barracks", "e_hq", "e_generator",
		# Escarmouche (ajouts en fin de liste : les indices précédents ne bougent pas)
		"drone", "h_worker", "h_soldier", "h_grenadier", "h_buggy", "h_tank", "h_aa",
		"b_hq", "b_barracks", "b_factory", "b_tower", "b_cannon", "r_hive", "r_nest", "r_den", "r_spine", "r_acid",
		"h_sniper", "h_thor", "z_ling", "z_roach", "z_hydra", "z_lurker", "z_muta", "z_ultra", "z_brood"]

static func _prod(p: Producer) -> Array:
	if p == null:
		return []
	return [p.queue.duplicate(), p.progress, p.rally.x, p.rally.y]


static func _apply_prod(p: Producer, a: Array) -> void:
	p.queue.assign(a[0])
	p.progress = a[1]
	p.rally = Vector2i(a[2], a[3])


static func snapshot(w: GameWorld) -> Dictionary:
	var workers := []
	for x in w.workers:
		workers.append([x.id, x.pos.x, x.pos.y, x.facing.x, x.facing.y, x.state, x.job, x.carry_type, x.carry_amount, x.hp, x.auto_repair, x.deposit_type])
	var units := []
	for u in w.units:
		if u.alive:
			units.append([u.id, u.type, u.pos.x, u.pos.y, u.facing.x, u.facing.y, u.aim_angle, u.hp, u.max_hp, u.order, u.sieged, u.buff_time, u.ability_cd,
					u.locked, u.ai, u.vip, u.faction])
	var enemies := []
	for e in w.enemies:
		if e.hp > 0:
			enemies.append([e.id, ENEMY_TYPES.find(e.type), e.pos.x, e.pos.y, e.facing.x, e.facing.y, e.hp, e.max_hp,
					e.visual_offset.x, e.visual_offset.y, e.slow_timer, e.stun_timer, e.faction, e.build_left, e.build_total, e.aim_angle,
					e.target_kind != Enemy.Target.NONE])
	var sites := []
	for s in w.sites:
		sites.append([s.id, s.kind, s.cell.x, s.cell.y, s.built, s.work_done, s.work_needed,
				s.hp, s.max_hp, s.level, s.aim_angle, s.beam_target.id if s.beam_target != null else -1, _prod(s.producer), s.owner])
	return {
		"r": [w.metal, w.essence, w.base_hp, w.max_base_hp, w.pop_cap, 0, w.kills, w.state, w.orbital_cooldown],
		"v": [w.waves.wave, w.waves.total, w.waves.infinite, w.waves.timer, w.waves.interval, w.waves.span, w.waves.left, w.waves.can_skip()],
		"w": workers,
		"u": units,
		"dl": w.deposit_left,
		"up": w.upgrades,
		"ms": [w.mission.zones.map(func(z: Dictionary) -> Array: return [z.progress, z.captured]), w.mission.convoys.map(func(c: Dictionary) -> Array: return [c.uid, c.i, c.state, c.at]), w.time, w.mission.inter_state()],
		"sc": w.scenario.net_state() if w.scenario != null else [],
		"ob": w.objectives.map(func(o: Dictionary) -> Array: return [o.state, o.destroyed]),
		"dp": w.depleted,
		"bp": _prod(w.base_producer),
		"e": enemies,
		"s": sites,
		"ev": w.take_net_events(),
		"st": w.stats,
	}


static func apply(w: GameWorld, snap: Dictionary) -> void:
	var r: Array = snap.r
	w.metal = r[0]
	w.essence = r[1]
	w.base_hp = r[2]
	w.max_base_hp = r[3]
	w.pop_cap = r[4]
	w.kills = r[6]
	w.state = r[7]
	w.orbital_cooldown = r[8]
	var v: Array = snap.v
	w.waves.wave = v[0]
	w.waves.total = v[1]
	w.waves.infinite = v[2]
	w.waves.timer = v[3]
	w.waves.interval = v[4]
	if v.size() > 7:
		w.waves.span = v[5]
		w.waves.left = v[6]
		w.waves.net_skip = 1 if v[7] else 0

	# Ouvriers
	var by_id := {}
	for x in w.workers:
		by_id[x.id] = x
	var workers: Array[Worker] = []
	for a in snap.w:
		var x: Worker = by_id.get(int(a[0]))
		var target := Vector2(a[1], a[2])
		if x == null:
			x = Worker.new()
			x.id = a[0]
			x.pos = target
		x.net_target = target
		x.facing = Vector2(a[3], a[4])
		x.state = a[5]
		x.job = a[6]
		x.carry_type = a[7]
		if a.size() > 11:
			x.deposit_type = a[11]
		x.carry_amount = a[8]
		x.hp = a[9]
		x.auto_repair = a[10]
		workers.append(x)
	for old in w.workers:
		if not workers.has(old):
			old.alive = false
	w.workers = workers

	if snap.has("sc") and not snap.sc.is_empty() and w.scenario != null:
		w.scenario.apply_net_state(snap.sc)
	if snap.has("ms"):
		var zs: Array = snap.ms[0]
		for i in mini(zs.size(), w.mission.zones.size()):
			w.mission.zones[i].progress = zs[i][0]
			w.mission.zones[i].captured = zs[i][1]
		var cvs: Array[Dictionary] = []
		for c: Array in snap.ms[1]:
			cvs.append({"uid": c[0], "i": c[1], "state": c[2], "at": c[3], "pause": 0.0})
		w.mission.convoys = cvs
		if snap.ms.size() > 3:
			w.mission.apply_inter_state(snap.ms[3])
		w.time = snap.ms[2]
	if snap.has("up") and snap.up != w.upgrades:
		w.upgrades = snap.up
		Research.levels = w.upgrades
		Research.version += 1
	if snap.has("ob"):
		var ob: Array = snap.ob
		for i in mini(ob.size(), w.objectives.size()):
			w.objectives[i].state = ob[i][0]
			w.objectives[i].destroyed = ob[i][1]
	if snap.has("dl"):
		w.deposit_left = snap.dl
		var dp: Array = snap.dp
		for i in range(w.depleted.size(), dp.size()):
			w._deplete(dp[i])
	if snap.has("bp"):
		_apply_prod(w.base_producer, snap.bp)

	# Unités de combat
	by_id.clear()
	for u in w.units:
		by_id[u.id] = u
	var units: Array[Unit] = []
	for a in snap.get("u", []):
		var u: Unit = by_id.get(int(a[0]))
		var target := Vector2(a[2], a[3])
		if u == null:
			u = Unit.create(a[1], target)
			u.id = a[0]
		u.net_target = target
		u.facing = Vector2(a[4], a[5])
		u.aim_angle = a[6]
		u.hp = a[7]
		u.max_hp = a[8]
		u.order = a[9]
		u.sieged = a[10]
		u.buff_time = a[11]
		u.ability_cd = a[12]
		if a.size() > 15:
			u.locked = a[13]
			u.ai = a[14]
			u.vip = a[15]
		if a.size() > 16:
			u.faction = a[16]
		units.append(u)
	for old in w.units:
		if not units.has(old):
			old.alive = false
	w.units = units

	# Ennemis
	by_id.clear()
	for e in w.enemies:
		by_id[e.id] = e
	var enemies: Array[Enemy] = []
	for a in snap.e:
		var e: Enemy = by_id.get(int(a[0]))
		var target := Vector2(a[2], a[3])
		if e == null:
			e = Enemy.create(ENEMY_TYPES[a[1]], target, 1.0)
			e.id = a[0]
		e.net_target = target
		e.facing = Vector2(a[4], a[5])
		e.hp = a[6]
		e.max_hp = a[7]
		e.visual_offset = Vector2(a[8], a[9])
		e.slow_timer = a[10]
		e.stun_timer = a[11]
		if a.size() > 12:
			e.faction = a[12]
		if a.size() > 16:
			e.build_left = a[13]
			e.build_total = a[14]
			e.aim_angle = a[15]
		enemies.append(e)
	w.enemies = enemies

	# Bâtiments (et cases bloquées, pour que le client puisse vérifier ses placements)
	var site_by_id := {}
	for s in w.sites:
		site_by_id[s.id] = s
	var enemy_by_id := {}
	for e in enemies:
		enemy_by_id[e.id] = e
	var sites: Array[BuildSite] = []
	for a in snap.s:
		var s: BuildSite = site_by_id.get(int(a[0]))
		if s == null:
			s = BuildSite.new(a[1])
			s.id = a[0]
			s.cell = Vector2i(a[2], a[3])
			for c in s.cells():
				w.pathfinder.set_solid(c, true)
		s.built = a[4]
		s.work_done = a[5]
		s.work_needed = a[6]
		s.hp = a[7]
		s.max_hp = a[8]
		s.level = a[9]
		s.aim_angle = a[10]
		s.beam_target = enemy_by_id.get(int(a[11]))
		if a.size() > 13:
			s.owner = str(a[13])
		var pa: Array = a[12]
		if not pa.is_empty():
			if s.producer == null:
				s.producer = Producer.new()
			_apply_prod(s.producer, pa)
		sites.append(s)
	for old in w.sites:
		if not sites.has(old):
			old.alive = false
			for c in old.cells():
				w.pathfinder.set_solid(c, false)
	w.sites = sites

	for ev in snap.ev:
		w.events.append(ev)
	if snap.has("st"):
		w.stats = snap.st


## Rapproche en douceur les positions affichées des positions reçues (client).
static func interpolate(w: GameWorld, delta: float) -> void:
	var k := minf(1.0, delta * 12.0)
	for x in w.workers:
		if x.net_target != Vector2.INF:
			x.pos = x.pos.lerp(x.net_target, k)
	for e in w.enemies:
		if e.net_target != Vector2.INF:
			e.pos = e.pos.lerp(e.net_target, k)
	for u in w.units:
		if u.net_target != Vector2.INF:
			u.pos = u.pos.lerp(u.net_target, k)
