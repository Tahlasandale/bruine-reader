# Todo Bruine

## Bugs

- [x] **Téléchargement de voix échoué (28 décembre 2026, v1.2.0+4, Pixel 8)** :
  `PathNotFoundException: Cannot open file, path = '/data/user/0/fr.bruine.bruine/app_flutter/voices/vits-piper-fr_FR-tom-medium.part/bundle.tar.bz2' (OS Error: No such file or directory, errno = 2)`.
  Cause : `_busyVoiceId` ne retenait qu'une voix dans l'écran catalogue ;
  lancer une voix B pendant la voix A réactivait le bouton de A, et le
  second téléchargement de A supprimait le dossier temporaire fixe
  `.part/` pendant que le premier écrivait dedans. Corrigé en v1.2.1+5 :
  garde d'unicité par voix dans `VoiceModels` (second appel joint au
  téléchargement en cours), dossier temporaire unique par tentative,
  création explicite de l'archive, erreurs du sink propagées, client
  HTTP fermé, boutons désactivés pendant tout téléchargement, message
  d'erreur français lisible. Test de régression concurrence ajouté.
  Reste à valider sur appareil après le prochain build.

- [ ] **Mise à jour par-dessus refusée (« app non installée »)** : chaque
  build CI est signé avec une clé debug régénérée, Android refuse
  l'installation par-dessus et la désinstallation efface bibliothèque et
  réglages. Correctif code en place (signature stable si variables
  `BRUINE_KEYSTORE_*` présentes) ; reste l'action propriétaire : générer
  `bruine-release.jks`, créer les 4 secrets GitHub, ajouter l'étape de
  décodage dans `.github/workflows/build.yml`. Procédure complète dans le
  README, section « Mises à jour sans casse ».

## À valider sur appareil

- [ ] Français de Kokoro (ff_siwis) sur Pixel 8 : non officiel côté
  sherpa-onnx, à écouter après le premier téléchargement.
- [ ] Aperçu absent pour gilles-low et Kokoro : aucun échantillon officiel
  vérifié, signalé dans l'UI.
