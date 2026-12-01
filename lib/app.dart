import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:iivan/presentation/screens/chat_screen.dart';
import 'package:iivan/presentation/screens/models_hub_screen.dart';
import 'package:iivan/presentation/screens/settings_screen.dart';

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
      title: 'ИИван (Beta)',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.teal,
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
      home: Scaffold(
        body: IndexedStack(
          index: _tabIndex,
          children: _screens,
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat_bubble),
              label: 'Чат',
            ),
            NavigationDestination(
              icon: Icon(Icons.memory_outlined),
              selectedIcon: Icon(Icons.memory),
              label: 'Модели',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: 'Настройки',
            ),
          ],
        ),
      ),
    );
  }
}
