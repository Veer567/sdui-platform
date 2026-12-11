import 'package:flutter/material.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  runApp(const CampusEventsApp());
}

/// Demo host app. Pulse-managed screens replace this placeholder from Phase 2 on.
class CampusEventsApp extends StatelessWidget {
  const CampusEventsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus Events',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F1D38)),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Events')),
      body: const Center(child: Text('Pulse SDK $pulseSdkVersion')),
    );
  }
}
