import 'dart:io';

import 'package:flutter/services.dart';

/// The app's own fonts, so a word is as wide as a phone draws it (the test
/// font draws every letter 1 em wide). Icons keep the test font: their size
/// is set, not measured.
Future<void> loadAppFonts() async {
  for (final (family, files) in [
    ('IBMPlexSans', ['IBMPlexSans-Regular.ttf', 'IBMPlexSans-SemiBold.ttf']),
    (
      'IBMPlexSansHebrew',
      ['IBMPlexSansHebrew-Regular.ttf', 'IBMPlexSansHebrew-SemiBold.ttf'],
    ),
    ('SpaceGrotesk', ['SpaceGrotesk-Medium.ttf', 'SpaceGrotesk-Bold.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
