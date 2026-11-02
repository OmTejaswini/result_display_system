import 'package:flutter/material.dart';
import 'display_config.dart';
import 'display_server_service.dart';
import 'screens/display_screen.dart';

void main() {
  runApp(const DisplayApp());
}

class DisplayApp extends StatefulWidget {
  const DisplayApp({super.key});

  @override
  State<DisplayApp> createState() => _DisplayAppState();
}

class _DisplayAppState extends State<DisplayApp> {
  late final DisplayServerService _server;

  @override
  void initState() {
    super.initState();
    _server = DisplayServerService(
      port: DisplayConfig.listenPort,
      bindAddress: DisplayConfig.listenAddress,
      maxLogEntries: DisplayConfig.maxLogEntries,
    );
  }

  @override
  void dispose() {
    _server.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Result Display System — ${DisplayConfig.displayName}',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A1A42),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scrollbarTheme: ScrollbarThemeData(
          thumbColor: WidgetStateProperty.all(
            const Color(0xFF1A1A42).withOpacity(0.3),
          ),
        ),
      ),
      home: DisplayScreen(server: _server),
    );
  }
}
