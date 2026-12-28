# Bruine

Nom de travail. Lecteur vocal hors ligne pour Android : voix système
(`flutter_tts`, compatible moteurs Sherpa-ONNX/Piper installés sur le
téléphone) + bruits d'ambiance superposables, pause synchronisée voix et
ambiance. Le combo @Voice Aloud + Atmosphere en une seule app.
Spécification : [SPEC.md](SPEC.md).

## Récupérer l'APK (sans compiler sur le Mac)

1. Pousser ce dépôt sur GitHub (privé ou public).
2. Onglet **Actions** → workflow **Build APK** → dernier run vert.
3. Télécharger l'artefact **bruine-apk**, dézipper, installer
   `app-release.apk` sur le téléphone (autoriser l'installation depuis
   cette source). Voir « Mises à jour sans casse » pour la signature :
   sans clé stable, chaque build CI a une signature différente et
   l'installation par-dessus la version précédente est refusée.

La CI lance aussi `flutter analyze` et les tests unitaires à chaque push.

## Développement local (si la machine suit)

```sh
python3 tools/generate_sounds.py   # boucles d'ambiance (voir ci-dessous)
flutter pub get
flutter test          # découpage en phrases, etc.
flutter run           # téléphone branché ou émulateur
```

## Sons d'ambiance : générés, pas versionnés

Le dépôt ne contient que du texte (aucun binaire) : l'icône est un
drawable vectoriel XML, et les boucles d'ambiance sont **générées** par
`tools/generate_sounds.py` (Python, bibliothèque standard uniquement).
Le script produit les 8 WAV de `assets/sounds/` déclarés dans
`lib/models/ambient_sound.dart` (`ambientCatalog`) : bruits filtrés de
synthèse, libres de droits, bouclables sans clic grâce à un fondu croisé
aux extrémités. Les WAV sont dans `.gitignore` ; la CI lance le script
avant le build, et en local il faut le lancer une fois avant
`flutter run`.

## Boucles Moodist téléchargées dans l'app

Depuis l'écran **Ambiance**, le bouton « Télécharger les boucles
Moodist » récupère les 8 vraies boucles correspondantes depuis le dépôt
public [remvze/moodist](https://github.com/remvze/moodist) (fichiers
`public/sounds/…`, via raw.githubusercontent.com), les stocke dans le
dossier documents de l'app et les utilise ensuite hors ligne. Sans
réseau ou en cas d'échec, l'app retombe sur les boucles générées
embarquées. Correspondances : pluie → `rain/light-rain.mp3`, vagues →
`nature/waves.mp3`, forêt → `nature/jungle.mp3`, feu →
`nature/campfire.mp3`, vent → `nature/wind.mp3`, café →
`places/cafe.mp3`, nuit → `animals/crickets.mp3`, train →
`transport/inside-a-train.mp3`.

## Voix téléchargeables (Piper, Kokoro)

Depuis **Paramètres → Voix téléchargeables**, catalogue de modèles
vocaux hors ligne, moteur
[sherpa-onnx](https://pub.dev/packages/sherpa_onnx) (package Flutter
officiel, Apache-2.0) dans un isolate dédié, phonémisation française
par [piper_phonemize](https://pub.dev/packages/piper_phonemize)
(espeak-ng embarqué, **GPL-3.0** : l'app qui distribue ce binaire
doit respecter la GPL). Aperçu audio en streaming avant
téléchargement quand un sample officiel existe, téléchargement à la
demande avec progression, stockage dans le dossier documents
(`voices/<bundle>/`), suppression possible, usage hors ligne ensuite.
Après le premier téléchargement, Bruine mesure le facteur temps réel
(RTF = temps de synthèse / durée audio) sur l'appareil et avertit si
RTF ≥ 0,8, trop lent pour pré-générer la phrase suivante pendant la
lecture. La lecture pré-génère la phrase suivante ; pause synchronisée
et minuteur de sommeil inchangés ; repli voix système si aucun modèle
ou en cas d'échec de synthèse. Vitesse et volume global s'appliquent ;
le pitch ne s'applique qu'à la voix système.

| Voix | Palier | Archive | Aperçu | Licence |
|---|---|---|---|---|
| Piper siwis-medium (femme) | Léger | 64 Mo | oui | CC BY 4.0 |
| Piper upmc-medium (femme) | Léger | 77 Mo | oui | voir MODEL_CARD |
| Piper tom-medium (homme) | Léger | 64 Mo | oui | AGPLv3 |
| Piper gilles-low (homme) | Léger | 64 Mo | non | voir MODEL_CARD |
| Kokoro-82M int8 ff_siwis (femme) | Qualité | 126 Mo | non | Apache-2.0 |

Bundles depuis les releases sherpa-onnx `tts-models`
(`vits-piper-fr_FR-*.tar.bz2`, `kokoro-int8-multi-lang-v1_0.tar.bz2`),
URLs et tailles vérifiées le 28 décembre 2026 ; `fr_FR-mls-medium`
répond 404 dans ces releases, absent du catalogue. Aperçus Piper :
samples officiels rhasspy.github.io/piper-samples. Bruine ne
redistribue aucun modèle : téléchargement depuis la source, usage
personnel. L'extraction saute `espeak-ng-data/` du bundle,
piper_phonemize embarque ses propres données. Support français de
Kokoro via phonémisation espeak : non officiel côté sherpa-onnx
(anglais/chinois annoncés), à valider sur l'appareil.

## Crédits et licences

- [Moodist](https://github.com/remvze/moodist) : code sous licence MIT,
  direction visuelle de l'écran Ambiance inspirée de la sienne (fond
  sombre apaisé, cartes épurées) ; aucun asset, image ou icône repris.
- Sons Moodist : sources tierces, licence **Pixabay Content License**
  pour les uns, **CC0** pour les autres, selon le fichier (voir la
  section « Third-Party Assets » du README de Moodist) ; vérifier la
  licence de chaque fichier avant toute redistribution. Bruine ne les
  redistribue pas : l'app les télécharge depuis le dépôt d'origine, pour
  l'usage personnel de l'utilisateur.

## Limites connues (MVP)

- Pause = arrêt du TTS, reprise au début de la phrase (la pause Android
  dépend du moteur). Pas de surlignage mot à mot.
- EPUB et texte collé seulement ; pas de PDF, pas d'article par URL.
- Le découpage en phrases a des limites documentées dans SPEC.md.
- Aucune voix embarquée dans l'APK : voix système par défaut, ou
  modèle Piper/Kokoro téléchargé depuis le catalogue (voir ci-dessus).

## Mises à jour sans casse

Ce qui survit à une mise à jour de l'APK (installation par-dessus, même
signature) : la bibliothèque (EPUB copiés dans le dossier documents de
l'app, `bruine_library/`), la position de lecture de chaque livre, les
réglages (schéma versionné, migration tolérante), l'ambiance active et
ses volumes, les boucles Moodist téléchargées. Une désinstallation,
elle, efface tout.

Le point bloquant historique : l'APK release était signé avec la clé
debug, régénérée à chaque run CI, donc signature différente à chaque
build et installation par-dessus impossible. Le code sait maintenant
signer avec une clé stable si les variables `BRUINE_KEYSTORE_PATH`,
`BRUINE_KEYSTORE_PASSWORD`, `BRUINE_KEY_ALIAS` et `BRUINE_KEY_PASSWORD`
sont présentes (voir `android/app/build.gradle.kts`). Il reste une
action unique côté GitHub, à faire par le propriétaire du dépôt :

1. Générer la clé une fois, la garder précieusement (perdue = plus de
   mise à jour par-dessus, jamais) :

   ```sh
   keytool -genkeypair -v -keystore bruine-release.jks -alias bruine \
     -keyalg RSA -keysize 2048 -validity 10000
   base64 -w0 bruine-release.jks   # à coller en secret, voir ci-dessous
   ```

2. Dans le dépôt GitHub, Settings → Secrets and variables → Actions,
   créer quatre secrets : `BRUINE_KEYSTORE_BASE64` (la sortie base64),
   `BRUINE_KEYSTORE_PASSWORD`, `BRUINE_KEY_ALIAS` (`bruine`),
   `BRUINE_KEY_PASSWORD`.

3. Dans `.github/workflows/build.yml`, avant l'étape « Build APK
   release », ajouter le décodage de la clé, et passer les variables à
   l'étape de build :

   ```yaml
      - name: Décoder la clé de signature
        env:
          BRUINE_KEYSTORE_BASE64: ${{ secrets.BRUINE_KEYSTORE_BASE64 }}
        run: echo "$BRUINE_KEYSTORE_BASE64" | base64 -d > "$RUNNER_TEMP/bruine-release.jks"

      - name: Build APK release (clé stable)
        env:
          BRUINE_KEYSTORE_PATH: ${{ runner.temp }}/bruine-release.jks
          BRUINE_KEYSTORE_PASSWORD: ${{ secrets.BRUINE_KEYSTORE_PASSWORD }}
          BRUINE_KEY_ALIAS: ${{ secrets.BRUINE_KEY_ALIAS }}
          BRUINE_KEY_PASSWORD: ${{ secrets.BRUINE_KEY_PASSWORD }}
        run: flutter build apk --release
   ```

La première installation signée avec la clé stable exigera une dernière
désinstallation de l'ancienne version (signature différente) ; ensuite,
chaque nouvel APK s'installe par-dessus, données conservées. Le
`versionCode` suit le `+N` de `version:` dans `pubspec.yaml`, à
incrémenter à chaque version publiée.
