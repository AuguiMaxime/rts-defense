class_name WaveCurve
extends Control
## Courbe de difficulté de l'onglet Vagues : une barre par vague, hauteur = menace
## (PV ennemis totaux, armure et bonus de PV compris). Les sauts brusques sont en orange,
## les creux en bleu. Clic sur une barre = sélectionner la vague (mode personnalisé).

signal picked(id: String)

const H := 150.0
const PAD_L := 44.0
const PAD_B := 22.0
const SPIKE := 1.8 # menace > 1,8 × la précédente : pic
const DIP := 0.6 # menace < 0,6 × la précédente : creux

var points: Array[Dictionary] = []
var selected := ""
var _hover := -1


## Une entrée par vague : {id, name, threat, count, boss, t (s, -1 si lancée par un déclencheur), approx, repeat, tag}.
## tag : "spike", "dip" ou "".
static func analyze(plan: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := 0.0
	var prev := -1.0
	for wv: Dictionary in plan:
		var threat := 0.0
		var count := 0
		var boss := false
		var mult := float(wv.get("hp", 1.0))
		for g: Dictionary in wv.get("groups", []):
			var n := maxi(0, int(g.get("count", 0)))
			var esc := maxi(0, int(g.get("escort", 0))) * n
			threat += n * _unit_threat(str(g.get("type", "normal"))) + esc * _unit_threat(str(g.get("escort_type", "normal")))
			count += n + esc
			boss = boss or Balance.BOSSES.has(str(g.get("type", ""))) or (esc > 0 and Balance.BOSSES.has(str(g.get("escort_type", ""))))
		threat *= mult
		var start := str(wv.get("start", "auto"))
		var when := -1.0
		var approx := false
		if start == "auto" or start == "clear":
			t += maxf(0.0, float(wv.get("delay", 0.0)))
			if start == "clear":
				approx = true
				t += 20.0 # temps moyen pour éliminer une vague : simple repère
			when = t
		out.append({"id": str(wv.get("id", "")), "name": str(wv.get("name", "")), "threat": threat, "count": count, "boss": boss,
				"t": when, "approx": approx, "repeat": int(wv.get("repeat", 0)), "tag": ""})
	# Sauts et creux entre deux vagues enchaînées ; les écarts minimes (< 8 % du pic) sont ignorés.
	var peak := 0.0
	for p in out:
		peak = maxf(peak, float(p.threat))
	for p in out:
		if float(p.t) < 0.0:
			continue
		var th := float(p.threat)
		if prev > 0.0 and absf(th - prev) >= peak * 0.08:
			if th > prev * SPIKE:
				p.tag = "spike"
			elif th < prev * DIP:
				p.tag = "dip"
		prev = th
	return out


static func _unit_threat(t: String) -> float:
	var d: Dictionary = Balance.ENEMIES.get(t, Balance.ENEMIES.normal)
	return float(d.hp) * (1.0 + float(d.get("armor", 0)) / 10.0)


static func summary(pts: Array[Dictionary]) -> String:
	if pts.is_empty():
		return "Aucune vague."
	var total := 0.0
	var peak := pts[0]
	var spikes := 0
	var dips := 0
	for p in pts:
		total += float(p.threat) * (1 + int(p.repeat))
		if float(p.threat) > float(peak.threat):
			peak = p
		spikes += 1 if p.tag == "spike" else 0
		dips += 1 if p.tag == "dip" else 0
	var s := "Menace totale %s PV · pic : %s (%s PV)" % [_k(total), peak.name, _k(float(peak.threat))]
	if spikes > 0:
		s += " · %d saut%s brusque%s" % [spikes, "s" if spikes > 1 else "", "s" if spikes > 1 else ""]
	if dips > 0:
		s += " · %d creux" % dips
	return s


static func _k(v: float) -> String:
	return ("%.1fk" % (v / 1000.0)) if v >= 1000.0 else str(int(v))


func set_points(p: Array[Dictionary]) -> void:
	points = p
	custom_minimum_size = Vector2(0, H)
	queue_redraw()


func _bar_rect(i: int) -> Rect2:
	var w := size.x - PAD_L - 6.0
	var n := maxi(1, points.size())
	var bw := w / n
	var peak := 1.0
	for p in points:
		peak = maxf(peak, float(p.threat))
	var h := (H - PAD_B - 12.0) * float(points[i].threat) / peak
	var gap := minf(4.0, bw * 0.25)
	return Rect2(PAD_L + i * bw + gap * 0.5, H - PAD_B - h, maxf(1.0, bw - gap), h)


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, H)), Color(0.05, 0.08, 0.13))
	var base_y := H - PAD_B
	draw_line(Vector2(PAD_L, base_y), Vector2(size.x - 4, base_y), Color(0.35, 0.45, 0.6), 1.0)
	if points.is_empty():
		draw_string(font, Vector2(PAD_L + 8, H * 0.5), "Aucune vague", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.66, 0.76))
		return
	var peak := 1.0
	for p in points:
		peak = maxf(peak, float(p.threat))
	draw_string(font, Vector2(4, 16), _k(peak), HORIZONTAL_ALIGNMENT_LEFT, PAD_L - 6, 11, Color(0.6, 0.66, 0.76))
	draw_string(font, Vector2(4, base_y), "0", HORIZONTAL_ALIGNMENT_LEFT, PAD_L - 6, 11, Color(0.6, 0.66, 0.76))
	var line: PackedVector2Array = []
	var step := maxi(1, ceili(points.size() / 12.0))
	for i in points.size():
		var p: Dictionary = points[i]
		var r := _bar_rect(i)
		var col := Color(0.24, 0.62, 0.86)
		match str(p.tag):
			"spike":
				col = Color(0.98, 0.58, 0.2)
			"dip":
				col = Color(0.45, 0.55, 0.95)
		if float(p.t) < 0.0:
			col = Color(0.55, 0.55, 0.62) # lancée par un déclencheur : hors de l'enchaînement
		if p.boss:
			col = Color(0.92, 0.3, 0.35)
		if str(p.id) == selected:
			col = col.lightened(0.35)
		elif i == _hover:
			col = col.lightened(0.18)
		draw_rect(r, col)
		if int(p.repeat) > 0 and r.size.x > 14:
			draw_string(font, r.position + Vector2(0, -3), "×%d" % (1 + int(p.repeat)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Color(0.9, 0.92, 0.97))
		if float(p.t) >= 0.0:
			line.append(Vector2(r.get_center().x, r.position.y))
		if i % step == 0:
			draw_string(font, Vector2(r.position.x, base_y + 15), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(0.6, 0.66, 0.76))
	if line.size() > 1:
		draw_polyline(line, Color(1, 1, 1, 0.35), 1.5, true)
	if _hover >= 0 and _hover < points.size():
		var p: Dictionary = points[_hover]
		var when := "lancée par un déclencheur" if float(p.t) < 0.0 else ("vers %s%s" % ["≈ " if p.approx else "", _time(float(p.t))])
		var txt := "%s · %d ennemis · %s PV · %s" % [p.name, int(p.count), _k(float(p.threat)), when]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12
		var x := clampf(_bar_rect(_hover).get_center().x - tw * 0.5, 2, size.x - tw - 2)
		draw_rect(Rect2(x, 2, tw, 20), Color(0.02, 0.04, 0.08, 0.92))
		draw_string(font, Vector2(x + 6, 17), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.95, 1.0))


static func _time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _index_at(pos: Vector2) -> int:
	for i in points.size():
		var r := _bar_rect(i)
		if pos.x >= r.position.x and pos.x <= r.end.x and pos.y <= H - PAD_B:
			return i
	return -1


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var i := _index_at(ev.position)
		if i != _hover:
			_hover = i
			queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var i := _index_at(ev.position)
		if i >= 0:
			picked.emit(str(points[i].id))


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		queue_redraw()
	elif what == NOTIFICATION_RESIZED:
		queue_redraw()
