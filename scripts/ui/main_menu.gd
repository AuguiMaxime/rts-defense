extends Control
## Écran titre.

var _emblem: Control
var _top: HBoxContainer
var _update_btn: Button
var _update_overlay: Control


func _ready() -> void:
	var root := Ui.screen_root(self)

	var top := Ui.hbox(14)
	_top = top
	top.add_child(Ui.spacer())
	top.add_child(Ui.currency_chip("credits"))
	top.add_child(Ui.currency_chip("gold"))
	root.add_child(top)

	var body := Ui.hbox(40)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	# Colonne gauche : titre + boutons
	var left := Ui.vbox(14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(left)

	var tag := Ui.label("// AVANT-POSTE KHARON — ALERTE ROUGE", 20, Ui.CYAN, true)
	left.add_child(tag)
	var t1 := Ui.title("RTS", 76, Ui.TEXT)
	var t2 := Ui.title("DEFENSE", 76, Ui.CYAN)
	left.add_child(t1)
	left.add_child(t2)
	var line := ColorRect.new()
	line.color = Ui.MAGENTA
	line.custom_minimum_size = Vector2(320, 4)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(line)
	left.add_child(Ui.label("Récolte. Construis. Tiens la ligne.", 24, Ui.MUTED))
	left.add_child(Ui.spacer(Vector2(0, 16), false))

	var play := Ui.button("JOUER", true, Vector2(300, 76))
	play.add_theme_font_size_override("font_size", 28)
	play.pressed.connect(func() -> void: Ui.goto("levels"))
	play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var play_row := Ui.hbox(14)
	play_row.add_child(play)
	var coop := Ui.button("COOP", false, Vector2(180, 76))
	coop.add_theme_font_size_override("font_size", 24)
	coop.add_theme_color_override("font_color", Ui.MAGENTA)
	coop.pressed.connect(func() -> void: Ui.goto("multi"))
	play_row.add_child(coop)
	var sk := Ui.button("ESCARMOUCHE", false, Vector2(240, 76))
	sk.add_theme_font_size_override("font_size", 22)
	sk.add_theme_color_override("font_color", Ui.GOLD)
	sk.pressed.connect(func() -> void: Ui.goto("skirmish"))
	play_row.add_child(sk)
	left.add_child(play_row)
	var row := Ui.hbox(14)
	var tech := Ui.button("TECHNOLOGIES", false, Vector2(240, 60))
	tech.pressed.connect(func() -> void: Ui.goto("tech"))
	var shop := Ui.button("BOUTIQUE", false, Vector2(200, 60))
	shop.pressed.connect(func() -> void: Ui.goto("shop"))
	row.add_child(tech)
	row.add_child(shop)
	left.add_child(row)
	var row2 := Ui.hbox(14)
	var n := Save.claimable_count()
	var missions := Ui.button("MISSIONS" + ("  (%d)" % n if n > 0 else ""), n > 0, Vector2(240, 60))
	missions.pressed.connect(func() -> void: Ui.goto("missions"))
	row2.add_child(missions)
	var settings := Ui.button("PARAMÈTRES", false, Vector2(200, 60))
	settings.pressed.connect(func() -> void: Ui.goto("settings"))
	row2.add_child(settings)
	if Content.DEV_TOOLS:
		var ed := Ui.button("ÉDITEUR", false, Vector2(170, 60))
		ed.add_theme_color_override("font_color", Ui.GOLD)
		ed.pressed.connect(func() -> void: Ui.goto("editor"))
		row2.add_child(ed)
	if not OS.has_feature("mobile"):
		var quit := Ui.button("QUITTER", false, Vector2(160, 60))
		quit.pressed.connect(func() -> void: get_tree().quit())
		row.add_child(quit)
	left.add_child(row2)

	# Colonne droite : emblème animé
	_emblem = MenuEmblem.new()
	_emblem.custom_minimum_size = Vector2(460, 460)
	_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(_emblem)

	# Numéro de build (écrit par build_android.ps1) : permet de vérifier quelle version tourne sur le téléphone.
	var vtxt := "v%s" % ProjectSettings.get_setting("application/config/version", "")
	var code := UpdateCheck.current_code()
	vtxt += " (build %d)" % code if code > 0 else " (dev)"
	var version := Ui.label(vtxt, 16, Ui.MUTED)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(version)

	_show_update()
	Ui.updates.checked.connect(_show_update)

	# Petite animation d'entrée
	left.modulate.a = 0.0
	left.position.x -= 40
	var tw := create_tween().set_parallel()
	tw.tween_property(left, "modulate:a", 1.0, 0.5)
	tw.tween_property(left, "position:x", left.position.x + 40, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Mise à jour disponible : bouton doré en haut à gauche. Mise à jour obligatoire : écran bloquant.
func _show_update() -> void:
	var st := Ui.updates.state
	if st == UpdateCheck.State.AVAILABLE and _update_btn == null:
		_update_btn = Ui.button("MISE À JOUR DISPONIBLE", false, Vector2(0, 52))
		_update_btn.add_theme_color_override("font_color", Ui.GOLD)
		_update_btn.tooltip_text = Ui.updates.message if Ui.updates.message != "" else "Une nouvelle version est sur le Play Store"
		_update_btn.pressed.connect(UpdateCheck.open_store)
		_top.add_child(_update_btn)
		_top.move_child(_update_btn, 0)
		var tw := create_tween().set_loops(4)
		tw.tween_property(_update_btn, "modulate", Color(1.3, 1.2, 0.8), 0.4)
		tw.tween_property(_update_btn, "modulate", Color.WHITE, 0.4)
	elif st == UpdateCheck.State.REQUIRED and _update_overlay == null:
		var ov := ColorRect.new()
		ov.color = Color(0.02, 0.03, 0.06, 0.94)
		ov.set_anchors_preset(Control.PRESET_FULL_RECT)
		ov.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(ov)
		var cc := CenterContainer.new()
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		ov.add_child(cc)
		var pan := Ui.panel(Vector2(560, 0), true)
		cc.add_child(pan)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 18)
		pan.add_child(box)
		var t := Ui.label("MISE À JOUR NÉCESSAIRE", 30, Ui.GOLD, true)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(t)
		var txt := Ui.label(Ui.updates.message if Ui.updates.message != "" else "Cette version n'est plus compatible. Installe la dernière version depuis le Play Store pour continuer à jouer.", 20, Ui.TEXT)
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(txt)
		var b := Ui.button("METTRE À JOUR", true)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(UpdateCheck.open_store)
		box.add_child(b)
		_update_overlay = ov
