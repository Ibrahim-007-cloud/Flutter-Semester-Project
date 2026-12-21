/// Stage definitions derived from `assets/tiles/level1.tmx` and `level2.tmx`.
class LevelDefinition {
  const LevelDefinition({
    required this.id,
    required this.displayName,
    required this.subtitle,
    required this.description,
    required this.tmxFile,
    required this.cardImage,
    required this.tileSize,
    required this.worldWidth,
    required this.worldHeight,
    required this.groundY,
    required this.accentColorValue,
  });

  /// Stable identifier stored in match documents (`level1` / `level2`).
  final String id;
  final String displayName;
  final String subtitle;
  final String description;

  /// TMX file name under `assets/tiles/` loaded through `TiledComponent.load`.
  final String tmxFile;

  /// Thumbnail artwork used by the level picker.
  final String cardImage;

  /// Native tile size of the map (16 for level1, 32 for level2).
  final double tileSize;

  final double worldWidth;
  final double worldHeight;

  /// Top edge of the Tiled `Collision` layer `ground` object.
  final double groundY;

  final int accentColorValue;

  /// Level-2 uses 2x tiles/sprites/world size, so simulation constants are
  /// multiplied by this factor to keep gameplay identical on both stages.
  double get scale => tileSize / 16.0;

  double get spawnP1X => worldWidth * 0.24;
  double get spawnP2X => worldWidth * 0.76;

  /// Small side margin so fighters never overlap the map border.
  double get sideMargin => tileSize;
}

const List<LevelDefinition> kLevels = [
  LevelDefinition(
    id: 'level1',
    displayName: 'Autumn Grove',
    subtitle: 'Level 1 · 960 × 480',
    description: 'A moonlit clearing ringed by autumn trees.',
    tmxFile: 'level1.tmx',
    cardImage: 'assets/images/background_0.png',
    tileSize: 16,
    worldWidth: 960,
    worldHeight: 480,
    groundY: 432,
    accentColorValue: 0xFFF2A65A,
  ),
  LevelDefinition(
    id: 'level2',
    displayName: 'Mossy Ruins',
    subtitle: 'Level 2 · 1920 × 960',
    description: 'An overgrown shrine deep in the emerald wilds.',
    tmxFile: 'level2.tmx',
    cardImage: 'assets/images/background_2.png',
    tileSize: 32,
    worldWidth: 1920,
    worldHeight: 960,
    groundY: 864,
    accentColorValue: 0xFF4CC9A0,
  ),
];

LevelDefinition levelDefinition(String? id) {
  for (final level in kLevels) {
    if (level.id == id) return level;
  }
  return kLevels.first;
}
