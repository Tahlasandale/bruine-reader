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
   cette source). L'APK release est signé avec la clé debug : parfait pour
   un usage personnel, pas pour le Play Store.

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

Pour de vraies boucles, toujours possible en local : récupérer les sons de
[Moodist](https://github.com/remvze/moodist) (84 sons, code MIT, sons
Pixabay/CC0 — **vérifier la licence de chaque fichier**), les convertir en
WAV sans couture audible sous les mêmes noms (`rain.wav`, `waves.wav`…)
dans `assets/sounds/`. Elles resteront hors du dépôt ; pour les embarquer
dans l'APK de CI, il faudrait les héberger ailleurs et les télécharger
dans le workflow.

## Limites connues (MVP)

- Pause = arrêt du TTS, reprise au début de la phrase (la pause Android
  dépend du moteur). Pas de surlignage mot à mot.
- Bibliothèque non persistante : les livres importés vivent en mémoire,
  pas de reprise de position entre lancements.
- EPUB et texte collé seulement ; pas de PDF, pas d'article par URL.
- Le découpage en phrases a des limites documentées dans SPEC.md.
- Aucune voix embarquée : qualité = celle du moteur TTS du téléphone.
  Installer Sherpa-ONNX avec une voix Piper française améliore nettement.
