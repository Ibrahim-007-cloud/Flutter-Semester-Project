import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? initializationError;
  try {
    // Uses the per-platform options generated for the `tekken-260cb` project.
    // On the web the Firebase JS SDK bundles (firebase_core_web) are loaded
    // automatically by this call, so no <script> tags are required in
    // web/index.html.
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error) {
    // Shown on the startup error screen with configuration hints instead of
    // crashing with a blank window.
    initializationError = error;
  }

  runApp(PixelBladesApp(initializationError: initializationError));
}
