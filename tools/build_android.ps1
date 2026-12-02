<#
.SYNOPSIS
  Construit l'AAB signé de RTS Defense, prêt à envoyer dans la Google Play Console.

.DESCRIPTION
  1re utilisation :
    .\tools\build_android.ps1 -CreateKeystore   # crée ta clé d'importation (à faire UNE fois)
  Ensuite, à chaque version :
    .\tools\build_android.ps1                   # numéro de version +1, puis export de build\rts-defense-vX.aab

  Le numéro de version (version/code) est augmenté automatiquement : la Play Console
  refuse deux envois avec le même numéro.

.PARAMETER Godot
  Chemin de Godot (de préférence Godot_v4.7.x-stable_win64_console.exe).
  Sinon : variable GODOT, "godot" dans le PATH, ou recherche dans les dossiers habituels.

.PARAMETER NoBump
  Ne pas augmenter le numéro de version (pour refaire le même build).

.PARAMETER CreateKeystore
  Crée la clé de signature (keystore) et le fichier tools\signing.local.ps1, puis s'arrête.
#>
param(
	[string]$Godot = "",
	[switch]$NoBump,
	[switch]$CreateKeystore
)

$ErrorActionPreference = "Stop"
# Affiche correctement les accents écrits par Godot
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Split-Path -Parent $PSScriptRoot
$signing = Join-Path $PSScriptRoot "signing.local.ps1"
$presets = Join-Path $root "export_presets.cfg"

# --- Création de la clé de signature (une seule fois) ----------------------------------
if ($CreateKeystore) {
	$keytool = Get-Command keytool -ErrorAction SilentlyContinue
	if (-not $keytool) {
		$jdk = Get-ChildItem "C:\Program Files\*\jdk*\bin\keytool.exe", "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
		if (-not $jdk) { throw "keytool introuvable : installe un JDK 17 (ou Android Studio) puis relance." }
		$keytool = $jdk.FullName
	} else { $keytool = $keytool.Source }

	$dir = Join-Path $env:USERPROFILE ".android-keys"
	New-Item -ItemType Directory -Force -Path $dir | Out-Null
	$ks = Join-Path $dir "rts-defense-upload.keystore"
	if (Test-Path $ks) { throw "Une clé existe déjà : $ks (ne la remplace pas, elle signe tes versions)." }
	$pass = Read-Host "Choisis un mot de passe pour la clé (6 caractères min., NOTE-LE BIEN)" -AsSecureString
	$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pass))
	& $keytool -genkeypair -v -keystore $ks -alias rtsdefense -keyalg RSA -keysize 2048 -validity 10000 `
		-storepass $plain -keypass $plain -dname "CN=AuguiMaxime, OU=RTS Defense, O=AuguiMaxime, L=Toulouse, C=FR"
	$q = $plain.Replace("'", "''")
	@"
# Fichier LOCAL (ignoré par git) : ne le partage jamais.
`$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = '$ks'
`$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = 'rtsdefense'
`$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = '$q'
"@ | Set-Content -Encoding UTF8 $signing
	Write-Host "Clé créée : $ks" -ForegroundColor Green
	Write-Host "SAUVEGARDE ce fichier et son mot de passe (clé USB, gestionnaire de mots de passe)." -ForegroundColor Yellow
	Write-Host "Réglages enregistrés dans tools\signing.local.ps1 (non versionné)."
	return
}

# --- Godot -------------------------------------------------------------------------------
function Find-Godot {
	if ($Godot -and (Test-Path $Godot)) {
		# Un dossier a été donné : on cherche l'exécutable de Godot dedans
		if (Test-Path $Godot -PathType Container) {
			$found = Get-ChildItem -Path $Godot -Recurse -Depth 2 -Filter "*.exe" -ErrorAction SilentlyContinue |
				Where-Object { $_.Name -like "*godot*" } |
				Sort-Object { $_.Name -notlike "*console*" }, Name -Descending | Select-Object -First 1
			if ($found) { return $found.FullName }
			throw "Aucun exécutable Godot trouvé dans $Godot"
		}
		return $Godot
	}
	if ($env:GODOT -and (Test-Path $env:GODOT)) { return $env:GODOT }
	$cmd = Get-Command godot -ErrorAction SilentlyContinue
	if ($cmd) { return $cmd.Source }
	foreach ($d in @("$env:USERPROFILE\Desktop", "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Documents", "C:\Godot", "D:\Godot", "D:\", "C:\Program Files\Godot")) {
		if (-not (Test-Path $d)) { continue }
		$exe = Get-ChildItem -Path $d -Recurse -Depth 2 -Filter "*odot*.exe" -ErrorAction SilentlyContinue |
			Sort-Object { $_.Name -notlike "*console*" }, Name -Descending | Select-Object -First 1
		if ($exe) { return $exe.FullName }
	}
	throw "Godot introuvable. Passe -Godot 'C:\chemin\Godot_v4.7.2-stable_win64_console.exe' ou définis `$env:GODOT."
}
$exe = Find-Godot

# --- Signature -------------------------------------------------------------------------------
if (-not (Test-Path $signing)) {
	throw "Pas de clé de signature. Lance d'abord : .\tools\build_android.ps1 -CreateKeystore"
}
. $signing

# --- Modèle de build Android (une seule fois par projet) ------------------------------------
# --install-android-build-template ne s'utilise qu'avec --export-release : on l'ajoute à l'export.
$installTemplate = -not (Test-Path (Join-Path $root "android\build"))
if ($installTemplate) {
	Write-Host "Le modèle de build Android sera installé pendant ce premier export." -ForegroundColor Cyan
}

# --- Numéro de version ---------------------------------------------------------------------
# Seul le preset « Google Play (AAB) » (preset.1) est modifié : le preset APK de debug reste tel quel.
$preset = "Google Play (AAB)"
$cfg = Get-Content $presets -Raw
$at = $cfg.IndexOf("[preset.1.options]")
if ($at -lt 0) { throw "Preset « $preset » introuvable dans export_presets.cfg (fais un git pull)." }
$head = $cfg.Substring(0, $at)
$opts = $cfg.Substring($at)
$code = [int]([regex]::Match($opts, 'version/code=(\d+)').Groups[1].Value)
$name = [regex]::Match($opts, 'version/name="([^"]+)"').Groups[1].Value
if (-not $NoBump) {
	$code += 1
	$opts = [regex]::Replace($opts, 'version/code=\d+', "version/code=$code", 1)
	$cfg = $head + $opts
	# Écriture sans BOM (Godot n'aime pas le BOM en tête de fichier)
	[IO.File]::WriteAllText($presets, $cfg, (New-Object System.Text.UTF8Encoding $false))
}

# --- Numéro de version lu par le jeu (vérification des mises à jour) ---------------------------
$info = Join-Path $root "scripts\data\build_info.gd"
$infoText = "## Écrit par tools/build_android.ps1 : numéro de la version exportée (ne pas versionner).`nconst CODE := $code`nconst NAME := `"$name`"`n"
[IO.File]::WriteAllText($info, $infoText, (New-Object System.Text.UTF8Encoding $false))

# --- Export ------------------------------------------------------------------------------------
New-Item -ItemType Directory -Force -Path (Join-Path $root "build") | Out-Null
$out = Join-Path $root "build\rts-defense-v$name-$code.aab"
Write-Host "Export de la version $name (code $code)..." -ForegroundColor Cyan
$exportArgs = @("--headless", "--path", $root)
if ($installTemplate) { $exportArgs += "--install-android-build-template" }
$exportArgs += @("--export-release", $preset, $out)
# Le tube (|) oblige PowerShell à ATTENDRE la fin de Godot (sinon, avec l'exe
# "fenêtré", il rend la main tout de suite) et garde une copie du journal.
$log = Join-Path $root "build\export.log"
# Godot écrit ses avertissements sur la sortie d'erreur : avec « Stop », Windows PowerShell
# les prendrait pour des erreurs fatales et couperait le script en plein export.
$ErrorActionPreference = "Continue"
& $exe @exportArgs 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log
$ErrorActionPreference = "Stop"
if (-not (Test-Path $out)) {
	throw "L'export a échoué : lis les erreurs ci-dessus (journal complet : build\export.log) (souvent : SDK Android ou JDK non configurés dans Godot > Éditeur > Paramètres de l'éditeur > Export > Android)."
}
Write-Host "OK : $out" -ForegroundColor Green
Write-Host "Envoie ce fichier dans Play Console > Tests > Tests internes > Créer une version."
Write-Host "Quand cette version est EN LIGNE sur le Play Store, mets `"latest_code`": $code dans version.json" -ForegroundColor Yellow
Write-Host "(sur GitHub, ou demande à Claude) : les joueurs verront alors le bouton « Mise à jour disponible »."
Invoke-Item (Split-Path $out)
