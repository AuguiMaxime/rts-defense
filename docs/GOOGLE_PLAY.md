# RTS Defense sur Google Play (test interne) — plan d'installation

Ce plan reprend la méthode qui a fonctionné pour Build-it, avec les pièges rencontrés déjà réglés dans le projet.

## Ce qui est déjà prêt dans le dépôt

| Piège rencontré sur Build-it | Réglé dans RTS Defense |
|---|---|
| Export refusé sans compression de textures ETC2/ASTC | `textures/vram_compression/import_etc2_astc=true` dans `project.godot` |
| Play exige l'API 36 | Preset **Google Play (AAB)** : Gradle, AAB, `min_sdk 24`, `target_sdk 36` |
| La Play Console refuse deux envois avec le même numéro de version | `tools/build_android.ps1` augmente `version/code` à chaque build (preset Play uniquement) |
| Le Godot « fenêtré » rend la main tout de suite à PowerShell, l'export semble ne rien faire | Le script attend la fin de Godot (tube) et écrit le journal dans `build\export.log` |
| `--install-android-build-template` ne marche qu'avec `--export-release` | Le script installe le modèle Android pendant le premier export |
| Accents illisibles dans la console | Script en UTF-8 avec BOM + console en UTF-8 |
| `export_presets.cfg` abîmé par un BOM | Le script le réécrit sans BOM |
| Mot de passe de la clé dans Git | Clé dans `%USERPROFILE%\.android-keys\`, mots de passe dans `tools\signing.local.ps1` (ignoré par Git) |
| Plantage au lancement sur le téléphone | Rendu **Compatibility** (OpenGL, le plus compatible) au lieu de Mobile/Vulkan ; tester d'abord en USB (étape 3) pour voir l'erreur exacte |
| Fichiers non importés absents du paquet | Missions de campagne incluses (`include_filter = maps/campaign/*.json`) ; tests, docs, serveur et outils exclus |
| Outils de dev visibles par les testeurs | Le preset Play ajoute la fonctionnalité `play` : pas d'éditeur, missions débloquées au fil de la progression |

## Étape 1 — Ce qui est déjà fait grâce à Build-it

Les modèles d'export Godot 4.7, le JDK 17, le SDK Android (API 36, Build-Tools 36) et les chemins dans *Éditeur → Paramètres de l'éditeur → Export → Android* sont réglés **pour tout Godot sur ton PC**. Rien à refaire, à condition d'utiliser la **même version de Godot** (4.7.x) pour les deux jeux.

## Étape 2 — Créer la clé d'importation de RTS Defense (une fois)

Chaque appli a sa propre clé. Dans PowerShell, à la racine du projet :

```
cd "D:\RTS DEFENSE\rts-defense"
git pull
.\tools\build_android.ps1 -CreateKeystore
```

La clé est créée dans `%USERPROFILE%\.android-keys\rts-defense-upload.keystore`, à côté de celle de Build-it. **Sauvegarde-la avec son mot de passe.**

> Si PowerShell refuse de lancer le script (« l'exécution de scripts est désactivée ») : `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, puis relance.

## Étape 3 — Tester d'abord en USB (5 min, évite un aller-retour Play Console)

C'est l'étape qui permet de voir pourquoi le jeu plante, au lieu de le découvrir sur le Play Store.

1. Branche le téléphone (débogage USB activé). Dans Godot, clique sur l'icône Android en haut à droite. Le preset **Android** (APK de debug) s'installe et se lance.
2. Si ça plante, lance dans PowerShell :
   ```
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" logcat -s godot
   ```
   Relance le jeu sur le téléphone et envoie-moi les lignes rouges (`ERROR` / `SCRIPT ERROR`).

## Étape 4 — Construire l'AAB

```
.\tools\build_android.ps1
```

- Le script augmente le numéro de version, installe le modèle Android au premier passage, exporte `build\rts-defense-v0.10-11.aab` et ouvre le dossier.
- Le premier export Gradle prend plusieurs minutes. Ne ferme pas la fenêtre.
- Si Godot n'est pas trouvé : `.\tools\build_android.ps1 -Godot "C:\chemin\Godot_v4.7.2-stable_win64_console.exe"`. Le script accepte aussi le dossier de Godot.
- En cas d'échec, tout le journal est dans `build\export.log`.

## Étape 5 — Play Console

1. **Créer l'application** : *Toutes les applications → Créer une application*.
   - Nom : RTS Defense ;
   - langue : Français ;
   - type : **Jeu** ;
   - prix : **Gratuit** ;
   - coche les déclarations.

   C'est une nouvelle appli, distincte de Build-it : le nom de paquet est `com.auguimaxime.rtsdefense`.
2. **Testeurs** : *Tester et publier → Tests → Test interne → Testeurs*. Ta liste d'adresses de Build-it est réutilisable : coche-la simplement.
3. **Version** : *Créer une version* → accepte **la signature d'application par Google Play** → importe l'AAB → *Suivant* → *Enregistrer* → *Lancer le déploiement*.
4. **Sur le téléphone** : ouvre le lien d'inscription de l'onglet *Testeurs* avec ton compte Google, accepte, puis installe depuis le Play Store. La toute première fois, l'appli peut mettre quelques heures à apparaître.

## Mises à jour suivantes

`git pull`, puis `.\tools\build_android.ps1`, puis *Test interne → Créer une version* et importer le nouvel AAB. Les testeurs reçoivent la mise à jour par le Play Store en quelques minutes.

## Erreurs possibles et solutions

- **« Pas de clé de signature »** : fais l'étape 2.
- **« SDK path » / « Java SDK »** : les paramètres de l'éditeur ne sont pas réglés pour cette version de Godot (une autre 4.7.x a ses propres paramètres) : refais *Éditeur → Paramètres → Export → Android*.
- **Erreur Gradle `compileSdk 36`** : dans Android Studio → SDK Manager, installe *Android 16 (API 36)* et *Build-Tools 36*.
- **La Play Console refuse le code de version** : relance le script (il augmente le numéro).
- **« Version signed with the wrong key »** : tu as importé un AAB signé avec la clé de Build-it, ou une nouvelle clé. Garde toujours `rts-defense-upload.keystore` pour ce jeu.
- **Coop en ligne** : elle a besoin du serveur relais déployé (`render.yaml`). La coop en Wi-Fi local marche sans lui.
