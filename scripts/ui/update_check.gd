class_name UpdateCheck
extends Node
## Vérifie au lancement s'il existe une version plus récente sur le Play Store.
##
## Le jeu lit version.json à la racine du repo GitHub (public) :
##   {"latest_code": 12, "min_code": 0, "message": "Nouvelles unités !"}
## - latest_code : numéro de version (version/code) de la dernière version EN LIGNE sur le Play Store ;
## - min_code    : en dessous, le jeu bloque le menu tant que le joueur n'a pas mis à jour ;
## - message     : texte facultatif affiché avec le bouton.
## Le numéro de la version installée vient de scripts/data/build_info.gd, écrit par
## tools/build_android.ps1 à chaque export (fichier non versionné).

signal checked

const URL := "https://raw.githubusercontent.com/AuguiMaxime/rts-defense/main/version.json"
const PACKAGE := "com.auguimaxime.rtsdefense"
const BUILD_INFO := "res://scripts/data/build_info.gd"

enum State { UNKNOWN, UP_TO_DATE, AVAILABLE, REQUIRED }

var state := State.UNKNOWN
var message := ""
var installed_code := 0
var latest_code := 0
var _http: HTTPRequest


## Numéro de la version installée (0 si inconnu : version de dev).
static func current_code() -> int:
	if not ResourceLoader.exists(BUILD_INFO):
		return 0
	var s: Script = load(BUILD_INFO)
	return int(s.get_script_constant_map().get("CODE", 0))


func _ready() -> void:
	installed_code = current_code()
	# Seulement sur les versions exportées pour Android avec un numéro connu.
	if not OS.has_feature("android") or installed_code <= 0:
		return
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_done)
	# Paramètre anti-cache : raw.githubusercontent garde le fichier quelques minutes.
	_http.request("%s?t=%d" % [URL, Time.get_unix_time_from_system()])


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	apply(data, installed_code)
	checked.emit()


## Calcule l'état à partir du contenu de version.json (séparé pour les tests).
func apply(data: Dictionary, installed: int) -> void:
	latest_code = int(data.get("latest_code", 0))
	message = str(data.get("message", ""))
	if installed < int(data.get("min_code", 0)):
		state = State.REQUIRED
	elif installed < latest_code:
		state = State.AVAILABLE
	else:
		state = State.UP_TO_DATE


static func open_store() -> void:
	if OS.has_feature("android") and OS.shell_open("market://details?id=" + PACKAGE) == OK:
		return
	OS.shell_open("https://play.google.com/store/apps/details?id=" + PACKAGE)
