class_name ScenarioBlocks
extends RefCounted
## Blocs de scénario réutilisables : un ou plusieurs déclencheurs (et les variables qu'ils
## utilisent) enregistrés une fois, puis insérés dans n'importe quelle mission.
## Stockés dans user://editor/blocks.json ; quelques blocs prêts à l'emploi sont fournis.
## À l'insertion, les identifiants sont renumérotés et les références à des objets, zones,
## objectifs ou vagues qui n'existent pas dans la mission sont vidées (à refaire).

const PATH := "user://editor/blocks.json"

const OBJ_TYPES := ["obj", "obj_enemy", "obj_player", "zone"]
const LIST_TYPES := ["objs", "zones"]


static func builtin() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# 1. Renforts réguliers
	var t1 := ScenarioDefs.new_trigger("t1")
	t1.name = "Renforts toutes les 2 min"
	t1.once = false
	t1.event = {"type": "every", "seconds": 120.0}
	t1.actions = [{"type": "notify", "text": "Renforts arrivés"}, ScenarioDefs.new_item(ScenarioDefs.ACTIONS, "spawn")]
	out.append({"name": "Renforts réguliers", "desc": "Fait apparaître des unités toutes les 2 minutes (choisis le point et les unités).", "builtin": true,
			"triggers": [t1], "variables": []})
	# 2. Compte à rebours de défaite
	var a := ScenarioDefs.new_trigger("t1")
	a.name = "Chrono de défaite"
	a.event = {"type": "start"}
	a.actions = [{"type": "timer_start", "timer": "limite", "seconds": 300.0, "label": "Temps restant", "show": true}]
	var b := ScenarioDefs.new_trigger("t2")
	b.name = "Temps écoulé"
	b.event = {"type": "timer_end", "timer": "limite"}
	b.actions = [{"type": "defeat", "text": "Temps écoulé !"}]
	out.append({"name": "Limite de temps", "desc": "Chrono de 5 min affiché dès le début ; à zéro, défaite.", "builtin": true,
			"triggers": [a, b], "variables": []})
	# 3. Compteur d'éliminations
	var c := ScenarioDefs.new_trigger("t1")
	c.name = "Compter les éliminations"
	c.once = false
	c.event = {"type": "killed", "who": "enemy", "obj": -1}
	c.actions = [{"type": "var_add", "var": "tues", "value": 1}]
	var d := ScenarioDefs.new_trigger("t2")
	d.name = "Palier de 50 éliminations"
	d.event = {"type": "var_changed", "var": "tues"}
	d.cond = {"op": "and", "items": [{"type": "var", "var": "tues", "cmp": ">=", "value": 50}]}
	d.actions = [{"type": "message", "speaker": "QG", "text": "50 ennemis éliminés, beau travail !", "seconds": 5.0}]
	out.append({"name": "Compteur d'éliminations", "desc": "Variable « tues » +1 à chaque ennemi détruit, message à 50.", "builtin": true,
			"triggers": [c, d], "variables": [{"name": "tues", "type": "int", "value": 0}]})
	# 4. Alerte base attaquée
	var e := ScenarioDefs.new_trigger("t1")
	e.name = "Alerte : bâtiment perdu"
	e.once = false
	e.event = {"type": "building_destroyed", "obj": -1}
	e.actions = [{"type": "alert", "text": "Un bâtiment a été détruit !"}]
	out.append({"name": "Alerte bâtiment perdu", "desc": "Bandeau d'alerte chaque fois qu'un bâtiment du joueur tombe.", "builtin": true,
			"triggers": [e], "variables": []})
	return out


static func user_blocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(PATH):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Array:
		for b: Variant in data:
			if b is Dictionary and b.has("triggers"):
				out.append(b)
	return out


static func all() -> Array[Dictionary]:
	return user_blocks() + builtin()


static func _write(list: Array[Dictionary]) -> bool:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(list, "\t"))
	return true


## Enregistre les déclencheurs choisis (et les variables qu'ils utilisent) sous un nom.
## Un bloc du même nom est remplacé.
static func save_block(name: String, desc: String, triggers: Array, sc: Dictionary) -> bool:
	var used := {}
	for t: Dictionary in triggers:
		_collect_vars(t, used)
	var vars: Array = []
	for v: Dictionary in sc.get("variables", []):
		if used.has(str(v.name)):
			vars.append(v.duplicate(true))
	var list := user_blocks().filter(func(b: Dictionary) -> bool: return str(b.name) != name)
	var typed: Array[Dictionary] = []
	typed.assign(list)
	typed.push_front({"name": name, "desc": desc, "triggers": triggers.duplicate(true), "variables": vars,
			"created": Time.get_datetime_string_from_system()})
	return _write(typed)


static func delete_block(name: String) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(user_blocks().filter(func(b: Dictionary) -> bool: return str(b.name) != name))
	_write(typed)


static func _collect_vars(v: Variant, out: Dictionary) -> void:
	if v is Dictionary:
		for k: Variant in v:
			if str(k) == "var" and v[k] is String and v[k] != "":
				out[v[k]] = true
			else:
				_collect_vars(v[k], out)
	elif v is Array:
		for x: Variant in v:
			_collect_vars(x, out)


## Insère un bloc dans le scénario `sc`. `ctx` = {"entities": [ids], "objectives": [ids], "waves": [ids]}.
## Retourne {"ids": [nouveaux ids de déclencheurs], "cleared": n références vidées, "vars": [variables ajoutées]}.
static func insert(sc: Dictionary, block: Dictionary, ctx: Dictionary) -> Dictionary:
	if not sc.has("triggers"):
		sc["triggers"] = []
	if not sc.has("variables"):
		sc["variables"] = []
	var taken: Array = sc.triggers.map(func(t: Dictionary) -> String: return str(t.id))
	var remap := {}
	for t: Dictionary in block.get("triggers", []):
		var n := 1
		while taken.has("t%d" % n):
			n += 1
		remap[str(t.id)] = "t%d" % n
		taken.append("t%d" % n)
	var res := {"ids": [], "cleared": 0, "vars": []}
	var var_names: Array = sc.variables.map(func(v: Dictionary) -> String: return str(v.name))
	for v: Dictionary in block.get("variables", []):
		if not var_names.has(str(v.name)):
			sc.variables.append(v.duplicate(true))
			res.vars.append(str(v.name))
	for t0: Dictionary in block.get("triggers", []):
		var t: Dictionary = t0.duplicate(true)
		t.id = remap[str(t0.id)]
		res.cleared += _fix(t.get("event", {}), ScenarioDefs.EVENTS, ctx, remap)
		res.cleared += _fix_cond(t.get("cond", {}), ctx, remap)
		for key in ["actions", "else"]:
			for a: Dictionary in t.get(key, []):
				res.cleared += _fix(a, ScenarioDefs.ACTIONS, ctx, remap)
		sc.triggers.append(t)
		res.ids.append(t.id)
	return res


static func _fix_cond(c: Dictionary, ctx: Dictionary, remap: Dictionary) -> int:
	var n := 0
	if c.has("items"):
		for x: Dictionary in c.items:
			n += _fix_cond(x, ctx, remap)
	elif c.has("type"):
		n += _fix(c, ScenarioDefs.CONDITIONS, ctx, remap)
	return n


## Vide les références qui n'existent pas dans la mission ; renumérote les déclencheurs du bloc.
static func _fix(item: Dictionary, defs: Dictionary, ctx: Dictionary, remap: Dictionary) -> int:
	var def: Dictionary = defs.get(str(item.get("type", "")), {})
	var n := 0
	for p: Array in def.get("params", []):
		var key: String = p[0]
		var kind: String = p[1]
		if not item.has(key):
			continue
		var v: Variant = item[key]
		if OBJ_TYPES.has(kind):
			if int(v) >= 0 and not ctx.get("entities", []).has(int(v)):
				item[key] = -1
				n += 1
		elif LIST_TYPES.has(kind) and v is Array:
			var kept: Array = v.filter(func(x: Variant) -> bool: return ctx.get("entities", []).has(int(x)))
			n += v.size() - kept.size()
			item[key] = kept
		elif kind == "objective" or kind == "objectives":
			if v is Array:
				var kept2: Array = v.filter(func(x: Variant) -> bool: return ctx.get("objectives", []).has(str(x)))
				n += v.size() - kept2.size()
				item[key] = kept2
			elif str(v) != "" and not ctx.get("objectives", []).has(str(v)):
				item[key] = ""
				n += 1
		elif kind == "wave":
			if str(v) != "" and not ctx.get("waves", []).has(str(v)):
				item[key] = ""
				n += 1
		elif kind == "trigger":
			if remap.has(str(v)):
				item[key] = remap[str(v)]
			elif str(v) != "":
				item[key] = ""
				n += 1
	return n
