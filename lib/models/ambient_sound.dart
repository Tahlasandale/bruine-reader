/// Un son d'ambiance en boucle. Le fichier est cherché dans assets/sounds/
/// sous [assetPath] ; tant qu'il n'est pas déposé (voir README, section
/// « Ajouter les sons »), l'activation échoue proprement et l'UI le signale.
class AmbientSound {
  final String id;
  final String label;
  final String assetPath;
  const AmbientSound({
    required this.id,
    required this.label,
    required this.assetPath,
  });
}

/// Catalogue de départ. Les boucles WAV sont générées par
/// tools/generate_sounds.py (non versionnées, régénérées en CI) ;
/// remplaçables en local par de vraies boucles Moodist
/// (https://github.com/remvze/moodist, sons Pixabay/CC0, vérifier chaque
/// fichier) converties en WAV sans couture audible, mêmes noms.
const ambientCatalog = <AmbientSound>[
  AmbientSound(id: 'rain', label: 'Pluie', assetPath: 'assets/sounds/rain.wav'),
  AmbientSound(
    id: 'waves',
    label: 'Vagues',
    assetPath: 'assets/sounds/waves.wav',
  ),
  AmbientSound(
    id: 'forest',
    label: 'Forêt',
    assetPath: 'assets/sounds/forest.wav',
  ),
  AmbientSound(
    id: 'fire',
    label: 'Feu de cheminée',
    assetPath: 'assets/sounds/fire.wav',
  ),
  AmbientSound(id: 'wind', label: 'Vent', assetPath: 'assets/sounds/wind.wav'),
  AmbientSound(id: 'cafe', label: 'Café', assetPath: 'assets/sounds/cafe.wav'),
  AmbientSound(
    id: 'night',
    label: 'Nuit, grillons',
    assetPath: 'assets/sounds/night.wav',
  ),
  AmbientSound(
    id: 'train',
    label: 'Train',
    assetPath: 'assets/sounds/train.wav',
  ),
];
