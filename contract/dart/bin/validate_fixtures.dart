import 'dart:convert';
import 'dart:io';

import 'package:pulse_contract/pulse_contract.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run bin/validate_fixtures.dart <file1.json> ...',
    );
    exit(2);
  }

  final results = <Map<String, dynamic>>[];
  for (final filePath in args) {
    final content = File(filePath).readAsStringSync();
    final result = validateScreen(content);
    results.add({'file': filePath, ...result.toJson()});
  }

  stdout.writeln(jsonEncode(results));
}
