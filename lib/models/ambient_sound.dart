/// Un son d'ambiance en boucle. Le fichier est cherché dans assets/sounds/
/// sous [assetPath] ; tant qu'il n'est pas déposé (voir README, section
/// « Ajouter les sons »), l'activation échoue proprement et l'UI le signale.
class AmbientSound {
  final String id;
  final String label;
  final String assetPath;

  /// Chemin du fichier correspondant dans le dépôt Moodist
  /// (`public/sounds/` + moodistPath), téléchargé à la demande.
  final String moodistPath;
  const AmbientSound({
    required this.id,
    required this.label,
    required this.assetPath,
    required this.moodistPath,
  });
}

/// Catalogue de départ. Les boucles WAV embarquées sont générées par
/// tools/generate_sounds.py (non versionnées, régénérées en CI) et servent
/// de repli hors ligne. Les vraies boucles Moodist
/// (https://github.com/remvze/moodist, code MIT, sons Pixabay/CC0 selon le
/// fichier) se téléchargent depuis le mixeur, voir moodist_sounds.dart.
const ambientCatalog = <AmbientSound>[
  AmbientSound(
    id: 'rain',
    label: 'Pluie',
    assetPath: 'assets/sounds/rain.wav',
    moodistPath: 'rain/light-rain.mp3',
  ),
  AmbientSound(
    id: 'waves',
    label: 'Vagues',
    assetPath: 'assets/sounds/waves.wav',
    moodistPath: 'nature/waves.mp3',
  ),
  AmbientSound(
    id: 'forest',
    label: 'Forêt',
    assetPath: 'assets/sounds/forest.wav',
    moodistPath: 'nature/jungle.mp3',
  ),
  AmbientSound(
    id: 'fire',
    label: 'Feu de cheminée',
    assetPath: 'assets/sounds/fire.wav',
    moodistPath: 'nature/campfire.mp3',
  ),
  AmbientSound(
    id: 'wind',
    label: 'Vent',
    assetPath: 'assets/sounds/wind.wav',
    moodistPath: 'nature/wind.mp3',
  ),
  AmbientSound(
    id: 'cafe',
    label: 'Café',
    assetPath: 'assets/sounds/cafe.wav',
    moodistPath: 'places/cafe.mp3',
  ),
  AmbientSound(
    id: 'night',
    label: 'Nuit, grillons',
    assetPath: 'assets/sounds/night.wav',
    moodistPath: 'animals/crickets.mp3',
  ),
  AmbientSound(
    id: 'train',
    label: 'Train',
    assetPath: 'assets/sounds/train.wav',
    moodistPath: 'transport/inside-a-train.mp3',
  ),
];
