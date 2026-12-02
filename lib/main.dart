import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:postalhub_tracker/firebase_options.dart';
import 'package:postalhub_tracker/pages/search_inventory/search_inventory.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  try {
    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaV3Provider(
        '6Lf7J_IsAAAAAD7ZVJ9Bi2gTU7JlHPS_zTI_8NeP',
      ),
    );
  } catch (error) {
    debugPrint('App Check activation skipped: $error');
  }

  runApp(const CampusHubTrackingApp());
}

class CampusHubTrackingApp extends StatefulWidget {
  const CampusHubTrackingApp({super.key});

  @override
  State<CampusHubTrackingApp> createState() => _CampusHubTrackingAppState();
}

class _CampusHubTrackingAppState extends State<CampusHubTrackingApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme(Brightness currentBrightness) {
    setState(() {
      _themeMode = currentBrightness == Brightness.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
  }

  ThemeData _buildTheme(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF355999),
      brightness: brightness,
      surface: isDark ? const Color(0xFF0E1117) : const Color(0xFFF7F8FC),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'GoogleSans',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tracking | Campus Hub',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _themeMode,
      home: SearchInventory(
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
