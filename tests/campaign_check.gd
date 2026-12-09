extends SceneTree
## Vérifie les missions de la campagne : validateur de l'éditeur + 3 minutes de simulation.
## godot --headless --path . --script res://tests/campaign_check.gd


static func config_of(m: MapData) -> Dictionary:
	var cfg := {"waves": m.waves, "difficulty": m.difficulty, "wave_interval": m.interval, "start_metal": Balance.START_METAL,
			"start_workers": Balance.START_WORKERS, "base_hp": Balance.BASE_HP, "mission": m.mission, "entities": m.entities,
			"scenario": m.scenario, "wave_plan": m.wave_plan, "factions": m.factions, "objectives": m.objectives}
	var p: Dictionary = m.mission.get("params", {})
	if p.has("essence"):
		cfg.start_essence = int(p.essence)
	return cfg


func _init() -> void:
	for i in range(1, Content.LEVELS.size() + 1):
		var path := "res://maps/campaign/mission_%02d.json" % i
		var m := MapData.load_from(path)
		var d := EditorDoc.from_map(m)
		var g := MapLoader.from_layout("\n".join(d.rows))
		var res := MissionValidator.run(d, g)
		print("== %02d %s" % [i, m.NAME])
		for it in res:
			print("   %s %s" % ["ERREUR" if it.lvl == "error" else "avert.", it.text])
		var w := GameWorld.new(g, config_of(m))
		for t in 60 * 180:
			w.tick(1.0 / 60.0)
			if w.state != GameWorld.State.PLAYING:
				break
		var objs: Array[String] = []
		for o in w.scenario.objectives:
			objs.append("%s=%s(%s)" % [o.def.id, o.state, o.text])
		print("   t=%d état=%s base=%d vague=%d ennemis=%d  %s" % [int(w.time), w.state, w.base_hp, w.waves.wave, w.enemies.size(), "  ".join(objs)])
		var fired: Array[String] = []
		for tr in w.scenario.triggers:
			fired.append("%s:%d" % [tr.def.name, tr.count])
		print("   déclencheurs " + ", ".join(fired))
	print("== Parcours de victoire (unités téléportées, ennemis effacés)")
	var fails := 0
	for i in range(1, Content.LEVELS.size() + 1):
		var r := _win_path(i)
		print("   %02d %s" % [i, r])
		if not r.begins_with("GAGNÉ"):
			fails += 1
	print("RESULTAT CAMPAGNE : %s" % ("OK" if fails == 0 else "%d echec(s)" % fails))
	quit()


var w: GameWorld


func _unit(at: Vector2, t := "soldier") -> Unit:
	var u := Unit.create(t, at)
	u.id = w._next_unit_id
	w._next_unit_id += 1
	w.units.append(u)
	return u


func _zone_pos(name: String) -> Vector2:
	for z in w.mission.zones:
		if z.name == name:
			return z.pos
	return Vector2(-99, -99)


func _ent_pos(eid: int) -> Vector2:
	var o: Variant = w.find_by_eid(eid)
	return GameWorld.obj_pos(o) if o != null else Vector2(-99, -99)


func _eid_named(m: MapData, name: String) -> int:
	for e: Dictionary in m.entities:
		if str(e.get("name", "")) == name:
			return int(e.id)
	return -1


func _kill(eid: int) -> void:
	var o: Variant = w.find_by_eid(eid)
	if o is Enemy:
		(o as Enemy).invulnerable = false
		(o as Enemy).shielded = false
		(o as Enemy).hp = 0


## Avance de `sec` secondes ; `wipe` efface les ennemis mobiles à chaque seconde.
func _run(sec: float, wipe := true) -> void:
	for t in int(sec * 60):
		w.tick(1.0 / 60.0)
		if wipe and t % 60 == 0:
			for e in w.enemies:
				if not e.is_structure() and not e.neutral:
					e.hp = 0
		if w.state != GameWorld.State.PLAYING:
			return


func _states() -> String:
	var out: Array[String] = []
	for o in w.scenario.objectives:
		out.append("%s=%s" % [o.def.id, o.state])
	return " ".join(out)


func _win_path(i: int) -> String:
	var m := MapData.load_from("res://maps/campaign/mission_%02d.json" % i)
	w = GameWorld.new(MapLoader.from_layout(m.LAYOUT), config_of(m))
	w.cheat_invincible = true
	match i:
		1:
			_run(600)
		2:
			_run(400)
		3:
			for zn in ["Pont nord", "Colline", "Pont sud"]:
				for k in 3:
					_unit(_zone_pos(zn) + Vector2(k * 0.3, 0))
			_run(60)
		4:
			var term := _eid_named(m, "Terminal de la prison")
			for k in 2:
				_unit(Vector2(w.mission.terminals[0].cell) + Vector2(0.5, 1.5))
			_run(12)
			for c in ["Cellule 1", "Cellule 2", "Cellule 3"]:
				var e := _eid_named(m, c)
				for p in w.mission.prisoners:
					if p.eid == e:
						_unit(Vector2(p.cell) + Vector2(1.2, 0.5))
			_run(3)
			var ex := _zone_pos("Zone d'évacuation")
			for u in w.units.duplicate():
				if not u.locked:
					u.pos = ex + Vector2(randf_range(-1, 1), randf_range(-1, 1))
			_run(3)
		5:
			_run(380)
		6:
			var vip := w.mission.vip
			_run(1)
			for zn in ["Lisière", "Pont", "Clairière"]:
				vip.pos = _zone_pos(zn)
				_run(2)
			vip.pos = _zone_pos("Navette")
			_run(3)
			var amb := w.scenario.triggers.filter(func(t: Dictionary) -> bool: return str(t.def.name).begins_with("Embuscade") and t.count == 1)
			if amb.size() != 3:
				return "embuscades : %s" % str(w.scenario.triggers.map(func(t: Dictionary) -> String: return "%s:%d" % [t.def.name, t.count]))
		7:
			_kill(_eid_named(m, "Générateur nord"))
			_kill(_eid_named(m, "Générateur sud"))
			_run(3)
			var hq: Enemy = w.find_by_eid(_eid_named(m, "Base ennemie"))
			if hq.shielded:
				return "bouclier encore actif après les générateurs"
			_kill(hq.eid)
			_run(3)
		8:
			_kill(_eid_named(m, "Ruche écarlate"))
			_run(3)
			_kill(_eid_named(m, "Ruche verte"))
			_run(3)
		9:
			for k in w.mission.pickups.slice(0, 3):
				_unit(Vector2(k.cell) + Vector2(0.5, 0.5))
				_run(1)
			_run(2)
			var pad := _zone_pos("Plateforme d'extraction")
			for k in 4:
				_unit(pad + Vector2(k * 0.3, 0))
			_run(3)
		10:
			for n in ["Pylône nord", "Pylône central", "Pylône sud"]:
				_kill(_eid_named(m, n))
			_run(30, false)
			var boss := w.enemies.filter(func(e: Enemy) -> bool: return e.is_boss())
			if boss.is_empty():
				return "pas de vaisseau-mère après les pylônes (%s)" % _states()
			for b: Enemy in boss:
				b.hp = 0
			_run(3)
			_kill(_eid_named(m, "Ruche-Mère"))
			_run(3)
		_:
			_auto_win()
	var st: String = {GameWorld.State.WON: "GAGNÉ", GameWorld.State.LOST: "PERDU"}.get(w.state, "EN COURS")
	return "%s t=%d %s %s" % [st, int(w.time), _states(), w.scenario.end_text]


func _zone(eid: int) -> Dictionary:
	for z in w.mission.zones:
		if int(z.eid) == eid:
			return z
	return {}


func _units_at(p: Vector2, n: int) -> void:
	for k in n:
		_unit(p + Vector2((k % 3) * 0.35 - 0.35, (k / 3) * 0.35))


## Parcours de victoire générique (missions 11 et plus) : remplit chaque objectif principal actif
## selon son type (unités téléportées, cibles détruites), puis laisse le temps passer.
func _auto_win() -> void:
	_run(2) # laisse les objectifs compter leurs cibles une première fois
	for loop in 60:
		if w.state != GameWorld.State.PLAYING:
			return
		for o in w.scenario.objectives:
			if o.state != "active" or o.def.get("kind", "main") != "main":
				continue
			var d: Dictionary = o.def
			match str(d.type):
				"destroy":
					match str(d.get("what", "targets")):
						"targets":
							for id in d.get("targets", []):
								_kill(int(id))
						"bases", "structures":
							for e in w.enemies:
								if e.is_structure() and (str(d.what) == "structures" or Balance.BASE_TYPES.has(e.type)):
									e.invulnerable = false
									e.shielded = false
									e.hp = 0
						"boss":
							for e in w.enemies:
								if e.is_boss():
									e.hp = 0
				"capture", "control":
					var zs: Array = d.get("zones", []).map(func(x: Variant) -> int: return int(x))
					for z in w.mission.zones:
						if (zs.is_empty() and z.role == "capture") or zs.has(int(z.eid)):
							if loop % 3 == 0:
								_units_at(z.pos, 3)
				"hold":
					if loop % 3 == 0:
						_units_at(_zone(int(d.zone)).get("pos", Vector2.ZERO), 3)
				"reach":
					if loop % 2 == 0:
						_units_at(_zone(int(d.zone)).get("pos", Vector2.ZERO), int(d.get("count", 1)))
				"route":
					var u := _unit(w.base_center() + Vector2(3, 0))
					for zid in d.get("zones", []):
						u.pos = _zone(int(zid)).get("pos", u.pos)
						_run(1)
				"interact":
					for id in d.get("targets", []):
						for t in w.mission.terminals + w.mission.prisoners:
							if int(t.eid) == int(id) and loop % 3 == 0:
								_units_at(Vector2(t.cell) + Vector2(0.5, 1.5), 2)
				"collect":
					for k in w.mission.pickups:
						if not k.taken:
							_unit(Vector2(k.cell) + Vector2(0.5, 0.5))
				"escort":
					var vip: Unit = w.mission.vip
					if vip != null:
						for z in w.mission.zones:
							if z.role == "trigger":
								vip.pos = z.pos
								_run(1)
						vip.pos = _zone(int(d.get("zone", -1))).get("pos", vip.pos)
				"convoys_destroyed":
					for e in w.enemies:
						if e.neutral and e.hp > 0:
							w._damage_enemy(e, 99999)
		_run(20)

