/// One tick of player or bot intent.
///
/// [moveDir] is -1 (left), 0 (stay) or 1 (right). [jumpPressed] and
/// [attackPressed] are edge-triggered: true only on the tick the action starts.
class FighterIntent {
  const FighterIntent({
    this.moveDir = 0,
    this.jumpPressed = false,
    this.attackPressed = false,
  });

  final int moveDir;
  final bool jumpPressed;
  final bool attackPressed;

  static const FighterIntent none = FighterIntent();
}
