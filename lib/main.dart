import 'package:material_ui/material_ui.dart';

import 'ui/simulator_page.dart';

void main() {
  runApp(const BaccaratSimulatorApp());
}

class BaccaratSimulatorApp extends StatelessWidget {
  const BaccaratSimulatorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Baccarat Lab',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff176b62),
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: const Color(0xfff4f6f8),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: const SimulatorPage(),
  );
}
