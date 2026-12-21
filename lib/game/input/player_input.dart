import 'package:flutter/services.dart';

/// Mutable input state shared by keyboard and on-screen controls.
///
/// Movement keys/buttons are held booleans; jump and attack are
/// edge-triggered and represented by monotonically increasing sequence
/// counters. The simulation converts a change in a counter into a one-tick
/// press, and the online guest serialises the same counters to the host.
class FighterInputState {
  bool keyLeft = false;
  bool keyRight = false;
  bool touchLeft = false;
  bool touchRight = false;

  int jumpSeq = 0;
  int attackSeq = 0;

  /// -1 (left), 0 (idle) or 1 (right).
  int get moveDir =>
      ((keyRight || touchRight) ? 1 : 0) - ((keyLeft || touchLeft) ? 1 : 0);

  void pressJump() => jumpSeq++;

  void pressAttack() => attackSeq++;

  void clearHeld() {
    keyLeft = false;
    keyRight = false;
    touchLeft = false;
    touchRight = false;
  }

  void reset() {
    clearHeld();
    jumpSeq = 0;
    attackSeq = 0;
  }

  /// Feeds a keyboard event. Returns true when the app consumed the key.
  bool handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) return _applyKey(event.logicalKey, true);
    if (event is KeyUpEvent) return _applyKey(event.logicalKey, false);
    // Ignore KeyRepeatEvent so holding jump/attack never auto-fires.
    return false;
  }

  bool _applyKey(LogicalKeyboardKey key, bool down) {
    if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.arrowLeft) {
      keyLeft = down;
      return true;
    }
    if (key == LogicalKeyboardKey.keyD || key == LogicalKeyboardKey.arrowRight) {
      keyRight = down;
      return true;
    }
    if (!down) {
      if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyJ) {
        return true;
      }
      return false;
    }
    if (key == LogicalKeyboardKey.space) {
      pressJump();
      return true;
    }
    if (key == LogicalKeyboardKey.keyJ) {
      pressAttack();
      return true;
    }
    return false;
  }
}
