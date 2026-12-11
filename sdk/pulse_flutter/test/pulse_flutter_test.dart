import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  test('pulseSdkVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match?.group(1), pulseSdkVersion);
  });
}
