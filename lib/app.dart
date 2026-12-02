import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:iivan/presentation/screens/chat_screen.dart';
import 'package:iivan/presentation/screens/models_hub_screen.dart';
import 'package:iivan/presentation/screens/settings_screen.dart';
import 'package:iivan/presentation/widgets/liquid_glass.dart';

class IIvanApp extends StatefulWidget {
  const IIvanApp({super.key});

  @override
  State<IIvanApp> createState() => _IIvanAppState();
}

class _IIvanAppState extends State<IIvanApp> {
  int _tabIndex = 0;

  static const _screens = [
    ChatScreen(),
    ModelsHubScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ИИван',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        colorSchemeSeed: const Color(0xFF00D2FF),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ru', 'RU'),
        Locale('en', 'US'),
      ],
      home: LiquidMeshBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          body: IndexedStack(
            index: _tabIndex,
            children: _screens,
          ),
          bottomNavigationBar: LiquidGlassNavBar(
            currentIndex: _tabIndex,
            onTap: (i) => setState(() => _tabIndex = i),
          ),
        ),
      ),
    );
  }
}
