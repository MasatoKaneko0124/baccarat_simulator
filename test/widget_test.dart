import "package:baccarat_simulator/domain/baccarat.dart";
import "package:baccarat_simulator/domain/config.dart";
import "package:baccarat_simulator/main.dart";
import "package:baccarat_simulator/ui/casino_theme.dart";
import "package:baccarat_simulator/ui/simulator_page.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets("クラシック・フェルトテーマは韓国式カラーとAAコントラストを持つ", (tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());

    final context = tester.element(find.byType(HomePage));
    final theme = Theme.of(context);
    final colors = CasinoColors.of(context);

    expect(theme.scaffoldBackgroundColor, CasinoPalette.background);
    expect(theme.colorScheme.primary, CasinoPalette.gold);
    expect(colors.player, const Color(0xFFFF8F86));
    expect(colors.banker, const Color(0xFF79A9FF));
    expect(colors.tie, CasinoPalette.tie);
    expect(_contrast(colors.player, colors.felt), greaterThanOrEqualTo(4.5));
    expect(_contrast(colors.banker, colors.felt), greaterThanOrEqualTo(4.5));
    expect(
      _contrast(colors.cream, colors.background),
      greaterThanOrEqualTo(4.5),
    );
  });

  Future<void> openWizard(WidgetTester tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text("簡単シミュレーション"));
    await tester.pumpAndSettle();
  }

  Future<void> scrollToText(
    WidgetTester tester,
    String text, {
    required double dragDistance,
  }) async {
    final target = find.text(text);
    final list = find.byType(ListView).first;
    var attempt = 0;
    while (target.evaluate().isEmpty && attempt < 20) {
      await tester.drag(list, Offset(0, dragDistance));
      await tester.pumpAndSettle();
      attempt++;
    }
    expect(target, findsOneWidget, reason: "スクロール後に「$text」が生成される");
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  testWidgets("ホームから簡単・詳細シミュレーションを選べる", (tester) async {
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    expect(find.text("バカラ戦略シミュレーター"), findsOneWidget);
    expect(find.text("簡単シミュレーション"), findsOneWidget);
    expect(find.text("ゲーム画面で見る"), findsOneWidget);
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
    expect(find.text("ゲーム画面で再生"), findsOneWidget);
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
    expect(find.text("ゲーム画面で見る"), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test("大路は連勝を縦に並べ6段目を超えると右へ折り返す", () {
    final road = BigRoad();
    for (var i = 0; i < 7; i++) {
      road.add(HandOutcome.playerWin);
    }
    expect(
      road.cells.map((cell) => cell.position).toList(),
      equals([
        const RoadPosition(0, 0),
        const RoadPosition(0, 1),
        const RoadPosition(0, 2),
        const RoadPosition(0, 3),
        const RoadPosition(0, 4),
        const RoadPosition(0, 5),
        const RoadPosition(1, 5),
      ]),
    );
  });

  test("大路はタイを直前の丸に重ね、最初のタイは緑丸にする", () {
    final road = BigRoad();
    road.add(HandOutcome.playerWin);
    road.add(HandOutcome.tie);
    road.add(HandOutcome.tie);
    final player = road.cells.singleWhere(
      (cell) => cell.position == const RoadPosition(0, 0),
    );
    expect(player.outcome, HandOutcome.playerWin);
    expect(player.tieCount, 2);

    road.clear();
    road.add(HandOutcome.tie);
    road.add(HandOutcome.tie);
    road.add(HandOutcome.bankerWin);
    expect(road.cells.first.outcome, HandOutcome.tie);
    expect(road.cells.first.tieCount, 2);
    expect(road.cells.last.position, const RoadPosition(1, 0));
  });

  test("速度は対数スケール、スキップは現在と次のハンドを即時処理する", () {
    expect(GameReplayHelpers.speedFromSlider(0), 1);
    expect(GameReplayHelpers.speedFromSlider(0.5), 10);
    expect(GameReplayHelpers.speedFromSlider(1), 100);
    expect(GameReplayHelpers.sliderFromSpeed(1), 0);
    expect(GameReplayHelpers.sliderFromSpeed(100), 1);
    expect(GameReplayHelpers.cardDelay(1), const Duration(milliseconds: 400));
    expect(GameReplayHelpers.cardDelay(25), Duration.zero);
    expect(GameReplayHelpers.resultPause(1), const Duration(milliseconds: 700));
    expect(GameReplayHelpers.resultPause(10), const Duration(milliseconds: 70));
    expect(
      GameReplayHelpers.resultPause(100),
      const Duration(milliseconds: 50),
    );
    expect(GameReplayHelpers.resultPause(0), const Duration(milliseconds: 700));
    expect(HandOutcome.values.map(GameReplayHelpers.resultLabel), [
      'PLAYER WINS!!',
      'BANKER WINS!!',
      'TIE',
    ]);
    expect(
      GameReplayHelpers.indexesForSkip(
        activeIndex: 3,
        nextIndex: 4,
        handCount: 8,
      ),
      [3, 4],
    );
    expect(
      GameReplayHelpers.indexesForSkip(
        activeIndex: null,
        nextIndex: 4,
        handCount: 8,
      ),
      [4],
    );
    expect(
      GameReplayHelpers.indexesForSkip(
        activeIndex: 7,
        nextIndex: 8,
        handCount: 8,
      ),
      [7],
    );
  });

  testWidgets("ホームからゲーム画面を開き、スキップで次のハンドを表示する", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const BaccaratSimulatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text("ゲーム画面で見る"));
    await tester.pumpAndSettle();

    expect(find.text("ゲーム画面"), findsOneWidget);
    expect(find.text("シード指定"), findsOneWidget);
    expect(find.text("大路 OFF"), findsOneWidget);
    await scrollToText(tester, "大路  ·  Big Road", dragDistance: -500);
    expect(find.text("大路  ·  Big Road"), findsOneWidget);
    expect(find.text("プレイヤー=赤、バンカー=青、タイ=緑の斜線。卓移動で大路をリセットします。"), findsOneWidget);
    expect(tester.takeException(), isNull);

    await scrollToText(tester, "再生／再開", dragDistance: 500);
    await tester.tap(find.text("再生／再開"));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("一時停止"), findsOneWidget);
    await tester.tap(find.text("一時停止"));
    await tester.pump();
    await tester.tap(find.text("次ハンドへスキップ"));
    await tester.pump();

    expect(find.text("HAND 2"), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            {'PLAYER WINS!!', 'BANKER WINS!!', 'TIE'}.contains(widget.data),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets("勝敗表示中に一時停止すると次のハンドへ自動で進まない", (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: GamePage(config: SimulatorConfig())),
    );
    await tester.tap(find.text("再生／再開"));
    await tester.pump(const Duration(milliseconds: 100));

    final resultBanner = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          {'PLAYER WINS!!', 'BANKER WINS!!', 'TIE'}.contains(widget.data),
    );
    for (
      var attempt = 0;
      attempt < 10 && resultBanner.evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(resultBanner, findsOneWidget);
    expect(find.text("HAND 1"), findsOneWidget);

    await tester.tap(find.text("一時停止"));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text("HAND 1"), findsOneWidget);

    await tester.tap(find.text("次ハンドへスキップ"));
    await tester.pump();
    expect(find.text("HAND 2"), findsOneWidget);
    expect(find.text("再生／再開"), findsOneWidget);

    await tester.tap(find.text("再生／再開"));
    await tester.pump();
    expect(find.text("一時停止"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

double _contrast(Color foreground, Color background) {
  final light = foreground.computeLuminance();
  final dark = background.computeLuminance();
  return (light + 0.05) / (dark + 0.05);
}
