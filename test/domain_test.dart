import 'package:flutter_test/flutter_test.dart';

import 'package:baccarat_simulator/domain/baccarat.dart';
import 'package:baccarat_simulator/domain/card.dart';
import 'package:baccarat_simulator/domain/config.dart';
import 'package:baccarat_simulator/domain/engine.dart';
import 'package:baccarat_simulator/domain/random.dart';
import 'package:baccarat_simulator/domain/shoe.dart';
import 'package:baccarat_simulator/domain/strategy.dart';

Card cardForValue(int value, {Suit suit = Suit.clubs}) {
  final rank = switch (value) {
    0 => Rank.king,
    1 => Rank.ace,
    2 => Rank.two,
    3 => Rank.three,
    4 => Rank.four,
    5 => Rank.five,
    6 => Rank.six,
    7 => Rank.seven,
    8 => Rank.eight,
    9 => Rank.nine,
    _ => throw ArgumentError.value(value),
  };
  return Card(rank, suit);
}

void main() {
  group('3枚目ルール', () {
    test('プレイヤーは合計0〜5で引き、6〜9でスタンドする', () {
      for (var total = 0; total <= 9; total++) {
        expect(
          BaccaratHand.playerShouldDraw(total),
          total <= 5,
          reason: 'player total $total',
        );
      }
    });

    test('プレイヤーが引かない場合、バンカーは0〜5で引く', () {
      for (var banker = 0; banker <= 7; banker++) {
        expect(
          BaccaratHand.bankerShouldDraw(
            bankerTotal: banker,
            playerThirdCardValue: null,
          ),
          banker <= 5,
          reason: 'banker total $banker',
        );
      }
    });

    test('プレイヤー3枚目の値ごとにバンカー全合計を判定する', () {
      for (var banker = 0; banker <= 7; banker++) {
        for (var playerThird = 0; playerThird <= 9; playerThird++) {
          final expected = switch (banker) {
            0 || 1 || 2 => true,
            3 => playerThird != 8,
            4 => playerThird >= 2 && playerThird <= 7,
            5 => playerThird >= 4 && playerThird <= 7,
            6 => playerThird == 6 || playerThird == 7,
            _ => false,
          };
          expect(
            BaccaratHand.bankerShouldDraw(
              bankerTotal: banker,
              playerThirdCardValue: playerThird,
            ),
            expected,
            reason: 'banker $banker / player third $playerThird',
          );
        }
      }
    });

    test('自然8・9のときは双方とも追加カードを引かない', () {
      final shoe = BaccaratShoe.fromCards(
        topFirst: [
          cardForValue(4),
          cardForValue(2),
          cardForValue(4),
          cardForValue(2),
          cardForValue(9),
          cardForValue(9),
          cardForValue(0),
          cardForValue(0),
        ],
      );
      final hand = BaccaratHand.deal(shoe)!;
      expect(hand.playerTotal, 8);
      expect(hand.bankerTotal, 4);
      expect(hand.playerCards, hasLength(2));
      expect(hand.bankerCards, hasLength(2));
    });

    test('プレイヤー3枚目があるときの実ディールでバンカー表を適用する', () {
      // Player: 2 + 3 draws 4 -> 9. Banker: 2 + 2 has 4 and draws for 4.
      final shoe = BaccaratShoe.fromCards(
        topFirst: [
          cardForValue(2),
          cardForValue(2),
          cardForValue(3),
          cardForValue(2),
          cardForValue(4),
          cardForValue(7),
        ],
      );
      final hand = BaccaratHand.deal(shoe)!;
      expect(hand.playerCards, hasLength(3));
      expect(hand.bankerCards, hasLength(3));
      expect(hand.bankerTotal, 1);
    });
  });

  group('配当', () {
    double payout({
      required BetSide betOn,
      required HandOutcome outcome,
      bool noCommission = false,
      int bankerFinalTotal = 7,
    }) => payoutFor(
      betOn: betOn,
      outcome: outcome,
      amount: 10,
      noCommission: noCommission,
      bankerCommission: .05,
      bankerFinalTotal: bankerFinalTotal,
      tiePayout: 8,
    );

    test('プレイヤー勝ちと5%コミッション', () {
      expect(payout(betOn: BetSide.player, outcome: HandOutcome.playerWin), 10);
      expect(
        payout(betOn: BetSide.banker, outcome: HandOutcome.bankerWin),
        9.5,
      );
    });

    test('ノーコミッションのバンカー6勝ちは半額、それ以外は等倍', () {
      expect(
        payout(
          betOn: BetSide.banker,
          outcome: HandOutcome.bankerWin,
          noCommission: true,
          bankerFinalTotal: 6,
        ),
        5,
      );
      expect(
        payout(
          betOn: BetSide.banker,
          outcome: HandOutcome.bankerWin,
          noCommission: true,
        ),
        10,
      );
    });

    test('負けはベット額を失い、タイは通常ベットをプッシュする', () {
      expect(
        payout(betOn: BetSide.player, outcome: HandOutcome.bankerWin),
        -10,
      );
      expect(payout(betOn: BetSide.banker, outcome: HandOutcome.tie), 0);
    });

    test('タイへのベットは8:1で配当', () {
      expect(payout(betOn: BetSide.tie, outcome: HandOutcome.tie), 80);
    });
  });

  group('戦略ステートマシン', () {
    StrategyTransition settle({
      required int step,
      required HandOutcome outcome,
      required bool won,
      bool shoeEnded = false,
      MaxBetLossAction action = MaxBetLossAction.stopSession,
    }) => settleStrategyStep(
      lossStep: step,
      outcome: outcome,
      betWon: won,
      shoeEnded: shoeEnded,
      baseUnit: 1,
      multiplier: 2,
      maxBet: 256,
      maxSteps: 8,
      maxBetLossAction: action,
    );

    test('4連敗でStage 2、次ベットは16ユニット', () {
      var step = 0;
      for (var i = 0; i < 4; i++) {
        step = settle(
          step: step,
          outcome: HandOutcome.bankerWin,
          won: false,
        ).nextLossStep;
      }
      expect(stageForStep(step), StrategyStage.stage2);
      expect(
        betForStep(
          step: step,
          baseUnit: 1,
          multiplier: 2,
          maxBet: 256,
          maxSteps: 8,
        ),
        16,
      );
    });

    test('Stage 2突入時は卓移動して新シューを開始し、16を繰り越す', () {
      final transition = settle(
        step: 3,
        outcome: HandOutcome.bankerWin,
        won: false,
      );
      expect(transition.stageAtBet, StrategyStage.stage1);
      expect(transition.nextLossStep, 4);
      expect(stageForStep(transition.nextLossStep), StrategyStage.stage2);
      expect(transition.moveToNewTable, isTrue);
      expect(transition.startNewShoe, isTrue);
      expect(
        betForStep(
          step: transition.nextLossStep,
          baseUnit: 1,
          multiplier: 2,
          maxBet: 256,
          maxSteps: 8,
        ),
        16,
      );
    });

    test('Stage 3突入時は卓移動して新シューを開始し、256を繰り越す', () {
      final transition = settle(
        step: 7,
        outcome: HandOutcome.bankerWin,
        won: false,
      );
      expect(transition.stageAtBet, StrategyStage.stage2);
      expect(transition.nextLossStep, 8);
      expect(stageForStep(transition.nextLossStep), StrategyStage.stage3);
      expect(transition.moveToNewTable, isTrue);
      expect(transition.startNewShoe, isTrue);
      expect(
        betForStep(
          step: transition.nextLossStep,
          baseUnit: 1,
          multiplier: 2,
          maxBet: 256,
          maxSteps: 8,
        ),
        256,
      );

      final endedOnTransition = settle(
        step: 7,
        outcome: HandOutcome.bankerWin,
        won: false,
        shoeEnded: true,
      );
      expect(endedOnTransition.moveToNewTable, isTrue);
      expect(endedOnTransition.startNewShoe, isTrue);
    });

    test('Stage 2勝利で卓移動と新シュー、Stage 1勝利は同卓・同シュー', () {
      final stage2 = settle(step: 4, outcome: HandOutcome.bankerWin, won: true);
      expect(stage2.moveToNewTable, isTrue);
      expect(stage2.startNewShoe, isTrue);
      expect(stage2.nextLossStep, 0);
      final stage1 = settle(step: 2, outcome: HandOutcome.playerWin, won: true);
      expect(stage1.moveToNewTable, isFalse);
      expect(stage1.startNewShoe, isFalse);
      expect(stage1.nextLossStep, 0);
    });

    test('Stage 3勝利も移動し、シュー終了時は同卓で新シュー', () {
      final stage3 = settle(step: 8, outcome: HandOutcome.bankerWin, won: true);
      expect(stage3.moveToNewTable, isTrue);
      final shoeEnded = settle(
        step: 1,
        outcome: HandOutcome.playerWin,
        won: true,
        shoeEnded: true,
      );
      expect(shoeEnded.moveToNewTable, isFalse);
      expect(shoeEnded.startNewShoe, isTrue);
    });

    test('タイは同額再ベットのためステップとStageを維持', () {
      final transition = settle(step: 5, outcome: HandOutcome.tie, won: false);
      expect(transition.nextLossStep, 5);
      expect(transition.stageAtBet, StrategyStage.stage2);
      expect(transition.cycleCompleted, isFalse);
      expect(transition.moveToNewTable, isFalse);
    });

    test('最大ベット敗北時の終了・上限継続を切り替えられる', () {
      expect(
        settle(
          step: 8,
          outcome: HandOutcome.playerWin,
          won: false,
        ).stopAfterMaxBetLoss,
        isTrue,
      );
      final continued = settle(
        step: 8,
        outcome: HandOutcome.playerWin,
        won: false,
        action: MaxBetLossAction.continueAtMaximum,
      );
      expect(continued.stopAfterMaxBetLoss, isFalse);
      expect(continued.nextLossStep, 8);
    });
  });

  group('シューと再現性', () {
    test('8デッキのシューは416枚からインディケータとバーンを除く', () {
      final shoe = BaccaratShoe.create(seed: 41, zeroValueBurnCards: 10);
      final burn = shoe.indicatorCard!.baccaratValue == 0
          ? 10
          : shoe.indicatorCard!.baccaratValue;
      expect(shoe.cardsRemaining, 416 - 1 - burn);
      expect(shoe.burnedCardCount, burn);
    });

    test('0点カードのバーン枚数を0枚に設定できる', () {
      final shoe = BaccaratShoe.create(
        seed: 9,
        deckCount: 1,
        zeroValueBurnCards: 0,
      );
      expect(
        shoe.burnedCardCount,
        shoe.indicatorCard!.baccaratValue == 0
            ? 0
            : shoe.indicatorCard!.baccaratValue,
      );
    });

    test('カットに達したハンドでシューを終了する', () {
      final shoe = BaccaratShoe.fromCards(
        topFirst: List.generate(10, (i) => cardForValue(i % 10)),
        cutCardFromEnd: 4,
      );
      for (var i = 0; i < 6; i++) {
        expect(shoe.draw(), isNotNull);
      }
      expect(shoe.cardsRemaining, 4);
      expect(shoe.finishHand(), isTrue);
      expect(shoe.isEnded, isTrue);
    });

    test('マカオ風はカット出現後にもう1ハンド続ける', () {
      final shoe = BaccaratShoe.fromCards(
        topFirst: List.generate(16, (i) => cardForValue(i % 10)),
        cutCardFromEnd: 10,
        extraHandsAfterCut: 1,
      );
      for (var i = 0; i < 6; i++) {
        shoe.draw();
      }
      expect(shoe.finishHand(), isFalse);
      expect(shoe.canDealHand, isTrue);
      for (var i = 0; i < 6; i++) {
        shoe.draw();
      }
      expect(shoe.finishHand(), isTrue);
    });

    test('同一シードは同じシュー列、異なるシードは異なる列', () {
      List<Card> cards(int seed) {
        final shoe = BaccaratShoe.create(seed: seed, zeroValueBurnCards: 0);
        return List.generate(30, (_) => shoe.draw()!);
      }

      expect(cards(123), cards(123));
      expect(cards(123), isNot(cards(124)));
      expect(deriveSeed(1, 2, 3, 4), deriveSeed(1, 2, 3, 4));
      expect(rngAlgorithmVersion, 1);
    });

    test('設定をJSON・共有URL形式で往復できる', () {
      const config = SimulatorConfig(
        masterSeed: 1234,
        sessionCount: 77,
        noCommission: true,
        extraHandsAfterCut: 1,
        betTarget: BetTargetPreset.alternating,
      );
      final decoded = SimulatorConfig.fromJson(config.toJson());
      expect(decoded.masterSeed, 1234);
      expect(decoded.sessionCount, 77);
      expect(decoded.noCommission, isTrue);
      expect(decoded.extraHandsAfterCut, 1);
      expect(decoded.betTarget, BetTargetPreset.alternating);
      expect(
        SimulatorConfig.decodeShared(config.encodeShared())?.toJson(),
        config.toJson(),
      );
      expect(SimulatorConfig.decodeShared('invalid'), isNull);
    });

    test('デフォルトとベット先のJSONフォールバックはプレイヤー固定', () {
      expect(const SimulatorConfig().betTarget, BetTargetPreset.playerFixed);
      expect(
        SimulatorConfig.fromJson({}).betTarget,
        BetTargetPreset.playerFixed,
      );
      expect(
        SimulatorConfig.fromJson({'betTarget': 'unknown'}).betTarget,
        BetTargetPreset.playerFixed,
      );
    });
  });

  test('長期の8デッキ頻度は理論値に近い', () {
    const targetHands = 160000;
    var hands = 0;
    var players = 0;
    var bankers = 0;
    var ties = 0;
    var shoeSeed = 100;
    while (hands < targetHands) {
      final shoe = BaccaratShoe.create(seed: shoeSeed++);
      while (shoe.canDealHand && hands < targetHands) {
        final hand = BaccaratHand.deal(shoe)!;
        switch (hand.outcome) {
          case HandOutcome.playerWin:
            players++;
          case HandOutcome.bankerWin:
            bankers++;
          case HandOutcome.tie:
            ties++;
        }
        hands++;
        shoe.finishHand();
      }
    }
    expect(players / hands, closeTo(.446247, .004));
    expect(bankers / hands, closeTo(.458597, .004));
    expect(ties / hands, closeTo(.095156, .003));
  });

  test('デフォルト条件の到達率は約80%になる', () async {
    final result = await const SimulationEngine().run(
      const SimulatorConfig(masterSeed: 20261217, sessionCount: 1200),
    );
    expect(result.completedSessions, 1200);
    expect(result.targetReachedRate, closeTo(.8018, .09));
    expect(result.expectedNetResult, closeTo(-11.66, 20));
    expect(result.sessions.every((session) => session.handCount > 0), isTrue);
  });

  test('比較条件は同じマスターシードで再現できる', () async {
    const config = SimulatorConfig(sessionCount: 30, masterSeed: 5454);
    final results = await const SimulationEngine().runComparisons([
      const ComparisonScenario(name: 'A', config: config),
      const ComparisonScenario(name: 'B', config: config),
    ], cancellationToken: CancellationToken());
    expect(results, hasLength(2));
    expect(
      results[0].result.sessions.map((item) => item.netResult),
      results[1].result.sessions.map((item) => item.netResult),
    );
  });

  group('Stage突入時の卓移動', () {
    const seed = 442;

    test('4連敗後、Stage 2を16で新卓の新シューから始める', () async {
      final result = await const SimulationEngine().run(
        const SimulatorConfig(
          masterSeed: seed,
          sessionCount: 1,
          initialBankroll: 10000,
          profitTarget: 10000,
          maxHands: 5,
        ),
      );
      final stage2Hand = result.details[4];
      expect(
        result.details
            .take(4)
            .every((row) => row.outcome == HandOutcome.bankerWin),
        isTrue,
      );
      expect(result.details.take(4).map((row) => row.bet), [1, 2, 4, 8]);
      expect(stage2Hand.stage, StrategyStage.stage2);
      expect(stage2Hand.bet, 16);
      expect(stage2Hand.tableMoves, 1);
      expect(stage2Hand.shoe, 1);
      expect(result.sessions.single.tableMoves, 1);
    });

    test('Stage突入とシュー終了が重なっても新卓のシューを1つだけ作る', () async {
      final result = await const SimulationEngine().run(
        const SimulatorConfig(
          masterSeed: seed,
          sessionCount: 1,
          initialBankroll: 10000,
          profitTarget: 10000,
          maxHands: 5,
          cutCardFromEnd: 392,
          zeroValueBurnCards: 0,
        ),
      );
      final stage2Hand = result.details[4];
      expect(
        result.details
            .take(4)
            .every(
              (row) => row.outcome == HandOutcome.bankerWin && row.shoe == 1,
            ),
        isTrue,
      );
      expect(stage2Hand.stage, StrategyStage.stage2);
      expect(stage2Hand.tableMoves, 1);
      expect(stage2Hand.shoe, 1);
    });

    test('8連敗後、Stage 3を256で新卓の新シューから始める', () async {
      final result = await const SimulationEngine().run(
        const SimulatorConfig(
          masterSeed: seed,
          sessionCount: 1,
          initialBankroll: 10000,
          profitTarget: 10000,
          maxHands: 9,
        ),
      );
      final stage3Hand = result.details[8];
      expect(
        result.details
            .take(8)
            .every((row) => row.outcome == HandOutcome.bankerWin),
        isTrue,
      );
      expect(stage3Hand.stage, StrategyStage.stage3);
      expect(stage3Hand.bet, 256);
      expect(stage3Hand.tableMoves, 2);
      expect(stage3Hand.shoe, 1);
      expect(result.sessions.single.tableMoves, 2);
    });

    test('Stage突入移動で上限に達したらその時点で終了する', () async {
      final result = await const SimulationEngine().run(
        const SimulatorConfig(
          masterSeed: seed,
          sessionCount: 1,
          initialBankroll: 10000,
          profitTarget: 10000,
          maxHands: 10,
          maxTableMoves: 1,
        ),
      );
      expect(result.sessions.single.handCount, 4);
      expect(result.sessions.single.tableMoves, 1);
      expect(result.sessions.single.endReason, SessionEndReason.maxTableMoves);
    });
  });

  test('詳細ログをCSVに書き出せる', () async {
    final result = await const SimulationEngine().run(
      const SimulatorConfig(sessionCount: 1, maxHands: 1),
    );
    expect(result.details, hasLength(1));
    expect(result.toCsv().split('\r\n'), hasLength(2));
    expect(result.toCsv(), contains('player_cards'));
    expect(result.toCsv(), contains('outcome'));
  });

  test('チャンク境界でキャンセルを反映する', () async {
    final token = CancellationToken();
    final result = await const SimulationEngine().run(
      const SimulatorConfig(sessionCount: 500),
      cancellationToken: token,
      chunkSize: 10,
      onProgress: (completed, _) {
        if (completed == 20) token.cancel();
      },
    );
    expect(result.wasCancelled, isTrue);
    expect(result.completedSessions, 20);
  });
  group("破産モードの集計", () {
    test("破産までのハンド数・サイクル・利益を正しく集計する", () async {
      const config = SimulatorConfig(
        masterSeed: 12345,
        sessionCount: 4,
        initialBankroll: 511,
        profitTarget: 1,
        baseUnit: 1,
        multiplier: 2,
        maxBet: 256,
        maxSteps: 8,
        maxHands: 1000000,
        runUntilBankruptcy: true,
        betTarget: BetTargetPreset.playerFixed,
      );
      final result = await const SimulationEngine().run(config);
      expect(result.completedSessions, 4);
      expect(result.runUntilBankruptcy, isTrue);
      expect(result.targetReachedRate, 0);
      final sortedHands = result.sessions.map((item) => item.handCount).toList()..sort();
      final averageHands = result.sessions.fold<int>(0, (sum, item) => sum + item.handCount) / 4;
      final medianHands = (sortedHands[1] + sortedHands[2]) / 2;
      final averageCycles = result.sessions.fold<int>(0, (sum, item) => sum + item.cycleCount) / 4;
      final averageNet = result.sessions.fold<double>(0, (sum, item) => sum + item.netResult) / 4;
      final averageCumulative = result.sessions
          .map((item) => item.cumulativeProfitBeforeBankruptcy!)
          .reduce((a, b) => a + b) / 4;
      expect(result.averageHands, closeTo(averageHands, 1e-9));
      expect(result.medianHands, closeTo(medianHands, 1e-9));
      expect(result.averageCycles, closeTo(averageCycles, 1e-9));
      expect(result.averageFinalNetResult, closeTo(averageNet, 1e-9));
      expect(result.averageCumulativeProfit, closeTo(averageCumulative, 1e-9));
      for (final session in result.sessions) {
        expect(session.endReason, anyOf(SessionEndReason.bankruptcy, SessionEndReason.maxBetLoss));
        expect(session.cumulativeProfitBeforeBankruptcy, closeTo(session.netResult + 511, 1e-9));
      }
    });
  });
  test("ゲーム用の1ハンドログは既存セッション結果と一致する", () async {
    const config = SimulatorConfig(
      masterSeed: 8675309,
      sessionCount: 1,
      initialBankroll: 1000000,
      profitTarget: 1000000,
      maxHands: 12,
      maxBetLossAction: MaxBetLossAction.continueAtMaximum,
    );
    final result = await const SimulationEngine().run(
      config,
      collectDetails: true,
    );
    final session = result.sessions.single;
    expect(session.handCount, 12);
    expect(session.details, hasLength(session.handCount));
    expect(session.details.last.balance, session.finalBalance);
    expect(session.details.last.cycleCount, session.cycleCount);
    expect(session.details.every((hand) => hand.cardsRemaining >= 0), isTrue);
  });

}
