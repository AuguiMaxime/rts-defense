extends SceneTree
## Joueur automatique simple (ouvriers, tourelles le long du chemin, soldats) pour estimer
## la difficulté des missions de défense. godot --headless --path . --script res://tests/bot_check.gd


func _init() -> void:
	for lvl in [1, 2, 3, 5, 9, 10, 13, 15, 18, 26]:
		var m := MapData.load_from("res://maps/campaign/mission_%02d.json" % lvl)
		var cfg: Dictionary = load("res://tests/campaign_check.gd").config_of(m)
		var w := GameWorld.new(MapLoader.from_layout(m.LAYOUT), cfg)
		var res := _play(w, 420.0)
		print("%02d %-24s %s" % [lvl, m.NAME, res])
		w.dispose()
	quit()


func _path_cells(w: GameWorld) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var base: Array[Vector2i] = []
	base.assign(w.grid.base_cells)
	for sp in w.grid.spawn_points:
		out.append_array(w.pathfinder.find_path_to_adjacent(sp, base))
	return out


func _play(w: GameWorld, secs: float) -> String:
	var path := _path_cells(w)
	var bc := Vector2(w.grid.base_cells[4])
	# Missions où il faut protéger autre chose que la base : on défend la route du convoi ou le labo.
	if not w.mission.route_cells.is_empty():
		path = w.mission.route_cells.duplicate()
		bc = Vector2(path[path.size() / 2])
	elif not w.mission.defend_ids.is_empty():
		# Tous les bâtiments à défendre : des tourelles autour de chacun, à tour de rôle.
		path.clear()
		for a in 16:
			for sid in w.mission.defend_ids:
				var o: Variant = w.site_by_id(sid)
				if o != null:
					var oc := GameWorld.obj_pos(o)
					path.append(Vector2i(oc + Vector2(cos(a * TAU / 16), sin(a * TAU / 16)) * 3.0))
		bc = Vector2(path[0])
	# Cases candidates : à côté du chemin, entre 3 et 14 cases de la base, les plus proches d'abord.
	var spots: Array[Vector2i] = []
	for c in path:
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, -2)]:
			var s: Vector2i = c + d
			var dist := Vector2(s).distance_to(bc)
			if (dist >= 2.0 and dist <= 14.0 or w.mission.defend_ids.size() > 1) and not spots.has(s):
				spots.append(s)
	if w.mission.defend_ids.size() <= 1:
		spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).distance_to(bc) < Vector2(b).distance_to(bc))
	var built := 0
	var kinds := ["gun", "gun", "cannon", "gun", "missile", "cannon", "gun", "flame"]
	if not w.mission.defend_ids.is_empty():
		kinds = ["missile", "gun", "missile", "gun", "cannon"]
	var t := 0.0
	while t < secs and w.state == GameWorld.State.PLAYING:
		for k in 120:
			w.tick(1.0 / 60.0)
		t += 2.0
		if w.workers.size() < 10 and w.can_train_worker() == "":
			w.train_worker()
		# Ouvriers inactifs : au gisement le plus proche (essence pour 1 sur 3).
		for wk in w.workers:
			if wk.job == Worker.Job.NONE:
				var want := GameGrid.Cell.ESSENCE if wk.id % 3 == 0 else GameGrid.Cell.METAL
				var best := Vector2i(-1, -1)
				var bd := INF
				for y in w.grid.height:
					for x in w.grid.width:
						if w.grid.get_cell(Vector2i(x, y)) == want:
							var d := wk.pos.distance_to(Vector2(x, y))
							if d < bd:
								bd = d
								best = Vector2i(x, y)
				if best.x >= 0:
					w.command_harvest([wk], best)
		var kind: String = kinds[built % kinds.size()]
		if w.metal >= int(Content.building(kind).metal) + 20 and w.essence >= int(Content.building(kind).essence) and not spots.is_empty():
			var s: BuildSite = null
			while s == null and not spots.is_empty():
				s = w.place(kind, spots.pop_front())
			if s != null:
				var free := w.workers.filter(func(x: Worker) -> bool: return x.job != Worker.Job.BUILD)
				w.command_build(free.slice(0, 2), s)
				built += 1
		else:
			for s in w.sites:
				if s.built and s.kind == "barracks" and w.metal > 220 and w.can_queue(s.id, "soldier") == "":
					w.queue_unit(s.id, "soldier")
	var st: String = {GameWorld.State.WON: "GAGNÉ", GameWorld.State.LOST: "PERDU"}.get(w.state, "en cours")
	return "%s à %d s · base %d/%d · vague %d · %d tourelles · %d soldats · %d ennemis" % [
			st, int(w.time), w.base_hp, w.max_base_hp, w.waves.wave, built, w.units.size(), w.enemies.size()]
