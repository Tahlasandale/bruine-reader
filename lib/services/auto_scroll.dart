/// Décision d'auto-scroll de l'écran de lecture, logique pure testable.
///
/// Principe : on ne recentre pas à chaque phrase. Tant que la phrase en
/// cours est dans la zone confortable de l'écran (ni collée en haut, ni
/// trop près du bas), on ne bouge pas. Sinon on défile en douceur pour
/// la placer vers le tiers supérieur, là où l'œil la retrouve sans
/// chercher, avec la suite du texte visible en dessous.
class AutoScrollPolicy {
  const AutoScrollPolicy({
    this.comfortTopFraction = 0.12,
    this.comfortBottomFraction = 0.72,
    this.targetTopFraction = 0.30,
  });

  /// En dessous de cette fraction de la hauteur visible, la phrase est
  /// trop haute : on défile.
  final double comfortTopFraction;

  /// Si le bas de la phrase dépasse cette fraction, elle est trop basse
  /// (la suite n'est plus visible) : on défile.
  final double comfortBottomFraction;

  /// Position visée du haut de la phrase après défilement.
  final double targetTopFraction;

  /// [itemTop] et [itemHeight] sont relatifs au haut de la zone visible
  /// (itemTop peut être négatif si la phrase est au-dessus de l'écran).
  /// Retourne le delta à ajouter à l'offset de défilement actuel,
  /// ou null s'il ne faut pas défiler.
  double? scrollDelta({
    required double itemTop,
    required double itemHeight,
    required double viewportHeight,
    bool force = false,
  }) {
    if (viewportHeight <= 0) return null;
    final itemBottom = itemTop + itemHeight;
    final comfortable =
        itemTop >= viewportHeight * comfortTopFraction &&
        itemBottom <= viewportHeight * comfortBottomFraction;
    if (comfortable && !force) return null;
    final delta = itemTop - viewportHeight * targetTopFraction;
    // Déplacement insignifiant : ne pas animer pour rien.
    if (delta.abs() < 4 && !force) return null;
    return delta;
  }

  /// Estimation d'offset quand la phrase cible n'est pas encore construite
  /// (saut lointain dans un long chapitre) : proportion dans le chapitre,
  /// à affiner ensuite une fois l'élément rendu.
  double estimatedOffset({
    required int index,
    required int itemCount,
    required double maxScrollExtent,
  }) {
    if (itemCount <= 1 || maxScrollExtent <= 0) return 0;
    final fraction = (index / (itemCount - 1)).clamp(0.0, 1.0);
    return fraction * maxScrollExtent;
  }
}
