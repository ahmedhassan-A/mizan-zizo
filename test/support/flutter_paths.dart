import 'dart:io';

/// Path to the Material icon font in the Flutter SDK running the tests.
/// Uses FLUTTER_ROOT (set by `flutter test`), not a machine-specific path.
String materialIconsPath() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) {
    throw StateError('FLUTTER_ROOT is not set; run tests via `flutter test`.');
  }
  return '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
}
