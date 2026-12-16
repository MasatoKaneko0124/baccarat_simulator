import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:baccarat_simulator/main.dart";
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> openWizard(WidgetTester tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text("簡単シミュレーション"));
    await tester.pumpAndSettle();
  }
  testWidgets("ホームから簡単・詳細シミュレーションを選べる", (tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    expect(find.text("バカラ戦略シミュレーター"), findsOneWidget);
    expect(find.text("簡単シミュレーション"), findsOneWidget);
    expect(find.text("詳細シミュレーション"), findsOneWidget);
    await tester.tap(find.text("詳細シミュレーション"));
    await tester.pumpAndSettle();
    expect(find.text("シミュレーション条件"), findsOneWidget);
    expect(find.text("利益目標（+ユニット）"), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text("ベット先"),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("プレイヤー固定"), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text("シミュレーション実行"),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("シミュレーション実行"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets("ウィザードは戦略・予算・目標・確認へ進み戻れる", (tester) async {
    await openWizard(tester);
    expect(find.text("ステップ 1 / 4"), findsOneWidget);
    await tester.tap(find.text("プレイヤー固定"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 2 / 4"), findsOneWidget);
    await tester.tap(find.text("予算255"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 3 / 4"), findsOneWidget);
    await tester.tap(find.text("+50ユニット"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 4 / 4"), findsOneWidget);
    expect(find.text("シミュレーションを実行"), findsOneWidget);
    await tester.tap(find.text("戻る"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 3 / 4"), findsOneWidget);
    expect(find.text("利益目標を選んでください"), findsOneWidget);
  });
  testWidgets("破産するまで実行は目標を飛ばし進捗と戻るを保つ", (tester) async {
    await openWizard(tester);
    await tester.tap(find.text("プレイヤー固定"));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text("破産するまで実行"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 3 / 3"), findsOneWidget);
    expect(find.text("利益目標を選んでください"), findsNothing);
    expect(find.text("+50ユニット"), findsNothing);
    await tester.tap(find.text("戻る"));
    await tester.pumpAndSettle();
    expect(find.text("ステップ 2 / 3"), findsOneWidget);
    expect(find.text("予算を選んでください"), findsOneWidget);
  });
  testWidgets("モバイル幅でホームに横方向の描画エラーがない", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    expect(find.text("簡単シミュレーション"), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
