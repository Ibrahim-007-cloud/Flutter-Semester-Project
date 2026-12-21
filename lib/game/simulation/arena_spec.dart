import '../../data/level_definitions.dart';

/// World-space combat area derived from the selected Tiled level.
class ArenaSpec {
  const ArenaSpec({
    required this.width,
    required this.height,
    required this.groundY,
    required this.scale,
    required this.minX,
    required this.maxX,
    required this.spawnP1X,
    required this.spawnP2X,
  });

  factory ArenaSpec.fromLevel(LevelDefinition level) {
    return ArenaSpec(
      width: level.worldWidth,
      height: level.worldHeight,
      groundY: level.groundY,
      scale: level.scale,
      minX: level.sideMargin,
      maxX: level.worldWidth - level.sideMargin,
      spawnP1X: level.spawnP1X,
      spawnP2X: level.spawnP2X,
    );
  }

  final double width;
  final double height;

  /// Y coordinate of the walkable floor (feet position).
  final double groundY;

  /// 1.0 on level1 (16 px tiles), 2.0 on level2 (32 px tiles).
  final double scale;

  /// Left/right limits where a fighter's feet centre may stand.
  final double minX;
  final double maxX;

  final double spawnP1X;
  final double spawnP2X;
}
