# Tester RTS Defense via Google Play (test interne)

Le projet contient deux presets d'export Android :

- **Android** : APK de debug, pour brancher le téléphone en USB (voir `docs/ANDROID.md`).
- **Google Play (AAB)** : build Gradle au format AAB, signé avec ta clé d'importation, à envoyer sur la Play Console. Les outils de dev (éditeur, toutes les missions ouvertes) y sont coupés automatiquement grâce à la fonctionnalité `play`.

Google Play exige que les nouvelles applis et les mises à jour ciblent **Android 16 (API 36)**. Godot 4.7 cible l'API 36 par défaut avec le template Gradle.

---

## Étape 1 — Outils sur le PC (une seule fois)

Si tu as déjà suivi `docs/ANDROID.md`, il ne manque que les deux derniers points.

1. **Modèles d'export Godot** : *Éditeur → Gérer les modèles d'export → Télécharger et installer*.
2. **JDK 17** (Temurin 17) et **Android Studio**. Dans *Éditeur → Paramètres de l'éditeur → Export → Android*, renseigne **Java SDK Path** et **Android SDK Path**.
3. Dans Android Studio → *SDK Manager*, coche :
   - l'onglet *SDK Platforms* : **Android 16 (API 36)** ;
   - l'onglet *SDK Tools* : **Build-Tools 36**, **Platform-Tools** et **Command-line Tools**.
4. Dans Godot : **Projet → Installer le modèle de build Android**. Ça crée le dossier `android/` dans le projet. Il est ignoré par Git : chaque PC installe le sien.

## Étape 2 — Créer ta clé d'importation (une seule fois)

Ouvre un terminal (PowerShell) dans un dossier **hors du projet**, par exemple `D:\RTS DEFENSE\cles` :

```
keytool -genkeypair -v -keystore rts-defense-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

`keytool` se trouve dans le dossier `bin` du JDK 17, par exemple `C:\Program Files\Eclipse Adoptium\jdk-17...\bin\keytool.exe`. Choisis un mot de passe et réponds aux questions : nom, ville… n'importe quelle valeur raisonnable convient.

**Sauvegarde ce fichier `.jks` et son mot de passe** à un endroit sûr (clé USB, gestionnaire de mots de passe). Ne le mets jamais dans Git : `.gitignore` bloque déjà les `.jks` et `.keystore`. Si tu le perds, Google peut réinitialiser la clé d'importation, mais c'est une démarche manuelle.

## Étape 3 — Exporter le fichier AAB

1. *Projet → Exporter…* puis sélectionne le preset **Google Play (AAB)**.
2. Dans la partie *Keystore*, remplis les champs **Release** :
   - **Release** : le chemin du `.jks` ;
   - **Release User** : `upload` ;
   - **Release Password** : ton mot de passe.

   Godot les garde dans `.godot/export_credentials.cfg`, qui n'est pas versionné.
3. Vérifie **Version → Code** (`10` pour le premier envoi) et **Version → Nom** (`0.10`).
4. Clique sur **Exporter le projet**, **décoche « Exporter avec le débogage »**, et enregistre dans `build/rts-defense.aab`. La première build Gradle prend quelques minutes.

> À chaque nouvel envoi sur la Play Console, **augmente Version → Code** (11, 12, 13…). Google refuse deux fois le même code.

## Étape 4 — Play Console

1. **Créer l'appli** : *Toutes les applications → Créer une application*.
   - Nom : `RTS Defense` ;
   - langue par défaut : Français ;
   - type : **Jeu** ;
   - prix : **Gratuit** ;
   - coche les déclarations.
2. **Testeurs** : *Tester et publier → Tests → Test interne → onglet Testeurs → Créer une liste de diffusion*. Ajoute ton adresse Gmail, celle du compte Google de ton téléphone, plus celles des autres testeurs (100 maximum). Enregistre et coche la liste.
3. **Release** : onglet *Versions → Créer une version*.
   - Première fois : accepte **la signature d'application par Google Play**. Google garde la clé de signature finale, toi tu gardes la clé d'importation.
   - Importe `build/rts-defense.aab`.
   - Nom de version : `0.10`. Notes de version : quelques lignes sur ce qu'il faut tester.
   - *Suivant* → *Enregistrer et publier*, ou *Lancer le déploiement auprès des testeurs internes*.
4. **Installer sur le téléphone** : dans l'onglet *Testeurs*, copie le **lien d'inscription** (« Rejoindre sur le Web »). Ouvre-le sur le téléphone avec un compte de la liste, accepte de devenir testeur, puis installe depuis le Play Store. La toute première fois, l'appli peut mettre quelques heures à apparaître ; les mises à jour suivantes arrivent en quelques minutes.

Le test interne peut démarrer avant d'avoir rempli toute la fiche du Play Store. Le tableau de bord listera les autres tâches (fiche, classification du contenu, sécurité des données, politique de confidentialité…). Elles ne sont obligatoires que pour les tests fermés ou ouverts et la production.

## Bon à savoir

- **Compte développeur personnel créé après novembre 2023** : avant de pouvoir publier en production, Google demande un **test fermé avec au moins 12 testeurs pendant 14 jours**. Le test interne ne compte pas pour ça, mais il reste le plus rapide pour tester soi-même.
- **Outils de dev** : la build Play n'a pas le bouton « ÉDITEUR », et les missions s'ouvrent au fil de la progression. Pour les garder dans un test, retire `play` dans *Fonctionnalités personnalisées* du preset.
- **Coop en ligne** : elle a besoin du serveur relais déployé (`render.yaml`). La coop en Wi-Fi local fonctionne sans lui.
- **En cas d'erreur à l'export** :
  - « Android build template not installed » : refais l'étape 1.4 ;
  - « SDK path » : vérifie les chemins dans les paramètres de l'éditeur ;
  - erreur Gradle qui parle de `compileSdk 36` : installe *Android 16 (API 36)* dans le SDK Manager.
