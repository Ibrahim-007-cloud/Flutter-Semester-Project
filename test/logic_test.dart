import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_projects/core/app_theme.dart';
import 'package:flutter_projects/core/arena_result_view.dart';
import 'package:flutter_projects/core/formatters.dart';
import 'package:flutter_projects/data/character_definitions.dart';
import 'package:flutter_projects/game/input/player_input.dart';
import 'package:flutter_projects/game/rendering/arena_game.dart';
import 'package:flutter_projects/models/online_match.dart';
import 'package:flutter_projects/services/auth_service.dart';
import 'package:flutter_projects/services/stats_service.dart';
import 'package:flutter_test/flutter_test.dart';

ArenaHudState _finishedHud({
  required int? winnerPlayerNumber,
  required String? finishReason,
  int localPlayerNumber = 1,
}) {
  return ArenaHudState(
    p1Name: 'Nova',
    p2Name: 'Rex',
    p1Character: CharacterId.knight,
    p2Character: CharacterId.warrior,
    p1Health: 0,
    p2Health: 40,
    p1MaxHealth: 100,
    p2MaxHealth: 110,
    round: 1,
    elapsedSeconds: 42,
    countdownSeconds: null,
    waitingForOpponent: false,
    fightBanner: false,
    paused: false,
    resultVisible: true,
    winnerPlayerNumber: winnerPlayerNumber,
    finishReason: finishReason,
    localPlayerNumber: localPlayerNumber,
    errorMessage: null,
  );
}

void main() {
  group('AuthValidators', () {
    test('username requires 3-20 safe characters', () {
      expect(AuthValidators.username('  Nova_1  '), isNull);
      expect(AuthValidators.username('ab'), isNotNull);
      expect(AuthValidators.username('a' * 21), isNotNull);
      expect(AuthValidators.username('bad-name'), isNotNull);
      expect(AuthValidators.username('Knight 7'), isNull);
    });

    test('email and passwords are validated', () {
      expect(AuthValidators.email('pilot@example.com'), isNull);
      expect(AuthValidators.email('not-an-email'), isNotNull);
      expect(AuthValidators.email('  '), isNotNull);

      expect(AuthValidators.password('abc12345'), isNull);
      expect(AuthValidators.password('short1'), isNotNull);
      expect(AuthValidators.password('abcdefgh'), isNotNull);
      expect(AuthValidators.password('12345678'), isNotNull);
      expect(AuthValidators.confirmPassword('abc12345', 'abc12345'), isNull);
      expect(AuthValidators.confirmPassword('abc12345', 'different1'), isNotNull);
    });
  });

  group('Formatters', () {
    test('clock and elapsed formatting clamp negative values', () {
      expect(formatClock(0), '0:00');
      expect(formatClock(75), '1:15');
      expect(formatClock(600), '10:00');
      expect(formatClock(-5), '0:00');
      expect(formatElapsed(const Duration(seconds: 7)), '0:07');
    });

    test('win rate shows a dash before any match', () {
      expect(formatWinRate(0, 0), '—');
      expect(formatWinRate(2, 4), '50%');
      expect(formatWinRate(3, 3), '100%');
    });

    test('dates format without throwing', () {
      expect(formatDate(null), '—');
      expect(formatDateTime(null), '—');
      expect(formatDate(DateTime(2026, 3, 9)), contains('2026'));
      expect(formatDateTime(DateTime(2026, 3, 9, 14, 5)), contains('14:05'));
    });
  });

  group('describeArenaResult', () {
    test('local knockout win', () {
      final view = describeArenaResult(
        _finishedHud(winnerPlayerNumber: 1, finishReason: 'ko'),
        opponentName: 'Rex',
      );
      expect(view.title, 'VICTORY');
      expect(view.isWin, isTrue);
      expect(view.isForfeit, isFalse);
      expect(view.subtitle, contains('Rex'));
    });

    test('forfeit victories distinguish leaving and disconnecting', () {
      final left = describeArenaResult(
        _finishedHud(winnerPlayerNumber: 1, finishReason: 'opponent_left'),
        opponentName: 'Rex',
      );
      expect(left.title, 'VICTORY');
      expect(left.isForfeit, isTrue);
      expect(left.subtitle, contains('left the match'));

      final dropped = describeArenaResult(
        _finishedHud(winnerPlayerNumber: 1, finishReason: 'opponent_disconnected'),
        opponentName: 'Rex',
      );
      expect(dropped.isForfeit, isTrue);
      expect(dropped.subtitle, contains('disconnected'));
    });

    test('guest sees victory when player 2 wins', () {
      final view = describeArenaResult(
        _finishedHud(
          winnerPlayerNumber: 2,
          finishReason: 'ko',
          localPlayerNumber: 2,
        ),
        opponentName: 'Nova',
      );
      expect(view.title, 'VICTORY');
      expect(view.isWin, isTrue);
    });

    test('knockout and forfeit defeats', () {
      final ko = describeArenaResult(
        _finishedHud(winnerPlayerNumber: 2, finishReason: 'ko'),
        opponentName: 'Rex',
      );
      expect(ko.title, 'DEFEAT');
      expect(ko.isWin, isFalse);
      expect(ko.subtitle, contains('K.O.'));
      expect(ko.subtitle, contains('Rex'));

      final forfeit = describeArenaResult(
        _finishedHud(winnerPlayerNumber: 2, finishReason: 'opponent_disconnected'),
        opponentName: 'Rex',
      );
      expect(forfeit.title, 'DEFEAT');
      expect(forfeit.isForfeit, isTrue);
      expect(forfeit.subtitle, contains('forfeit'));
    });

    test('draw has no winner', () {
      final view = describeArenaResult(
        _finishedHud(winnerPlayerNumber: null, finishReason: 'draw'),
        opponentName: 'Rex',
      );
      expect(view.title, 'DRAW');
      expect(view.isDraw, isTrue);
      expect(view.isWin, isFalse);
      expect(view.isForfeit, isFalse);
    });
  });

  group('FighterInputState', () {
    KeyDownEvent down(LogicalKeyboardKey key) => KeyDownEvent(
          logicalKey: key,
          physicalKey: PhysicalKeyboardKey.keyA,
          timeStamp: Duration.zero,
        );
    KeyUpEvent up(LogicalKeyboardKey key) => KeyUpEvent(
          logicalKey: key,
          physicalKey: PhysicalKeyboardKey.keyA,
          timeStamp: Duration.zero,
        );
    KeyRepeatEvent repeat(LogicalKeyboardKey key) => KeyRepeatEvent(
          logicalKey: key,
          physicalKey: PhysicalKeyboardKey.keyA,
          timeStamp: Duration.zero,
        );

    test('maps movement keys and edge-triggered action keys', () {
      final input = FighterInputState();
      expect(input.moveDir, 0);

      expect(input.handleKeyEvent(down(LogicalKeyboardKey.keyA)), isTrue);
      expect(input.moveDir, -1);
      expect(input.handleKeyEvent(down(LogicalKeyboardKey.arrowRight)), isTrue);
      expect(input.moveDir, 0);
      expect(input.handleKeyEvent(up(LogicalKeyboardKey.keyA)), isTrue);
      expect(input.moveDir, 1);

      final jumpsBefore = input.jumpSeq;
      final attacksBefore = input.attackSeq;
      expect(input.handleKeyEvent(down(LogicalKeyboardKey.space)), isTrue);
      expect(input.handleKeyEvent(down(LogicalKeyboardKey.keyJ)), isTrue);
      expect(input.jumpSeq, jumpsBefore + 1);
      expect(input.attackSeq, attacksBefore + 1);

      // Key repeat must not auto-fire actions.
      expect(input.handleKeyEvent(repeat(LogicalKeyboardKey.space)), isFalse);
      expect(input.jumpSeq, jumpsBefore + 1);

      // Unrelated keys are ignored.
      expect(input.handleKeyEvent(down(LogicalKeyboardKey.keyQ)), isFalse);

      input.clearHeld();
      expect(input.moveDir, 0);
    });

    test('touch and keyboard directions cancel and combine', () {
      final input = FighterInputState()
        ..touchLeft = true
        ..keyLeft = true;
      expect(input.moveDir, -1);
      input.touchRight = true;
      expect(input.moveDir, 0);
      input
        ..keyLeft = false
        ..touchLeft = false;
      expect(input.moveDir, 1);
    });
  });

  group('OnlineMatch model', () {
    Map<String, dynamic> validMap() => {
          'playerUids': ['host-1', 'guest-2'],
          'players': {
            'host-1': {
              'uid': 'host-1',
              'username': 'Nova',
              'characterId': 'knight',
              'playerNumber': 1,
            },
            'guest-2': {
              'uid': 'guest-2',
              'username': 'Rex',
              'characterId': 'warrior',
              'playerNumber': 2,
            },
          },
          'levelId': 'level2',
          'round': 3,
          'status': 'ready',
          'winnerUid': null,
          'loserUid': null,
          'finishReason': null,
          'finishedAt': DateTime.utc(2026, 1, 2, 3, 4),
        };

    test('parses roles, players and round state', () {
      final match = OnlineMatch.fromMap('match-1', validMap())!;
      expect(match.id, 'match-1');
      expect(match.hostUid, 'host-1');
      expect(match.guestUid, 'guest-2');
      expect(match.isHost('host-1'), isTrue);
      expect(match.isHost('guest-2'), isFalse);
      expect(match.isGuest('guest-2'), isTrue);
      expect(match.opponentUidOf('host-1'), 'guest-2');
      expect(match.opponentUidOf('guest-2'), 'host-1');
      expect(match.player('guest-2')!.username, 'Rex');
      expect(match.player('guest-2')!.characterId, 'warrior');
      expect(match.levelId, 'level2');
      expect(match.round, 3);
      expect(match.isFinished, isFalse);
      expect(match.isAbandoned, isFalse);
      expect(match.finishedAt, DateTime.utc(2026, 1, 2, 3, 4));
    });

    test('rejects malformed documents', () {
      final missingUid = validMap()..['playerUids'] = ['host-1'];
      expect(OnlineMatch.fromMap('m', missingUid), isNull);

      final missingGuest = validMap();
      (missingGuest['players'] as Map<String, dynamic>).remove('guest-2');
      expect(OnlineMatch.fromMap('m', missingGuest), isNull);

      final noPlayers = validMap()..['players'] = 'oops';
      expect(OnlineMatch.fromMap('m', noPlayers), isNull);
    });

    test('recognises finished and abandoned states', () {
      final finished = validMap()
        ..['status'] = 'finished'
        ..['winnerUid'] = 'host-1'
        ..['loserUid'] = 'guest-2'
        ..['finishReason'] = 'ko';
      final parsed = OnlineMatch.fromMap('m', finished)!;
      expect(parsed.isFinished, isTrue);
      expect(parsed.winnerUid, 'host-1');
      expect(parsed.loserUid, 'guest-2');
      expect(parsed.finishReason, 'ko');

      final abandoned = validMap()..['status'] = 'abandoned';
      expect(OnlineMatch.fromMap('m', abandoned)!.isAbandoned, isTrue);
    });
  });

  group('OfflineReport', () {
    test('toMap matches the Firestore matchReports whitelist', () {
      const report = OfflineReport(
        reportId: 'uid-1_session_r1',
        uid: 'uid-1',
        result: 'win',
        difficulty: 'hard',
        playerCharacter: CharacterId.skeleton,
        opponentCharacter: CharacterId.warrior,
        levelId: 'level2',
      );
      final map = report.toMap();
      expect(
        map.keys.toSet(),
        {
          'reporterUid',
          'playerUid',
          'mode',
          'result',
          'difficulty',
          'playerCharacter',
          'opponentCharacter',
          'levelId',
        },
      );
      expect(map['reporterUid'], 'uid-1');
      expect(map['playerUid'], 'uid-1');
      expect(map['mode'], 'offline');
      expect(map['result'], 'win');
      expect(map['difficulty'], 'hard');
      expect(map['playerCharacter'], 'skeleton');
      expect(map['opponentCharacter'], 'warrior');
      expect(map['levelId'], 'level2');
    });
  });

  group('Firebase backend configuration', () {
    test('firebase.json wires Firestore rules, indexes and functions', () {
      final config = jsonDecode(File('firebase.json').readAsStringSync())
          as Map<String, dynamic>;
      final firestore = config['firestore'] as Map<String, dynamic>;
      expect(firestore['rules'], 'firestore.rules');
      expect(firestore['indexes'], 'firestore.indexes.json');
      expect(File('firestore.rules').existsSync(), isTrue);
      expect(File('firestore.indexes.json').existsSync(), isTrue);

      final functions = config['functions'] as List<dynamic>;
      final source = (functions.first as Map<String, dynamic>)['source'];
      expect(source, 'functions');
      expect(File('functions/index.js').existsSync(), isTrue);
      expect(File('functions/package.json').existsSync(), isTrue);
      // Existing FlutterFire CLI configuration must be preserved.
      expect(config['flutter'], isA<Map<String, dynamic>>());
    });

    test('indexes cover the matchmaking candidate query', () {
      final indexes = jsonDecode(
        File('firestore.indexes.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final list = indexes['indexes'] as List<dynamic>;
      final matchmaking = list
          .cast<Map<String, dynamic>>()
          .where((index) => index['collectionGroup'] == 'matchmaking')
          .toList();
      expect(matchmaking, isNotEmpty);
      final fields = (matchmaking.first['fields'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map((field) => '${field['fieldPath']}:${field['order']}')
          .toList();
      expect(fields, ['status:ASCENDING', 'updatedAt:ASCENDING']);
    });

    test('rules and functions keep the trusted-backend guards', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules, contains("rules_version = '2';"));
      expect(rules, contains('match /statLedger/{entryId}'));
      expect(rules, contains('match /matchReports/{reportId}'));
      expect(rules, contains('affectedKeys().hasOnly([\'username\'])'));
      expect(rules, contains('getAfter('));

      final functions = File('functions/index.js').readAsStringSync();
      expect(functions, contains('onOnlineMatchFinished'));
      expect(functions, contains('onOfflineReportCreated'));
      expect(functions, contains('statLedger'));
      expect(functions, contains('runTransaction'));
    });
  });

  test('app theme exposes the pixel-art palette', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.gold);
  });
}
