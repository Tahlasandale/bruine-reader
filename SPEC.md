# Bruine — spécification MVP

Nom de travail, renommable. Application Android Flutter, hors ligne, qui combine
lecture vocale (voix système Android via `flutter_tts`) et bruits d'ambiance
superposables (boucles via `just_audio`), pilotés par un seul handler
`audio_service` : une seule pause coupe voix et ambiance ensemble.

## Périmètre MVP

- Ouvrir un EPUB (`file_picker` + `epub_pro`) ou coller un texte/article.
- Table des matières issue de la navigation EPUB ; sauter à un chapitre.
- Lecture phrase par phrase, démarrage à une phrase quelconque (tap sur la phrase),
  phrase en cours surlignée, avance/recul d'une phrase.
- Mixeur d'ambiance : plusieurs boucles en parallèle, volume individuel,
  presets simples (plus tard), minuteur de sommeil (plus tard).
- Arrière-plan : service `mediaPlayback`, notification média, écran verrouillé,
  boutons casque (play/pause, suivant/précédent = phrase suivante/précédente).
- Hors périmètre MVP : PDF, article web par URL, bibliothèque persistante avec
  reprise, export audio, voix neuronales embarquées (Sherpa-ONNX/Piper reste
  utilisable comme moteur TTS système, sans code dans l'app).

## Modèle de données

```
ReadingDocument { title, author?, chapters: [Chapter] }
Chapter         { title, paragraphs: [Paragraph], sentences: [Sentence] (à plat) }
Paragraph       { text, sentences: [Sentence] }
Sentence        { text, startOffset, endOffset, chapterIndex, indexInChapter }
```

Les offsets sont relatifs au texte du paragraphe. La position de lecture est
`(chapterIndex, sentenceIndex)` ; c'est l'unité de navigation, de reprise et
de surlignage. Une phrase = une utterance TTS.

## Synchronisation pause

Un seul `BruineAudioHandler extends BaseAudioHandler` possède le TTS et les
lecteurs d'ambiance. `play()` démarre ambiance + utterance courante ;
`pause()` arrête le TTS (`stop()`, la pause Android n'est pas fiable selon les
moteurs) et met les boucles en pause ; la reprise relit la phrase courante
depuis son début. Compromis assumé : pas de reprise au milieu d'une phrase.

Enchaînement : `setCompletionHandler` du TTS avance à la phrase suivante tant
que l'état est `playing`. Un compteur de génération invalide les callbacks
d'utterances annulées (saut, pause) pour éviter les doubles avances.

## Découpage en phrases françaises

Fonction pure `splitSentences(String) -> List<SentenceSpan>`, testée unitairement.

Cas traités :

- Abréviations qui ne terminent pas une phrase : M., Mme, Mlle, MM., Dr, Pr,
  Me, Mgr, St, Ste, etc., p. ex., c.-à-d., vol., chap., n°, art., fig., cf.
- Initiales : « J. R. R. Tolkien » ne coupe pas.
- Nombres décimaux et ordinaux : « 3,14 », « 1er », « le 3. » en fin de phrase
  coupe, « 3.5 » ne coupe pas.
- Points de suspension « ... » et « … » : terminent une phrase seulement si le
  mot suivant commence par une majuscule ou un tiret de dialogue.
- Dialogues : « — Viens-tu ? demanda-t-elle. » reste une phrase (incise après
  ?/! suivie de minuscule) ; « « Bonjour. » Il partit. » coupe après le
  guillemet fermant.
- Guillemets et parenthèses fermants après ponctuation finale appartiennent à
  la phrase qui se termine.
- Ponctuation finale : `. ! ? …` ; `;` et `:` ne coupent pas.
- Espaces multiples, sauts de ligne, espaces insécables normalisés pour
  l'affichage mais offsets calculés sur le texte d'origine.

Limites connues : abréviation en vraie fin de phrase (« ...etc. Il part. »)
est traitée comme fin de phrase si majuscule suit, sauf liste courte
(M., Mme...) qui ne coupe jamais ; phrases sans ponctuation finale en fin de
paragraphe = une phrase.

## Sons d'ambiance

Emplacements dans `assets/sounds/` (voir README). Aucun fichier sous licence
douteuse n'est commité : boucles à récupérer depuis Moodist (sons Pixabay/CC0,
vérifier chaque fichier) ou enregistrements propres, format Ogg/Opus de
préférence, boucles sans couture audible.
