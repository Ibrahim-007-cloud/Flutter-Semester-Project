import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_tiled/flame_tiled.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const MyGame());
}

class MyGame extends StatelessWidget {
  const MyGame({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: GameWidget(game: PixelFighterGame()),
      ),
    );
  }
}

class PixelFighterGame extends FlameGame with KeyboardEvents {
  static const bool showDebugHitboxes = false;

  late final PlayerComponent player;
  double worldWidth = 960;
  double worldHeight = 480;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    final mapComponent = await TiledComponent.load(
      'level1.tmx',
      Vector2.all(16), // matches tilewidth="16" tileheight="16"
      priority: 0,
    );
    world.add(mapComponent);

    final tiledMap = mapComponent.tileMap.map;
    worldWidth = (tiledMap.width * tiledMap.tileWidth).toDouble();
    worldHeight = (tiledMap.height * tiledMap.tileHeight).toDouble();

    // Scale viewport to fit the full 960x480 map cleanly without black cropping
    camera = CameraComponent.withFixedResolution(
      world: world,
      width: worldWidth,
      height: worldHeight,
    );
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewfinder.position = Vector2.zero();
    add(camera);

    final collisionLayer =
        mapComponent.tileMap.getLayer<ObjectGroup>('Collision');

    final groundRects = <Rect>[];
    double? groundTopY;

    if (collisionLayer != null) {
      for (final obj in collisionLayer.objects) {
        final tag =
            (obj.class_.isNotEmpty ? obj.class_ : obj.type).toLowerCase();
        final isGround =
            tag == 'ground' ||
            obj.name.toLowerCase() == 'ground' ||
            collisionLayer.objects.length == 1;

        if (isGround) {
          final rect = Rect.fromLTWH(obj.x, obj.y, obj.width, obj.height);
          groundRects.add(rect);
          if (groundTopY == null || obj.y < groundTopY) {
            groundTopY = obj.y;
          }
        }
      }
    }

    if (showDebugHitboxes) {
      for (final rect in groundRects) {
        world.add(
          RectangleComponent(
            position: Vector2(rect.left, rect.top),
            size: Vector2(rect.width, rect.height),
            paint: Paint()
              ..color = const Color(0x55FF0000)
              ..style = PaintingStyle.fill,
            priority: 20,
          ),
        );
        world.add(
          RectangleComponent(
            position: Vector2(rect.left, rect.top),
            size: Vector2(rect.width, 2),
            paint: Paint()..color = const Color(0xFFFFFF00),
            priority: 21,
          ),
        );
      }
    }

    final fallbackY = groundTopY ?? (worldHeight * 0.75);
    final spawnY = (groundTopY != null ? groundTopY - 96 : fallbackY - 96)
        .clamp(32.0, fallbackY - 4.0);

    player = PlayerComponent(
      startPosition: Vector2(120, spawnY),
      groundRects: groundRects,
      fallbackGroundY: fallbackY,
      worldWidth: worldWidth,
    )..priority = 10;

    world.add(player);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (worldWidth > 0 && worldHeight > 0) {
      final scaleX = size.x / worldWidth;
      final scaleY = size.y / worldHeight;
      final fitZoom = scaleX < scaleY ? scaleX : scaleY;
      if (fitZoom > 0) {
        camera.viewfinder.zoom = fitZoom;
      }
    }
  }

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    final moveLeft =
        keysPressed.contains(LogicalKeyboardKey.arrowLeft) ||
        keysPressed.contains(LogicalKeyboardKey.keyA);
    final moveRight =
        keysPressed.contains(LogicalKeyboardKey.arrowRight) ||
        keysPressed.contains(LogicalKeyboardKey.keyD);

    if (moveLeft && !moveRight) {
      player.moveDir = -1;
    } else if (moveRight && !moveLeft) {
      player.moveDir = 1;
    } else {
      player.moveDir = 0;
    }

    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space ||
          event.logicalKey == LogicalKeyboardKey.arrowUp) {
        player.triggerJump();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyJ ||
          event.logicalKey == LogicalKeyboardKey.keyZ) {
        player.triggerAttackCombo();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyK ||
          event.logicalKey == LogicalKeyboardKey.keyX) {
        player.triggerComboAttackDirect();
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }
}

enum AttackStage { none, attack1, attack2 }

class PlayerComponent extends SpriteAnimationComponent
    with HasGameReference<PixelFighterGame> {
  PlayerComponent({
    required Vector2 startPosition,
    required this.groundRects,
    required this.fallbackGroundY,
    required this.worldWidth,
  }) : super(
          size: Vector2(64, 64),
          position: startPosition,
          anchor: Anchor.bottomLeft,
        );

  final List<Rect> groundRects;
  final double fallbackGroundY;
  final double worldWidth;

  final double footPadding = 0;

  double moveDir = 0;
  double velocityY = 0;
  final double moveSpeed = 220;
  final double gravity = 1000;
  final double jumpImpulse = -460;

  bool isGrounded = false;
  bool facingLeft = false;

  AttackStage attackStage = AttackStage.none;
  bool _comboQueued = false;
  double _comboWindowTimer = 0;
  static const double _comboWindowDuration = 0.35;

  late final SpriteAnimation idleAnim;
  late final SpriteAnimation runAnim;
  late final SpriteAnimation jumpAnim;
  late final SpriteAnimation attack1Anim;
  late final SpriteAnimation attack2Anim;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    final idleImg = await game.images.load('player_idle.png');
    final runImg = await game.images.load('player_run.png');
    final jumpImg = await game.images.load('player_jump.png');
    final attack1Img = await game.images.load('player_attack.png');
    final attack2Img = await game.images.load('player_attack2.png');

    idleAnim = SpriteAnimation.fromFrameData(
      idleImg,
      SpriteAnimationData.sequenced(
        amount: 6, // change if player_idle.png has a different frame count
        stepTime: 0.14,
        textureSize: Vector2(idleImg.width / 6, idleImg.height.toDouble()),
        loop: true,
      ),
    );

    runAnim = SpriteAnimation.fromFrameData(
      runImg,
      SpriteAnimationData.sequenced(
        amount: 6,
        stepTime: 0.12,
        textureSize: Vector2(runImg.width / 6, runImg.height.toDouble()),
        loop: true,
      ),
    );

    jumpAnim = SpriteAnimation.fromFrameData(
      jumpImg,
      SpriteAnimationData.sequenced(
        amount: 6,
        stepTime: 0.12,
        textureSize: Vector2(jumpImg.width / 6, jumpImg.height.toDouble()),
        loop: false,
      ),
    );

    attack1Anim = SpriteAnimation.fromFrameData(
      attack1Img,
      SpriteAnimationData.sequenced(
        amount: 6,
        stepTime: 0.08,
        textureSize: Vector2(attack1Img.width / 6, attack1Img.height.toDouble()),
        loop: false,
      ),
    );

    attack2Anim = SpriteAnimation.fromFrameData(
      attack2Img,
      SpriteAnimationData.sequenced(
        amount: 6,
        stepTime: 0.08,
        textureSize: Vector2(attack2Img.width / 6, attack2Img.height.toDouble()),
        loop: false,
      ),
    );

    animation = idleAnim;
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (PixelFighterGame.showDebugHitboxes) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.x, size.y),
        Paint()
          ..color = const Color(0xFF00FF00)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void triggerJump() {
    if (!isGrounded) return;
    isGrounded = false;
    attackStage = AttackStage.none;
    _comboQueued = false;
    _comboWindowTimer = 0;
    velocityY = jumpImpulse;
    animation = jumpAnim;
    animationTicker?.reset();
  }

  /// J / Z: starts attack1, or queues combo attack2 if pressed again in time.
  void triggerAttackCombo() {
    if (attackStage == AttackStage.none) {
      _startAttack(AttackStage.attack1);
    } else if (attackStage == AttackStage.attack1) {
      _comboQueued = true;
    }
  }

  /// K / X: directly fires combo attack2.
  void triggerComboAttackDirect() {
    _comboQueued = false;
    _startAttack(AttackStage.attack2);
  }

  void _startAttack(AttackStage stage) {
    attackStage = stage;
    _comboWindowTimer = 0;
    animation = stage == AttackStage.attack1 ? attack1Anim : attack2Anim;
    animationTicker?.reset();
  }

  @override
  void update(double dt) {
    super.update(dt);

    // Horizontal movement + facing flip (slow down slightly mid-combo)
    final speedMultiplier = attackStage == AttackStage.none ? 1.0 : 0.35;
    if (moveDir != 0) {
      position.x += moveDir * moveSpeed * speedMultiplier * dt;
      final shouldFaceLeft = moveDir < 0;
      if (shouldFaceLeft != facingLeft) {
        facingLeft = shouldFaceLeft;
        flipHorizontallyAroundCenter();
      }
    }
    position.x = position.x.clamp(0, worldWidth - size.x);

    // Vertical gravity & landing on Tiled 'ground' rectangle
    velocityY += gravity * dt;
    position.y += velocityY * dt;

    final footX = position.x + (size.x * 0.5);
    double? activeGroundTop;

    for (final rect in groundRects) {
      final withinX = footX >= rect.left && footX <= rect.right;
      if (withinX && velocityY >= 0 && position.y >= rect.top) {
        if (activeGroundTop == null || rect.top < activeGroundTop) {
          activeGroundTop = rect.top;
        }
      }
    }

    if (activeGroundTop != null) {
      position.y = activeGroundTop + footPadding;
      velocityY = 0;
      isGrounded = true;
    } else if (groundRects.isEmpty &&
        velocityY >= 0 &&
        position.y >= fallbackGroundY) {
      position.y = fallbackGroundY + footPadding;
      velocityY = 0;
      isGrounded = true;
    } else {
      isGrounded = false;
    }

    // Combo attack state machine
    if (attackStage != AttackStage.none) {
      final finished = animationTicker?.done() ?? false;
      if (finished) {
        if (attackStage == AttackStage.attack1 && _comboQueued) {
          _comboQueued = false;
          _startAttack(AttackStage.attack2);
        } else if (attackStage == AttackStage.attack1 &&
            _comboWindowTimer < _comboWindowDuration) {
          _comboWindowTimer += dt;
        } else {
          attackStage = AttackStage.none;
          _comboQueued = false;
          _comboWindowTimer = 0;
        }
      }
    }

    // Animation state priority
    if (attackStage == AttackStage.attack1) {
      if (animation != attack1Anim) animation = attack1Anim;
    } else if (attackStage == AttackStage.attack2) {
      if (animation != attack2Anim) animation = attack2Anim;
    } else if (!isGrounded) {
      if (animation != jumpAnim) animation = jumpAnim;
    } else if (moveDir != 0) {
      if (animation != runAnim) animation = runAnim;
    } else {
      if (animation != idleAnim) animation = idleAnim;
    }
  }
}