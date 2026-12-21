import 'package:flutter_projects/app.dart';
import 'package:flutter_projects/core/app_theme.dart';
import 'package:flutter_projects/core/pixel_ui.dart';
import 'package:flutter_projects/data/character_definitions.dart';
import 'package:flutter_projects/game/rendering/arena_game.dart';
import 'package:flutter_projects/widgets/match_hud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ArenaHudState _hudState({
  String p1Name = 'Nova',
  String p2Name = 'Knight Medium',
  CharacterId p1Character = CharacterId.knight,
  CharacterId p2Character = CharacterId.skeleton,
  int p1Health = 80,
  int p2Health = 35,
  int p1MaxHealth = 100,
  int p2MaxHealth = 110,
  int round = 2,
  int elapsedSeconds = 75,
  int? countdownSeconds,
  bool waitingForOpponent = false,
  bool fightBanner = false,
  bool paused = false,
  bool resultVisible = false,
  int? winnerPlayerNumber,
  String? finishReason,
  int localPlayerNumber = 1,
  String? errorMessage,
}) {
  return ArenaHudState(
    p1Name: p1Name,
    p2Name: p2Name,
    p1Character: p1Character,
    p2Character: p2Character,
    p1Health: p1Health,
    p2Health: p2Health,
    p1MaxHealth: p1MaxHealth,
    p2MaxHealth: p2MaxHealth,
    round: round,
    elapsedSeconds: elapsedSeconds,
    countdownSeconds: countdownSeconds,
    waitingForOpponent: waitingForOpponent,
    fightBanner: fightBanner,
    paused: paused,
    resultVisible: resultVisible,
    winnerPlayerNumber: winnerPlayerNumber,
    finishReason: finishReason,
    localPlayerNumber: localPlayerNumber,
    errorMessage: errorMessage,
  );
}

void main() {
  testWidgets('startup error screen explains a Firebase initialisation failure',
      (tester) async {
    await tester.pumpWidget(
      const PixelBladesApp(
        initializationError: 'Unsupported platform: linux',
      ),
    );
    await tester.pump();

    expect(find.text('PIXEL BLADES'), findsOneWidget);
    expect(find.text('FIREBASE COULD NOT START'), findsOneWidget);
    expect(find.textContaining('Unsupported platform: linux'), findsOneWidget);
    expect(find.textContaining('FIREBASE_SETUP.md'), findsOneWidget);
  });

  testWidgets('PixelButton fires only when enabled', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Column(
            children: [
              PixelButton(label: 'START MATCH', onPressed: () => taps++),
              const PixelButton(label: 'LOCKED', onPressed: null),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('START MATCH'));
    await tester.pump();
    expect(taps, 1);

    await tester.tap(find.text('LOCKED'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('MatchHud shows fighters, health, round and clock',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: MatchHud(state: _hudState(), pauseEnabled: false)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('NOVA'), findsOneWidget);
    expect(find.text('KNIGHT MEDIUM'), findsOneWidget);
    expect(find.text('80 / 100 HP'), findsOneWidget);
    expect(find.text('35 / 110 HP'), findsOneWidget);
    expect(find.text('ROUND 2'), findsOneWidget);
    expect(find.text('1:15'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('P2'), findsOneWidget);
  });

  testWidgets('MatchHud marks the local guest as YOU on the right bar',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MatchHud(
            state: _hudState(
              localPlayerNumber: 2,
              p2Health: 0,
              resultVisible: true,
              winnerPlayerNumber: 1,
              finishReason: 'ko',
            ),
            pauseEnabled: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('P1'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('0 / 110 HP'), findsOneWidget);
    // Online play never shows a pause button.
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
  });

  testWidgets('MatchHud exposes the offline pause control', (tester) async {
    var pausedTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MatchHud(state: _hudState(), onPause: () => pausedTaps++),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    expect(pausedTaps, 1);
  });

  testWidgets('ArenaMessageOverlay renders title, footer and actions',
      (tester) async {
    var rematches = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ArenaMessageOverlay(
            title: 'VICTORY',
            subtitle: 'K.O.! Knight Medium is down.',
            titleColor: AppColors.gold,
            icon: '*',
            footer: const Text('Result recorded'),
            actions: [
              PixelButton(
                label: 'REMATCH',
                style: PixelButtonStyle.primary,
                onPressed: () => rematches++,
              ),
              PixelButton(label: 'MAIN MENU', onPressed: () {}),
            ],
          ),
        ),
      ),
    );

    expect(find.text('VICTORY'), findsOneWidget);
    expect(find.text('K.O.! Knight Medium is down.'), findsOneWidget);
    expect(find.text('Result recorded'), findsOneWidget);

    await tester.tap(find.text('REMATCH'));
    await tester.pump();
    expect(rematches, 1);
  });

  testWidgets('CountdownBanner and FightBanner show their text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: Stack(
            children: [
              CountdownBanner(seconds: 3),
              FightBanner(),
            ],
          ),
        ),
      ),
    );

    expect(find.text('3'), findsOneWidget);
    expect(find.text('FIGHT!'), findsOneWidget);
  });
}
