import 'package:material_ui/material_ui.dart';

import 'ui/casino_theme.dart';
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
    theme: buildCasinoTheme(),
    home: const HomePage(),
  );
}
