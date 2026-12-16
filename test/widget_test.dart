import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:baccarat_simulator/main.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('日本語の条件設定が表示される', (WidgetTester tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    expect(find.text('シミュレーション条件'), findsOneWidget);
    expect(find.text('利益目標（+ユニット）'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('ベット先'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('プレイヤー固定'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('シミュレーション実行'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('シミュレーション実行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('モバイル幅で横方向の描画エラーがない', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    expect(find.text('シミュレーション条件'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
