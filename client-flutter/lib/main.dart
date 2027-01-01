import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/app_settings_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RemotePcApp());
}

class RemotePcApp extends StatefulWidget {
  const RemotePcApp({super.key});

  @override
  State<RemotePcApp> createState() => _RemotePcAppState();
}

class _RemotePcAppState extends State<RemotePcApp> {
  final AppSettingsService _settings = AppSettingsService();

  @override
  void initState() {
    super.initState();
    _settings.addListener(_onSettingsChanged);
    _settings.init();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    _settings.dispose();
    super.dispose();
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF5F5F5),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF111111),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFEAEAEA),
        onPrimaryContainer: Color(0xFF111111),
        secondary: Color(0xFF404040),
        onSecondary: Color(0xFFFFFFFF),
        surface: Color(0xFFFFFFFF),
        onSurface: Color(0xFF111111),
        surfaceContainerHigh: Color(0xFFF0F0F0),
        outline: Color(0xFFD4D4D4),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF5F5F5),
        foregroundColor: Color(0xFF111111),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFFFFFFFF),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE0E0E0), width: 1),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF737373)),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF111111)
                : const Color(0xFFE5E5E5)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF111111)
                : const Color(0xFFA3A3A3)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFF111111)
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF262626)),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFD4D4D4)),
          ),
        ),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0A0A0A),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFFFFFFFF),
        onPrimary: Color(0xFF000000),
        primaryContainer: Color(0xFF1F1F1F),
        onPrimaryContainer: Color(0xFFFFFFFF),
        secondary: Color(0xFFD4D4D4),
        onSecondary: Color(0xFF000000),
        surface: Color(0xFF141414),
        onSurface: Color(0xFFF5F5F5),
        surfaceContainerHigh: Color(0xFF1C1C1C),
        outline: Color(0xFF2E2E2E),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0A0A0A),
        foregroundColor: Color(0xFFFFFFFF),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF141414),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF262626), width: 1),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF000000)
                : const Color(0xFFA3A3A3)),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF262626)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF404040)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFFFFFFFF)
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFF000000)
                  : const Color(0xFFD4D4D4)),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFF333333)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UntouchDesk',
      debugShowCheckedModeBanner: false,
      themeMode: _settings.themeMode,
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      home: HomeScreen(settings: _settings),
    );
  }
}
