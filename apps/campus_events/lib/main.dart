import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

const _pulseBaseUrl = String.fromEnvironment('PULSE_BASE_URL');

void initCampusPulse({PulseNavigationCallback? onNavigate}) {
  Pulse.init(
    PulseConfig(
      sdkKey: 'pk_dev_campus_events',
      baseUrl: _pulseBaseUrl.isEmpty ? null : _pulseBaseUrl,
      prefetchScreenIds: const ['home'],
      updateInterval: const Duration(seconds: 10),
      screenLoader:
          _pulseBaseUrl.isEmpty
              ? (screenId) => rootBundle.loadString('assets/$screenId.json')
              : null,
      onNavigate: onNavigate,
      dataProviders: {
        'todays_events':
            (_) => [
              {
                'id': 'evt-1',
                'title': 'Opening Keynote: Server-Driven UI',
                'time': '10:00 AM',
                'location': 'Main Auditorium',
              },
              {
                'id': 'evt-2',
                'title': 'Flutter & Design Tokens Workshop',
                'time': '2:00 PM',
                'location': 'Innovation Lab 2',
              },
            ],
      },
    ),
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initCampusPulse();
  runApp(const CampusEventsApp());
}

/// Demo host app rendering Pulse screens from local fixture assets (Phase 2).
class CampusEventsApp extends StatefulWidget {
  const CampusEventsApp({super.key, this.onNavigate});

  final PulseNavigationCallback? onNavigate;

  @override
  State<CampusEventsApp> createState() => _CampusEventsAppState();
}

class _CampusEventsAppState extends State<CampusEventsApp> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (!Pulse.isInitialized || widget.onNavigate != null) {
      initCampusPulse(onNavigate: _handleNavigate);
    } else {
      Pulse.instance.registerNavigation(_handleNavigate);
    }
  }

  void _handleNavigate(String screenId, Map<String, Object>? params) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(screenId, params);
      return;
    }
    _navKey.currentState?.push(
      MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              appBar: AppBar(title: Text(screenId)),
              body: Center(child: Text('Host route for "$screenId"')),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      title: 'Campus Events',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F1D38)),
      home: Scaffold(
        appBar: AppBar(title: const Text('Campus Events')),
        body: const PulseScreen(screenId: 'home'),
      ),
    );
  }
}
