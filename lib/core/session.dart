import 'package:material_ui/material_ui.dart';

import '../data/character_definitions.dart';

/// In-memory session preferences (kept for the lifetime of the app process).
///
/// The favorite fighter is used by online matchmaking and as the default pick
/// on the offline setup screen. It is intentionally not stored in Firestore
/// because the security rules keep user profiles immutable apart from stats
/// updates made by the trusted backend.
class AppSession {
  AppSession._();

  static final ValueNotifier<CharacterId> selectedCharacter =
      ValueNotifier<CharacterId>(CharacterId.knight);

  static void reset() {
    selectedCharacter.value = CharacterId.knight;
  }
}
