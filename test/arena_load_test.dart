import 'package:flame/components.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flutter_projects/data/level_definitions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every arena map and its images load', (tester) async {
    await tester.runAsync(() async {
      for (final level in kLevels) {
        final arena = await TiledComponent.load(
          level.tmxFile,
          Vector2.all(level.tileSize),
        );
        final map = arena.tileMap.map;
        expect(map.width * level.tileSize, level.worldWidth);
        expect(map.height * level.tileSize, level.worldHeight);
      }
    });
  });
}
