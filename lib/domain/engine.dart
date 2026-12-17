import 'dart:async';
import 'dart:math' as math;

import 'baccarat.dart';
import 'card.dart';
import 'config.dart';
import 'random.dart';
import 'shoe.dart';
import 'strategy.dart';

enum SessionEndReason {
  profitTarget,
  bankruptcy,
  maxBetLoss,
  stopLoss,
  maxHands,
  maxCycles,
  maxTableMoves,
}

extension SessionEndReasonLabel on SessionEndReason {
  String get japanese => switch (this) {
    SessionEndReason.profitTarget => '利益目標',
    SessionEndReason.bankruptcy => '破産',
    SessionEndReason.maxBetLoss => '最大ベット敗北',
    SessionEndReason.stopLoss => 'ストップロス',
    SessionEndReason.maxHands => '最大ハンド数',
    SessionEndReason.maxCycles => '最大サイクル数',
    SessionEndReason.maxTableMoves => '最大卓移動数',
  };
}

class CancellationToken {
  bool isCancelled = false;
  void cancel() => isCancelled = true;
}

class DetailedHandLog {
  const DetailedHandLog({
    required this.session,
    required this.hand,
    required this.shoe,
    required this.shoeAfterHand,
    required this.tableMoves,
    required this.tableMovesAfterHand,
    required this.movedToNewTable,
    required this.startedNewShoe,
    required this.stage,
    required this.lossStepAtBet,
    required this.betOn,
    required this.bet,
    required this.playerCards,
    required this.playerTotal,
    required this.bankerCards,
    required this.bankerTotal,
    required this.outcome,
    required this.balance,
    required this.cycleCount,
    required this.cardsRemaining,
    required this.cardsRemainingBeforeHand,
  });

  final int session;
  final int hand;
  final int shoe;
  final int shoeAfterHand;
  final int tableMoves;
  final int tableMovesAfterHand;
  final bool movedToNewTable;
  final bool startedNewShoe;
  final StrategyStage stage;
  final int lossStepAtBet;
  final BetSide betOn;
  final double bet;
  final List<Card> playerCards;
  final int playerTotal;
  final List<Card> bankerCards;
  final int bankerTotal;
  final HandOutcome outcome;
  final double balance;
  final int cycleCount;
  final int cardsRemaining;
  final int cardsRemainingBeforeHand;

  List<String> toCsvRow() => [
    "$session",
    "$hand",
    "$shoe",
    "$shoeAfterHand",
    "$tableMoves",
    "$tableMovesAfterHand",
    "$movedToNewTable",
    "$startedNewShoe",
    stage.japanese,
    "$lossStepAtBet",
    betOn.name,
    _number(bet),
    playerCards.map((card) => card.shortLabel).join(" "),
    "$playerTotal",
    bankerCards.map((card) => card.shortLabel).join(" "),
    "$bankerTotal",
    outcome.japanese,
    _number(balance),
    "$cycleCount",
    "$cardsRemaining",
    "$cardsRemainingBeforeHand",
  ];
}

class SessionRecord {
  const SessionRecord({
    required this.finalBalance,
    required this.netResult,
    required this.handCount,
    required this.tableMoves,
    required this.cycleCount,
    required this.cumulativeProfitBeforeBankruptcy,
    required this.endReason,
    required this.details,
  });

  final double finalBalance;
  final double netResult;
  final int handCount;
  final int tableMoves;
  final int cycleCount;
  final double? cumulativeProfitBeforeBankruptcy;
  final SessionEndReason endReason;
  final List<DetailedHandLog> details;
}

class HistogramBin {
  const HistogramBin(this.fromInclusive, this.toExclusive, this.count);
  final int fromInclusive;
  final int toExclusive;
  final int count;
}

class ConfidenceInterval {
  const ConfidenceInterval(this.low, this.high);
  final double low;
  final double high;
}

class SimulationResult {
  const SimulationResult({
    required this.requestedSessions,
    required this.completedSessions,
    required this.wasCancelled,
    required this.targetReachedRate,
    required this.bankruptcyRate,
    required this.otherTerminationRate,
    required this.expectedNetResult,
    required this.averageFinalNetResult,
    required this.averageHands,
    required this.medianHands,
    required this.averageCycles,
    required this.averageCumulativeProfit,
    required this.runUntilBankruptcy,
    required this.averageTableMoves,
    required this.targetReached95Ci,
    required this.expectedNet95Ci,
    required this.histogram,
    required this.endReasonCounts,
    required this.sessions,
    required this.details,
  });

  final int requestedSessions;
  final int completedSessions;
  final bool wasCancelled;
  final double targetReachedRate;
  final double bankruptcyRate;
  final double otherTerminationRate;
  final double expectedNetResult;
  final double averageFinalNetResult;
  final double averageHands;
  final double medianHands;
  final double averageCycles;
  final double averageCumulativeProfit;
  final bool runUntilBankruptcy;
  final double averageTableMoves;
  final ConfidenceInterval targetReached95Ci;
  final ConfidenceInterval expectedNet95Ci;
  final List<HistogramBin> histogram;
  final Map<SessionEndReason, int> endReasonCounts;
  final List<SessionRecord> sessions;
  final List<DetailedHandLog> details;

  String toCsv() {
    final rows = <List<String>>[
      [
        'session',
        'hand',
        'shoe',
        'shoe_after_hand',
        'table_moves',
        'table_moves_after_hand',
        'moved_to_new_table',
        'started_new_shoe',
        'stage',
        'loss_step_at_bet',
        'bet_on',
        'bet',
        'player_cards',
        'player_total',
        'banker_cards',
        'banker_total',
        'outcome',
        'balance',
        'cycle_count',
        'cards_remaining',
        'cards_remaining_before_hand',
      ],
      for (final row in details) row.toCsvRow(),
    ];
    return rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
  }
}

class ComparisonScenario {
  const ComparisonScenario({required this.name, required this.config});
  final String name;
  final SimulatorConfig config;
}

class ComparisonResult {
  const ComparisonResult({required this.scenario, required this.result});
  final ComparisonScenario scenario;
  final SimulationResult result;
}

class SimulationEngine {
  const SimulationEngine();

  Future<SimulationResult> run(
    SimulatorConfig config, {
    CancellationToken? cancellationToken,
    void Function(int completed, int total)? onProgress,
    int chunkSize = 50,
    bool collectDetails = false,
  }) async {
    final errors = config.validate();
    if (errors.isNotEmpty) throw ArgumentError(errors.join('\n'));
    if (chunkSize < 1) throw ArgumentError.value(chunkSize, 'chunkSize');
    final records = <SessionRecord>[];
    final shouldLog = config.sessionCount <= 100 || collectDetails;
    for (var index = 0; index < config.sessionCount; index++) {
      if (cancellationToken?.isCancelled ?? false) break;
      records.add(_runSession(config, index, keepDetails: shouldLog));
      final completed = index + 1;
      if (completed % chunkSize == 0 || completed == config.sessionCount) {
        onProgress?.call(completed, config.sessionCount);
        await Future<void>.delayed(Duration.zero);
      }
    }
    final cancelled = cancellationToken?.isCancelled ?? false;
    return _summarize(config, records, cancelled);
  }

  Future<List<ComparisonResult>> runComparisons(
    List<ComparisonScenario> scenarios, {
    required CancellationToken cancellationToken,
    void Function(int completed, int total)? onProgress,
    bool collectDetails = false,
  }) async {
    final results = <ComparisonResult>[];
    final totalWork = scenarios.fold<int>(
      0,
      (sum, scenario) => sum + scenario.config.sessionCount,
    );
    var completedWork = 0;
    for (final scenario in scenarios) {
      if (cancellationToken.isCancelled) break;
      final result = await run(
        scenario.config,
        cancellationToken: cancellationToken,
        collectDetails: collectDetails,
        onProgress: (completed, _) {
          onProgress?.call(completedWork + completed, totalWork);
        },
      );
      results.add(ComparisonResult(scenario: scenario, result: result));
      completedWork += result.completedSessions;
      if (result.wasCancelled) break;
    }
    return List.unmodifiable(results);
  }

  SessionRecord _runSession(
    SimulatorConfig config,
    int sessionIndex, {
    required bool keepDetails,
  }) {
    var balance = config.initialBankroll.toDouble();
    var lossStep = 0;
    var hands = 0;
    var tableMoves = 0;
    var shoeIndex = 0;
    var completedCycles = 0;
    HandOutcome? previousOutcome;
    var shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
    final details = <DetailedHandLog>[];
    final bettingStrategy = PresetBettingStrategy(config.betTarget);
    final decisionRandom = Xoshiro128(
      deriveSeed(config.masterSeed, sessionIndex, 0x52414e44, 0),
    );
    SessionEndReason? reason;

    while (reason == null) {
      if (balance <= 0) {
        reason = SessionEndReason.bankruptcy;
        break;
      }
      if (!config.runUntilBankruptcy && balance >= config.initialBankroll + config.profitTarget) {
        reason = SessionEndReason.profitTarget;
        break;
      }
      if (config.maxHands != null && hands >= config.maxHands!) {
        reason = SessionEndReason.maxHands;
        break;
      }
      if (config.maxCycles != null && completedCycles >= config.maxCycles!) {
        reason = SessionEndReason.maxCycles;
        break;
      }
      if (config.maxTableMoves != null && tableMoves >= config.maxTableMoves!) {
        reason = SessionEndReason.maxTableMoves;
        break;
      }

      if (!shoe.canDealHand) {
        shoeIndex++;
        shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
      }
      final suggestedBet = betForStep(
        step: lossStep,
        baseUnit: config.baseUnit,
        multiplier: config.multiplier,
        maxBet: config.maxBet,
        maxSteps: config.maxSteps,
      );
      if (balance + 1e-9 < suggestedBet &&
          config.insufficientFundsAction ==
              InsufficientFundsAction.stopSession) {
        reason = SessionEndReason.bankruptcy;
        break;
      }
      final wager = math.min(balance, suggestedBet);
      final betOn = bettingStrategy.choose(
        BettingContext(
          previousOutcome: previousOutcome,
          random: decisionRandom,
        ),
      );
      final cardsRemainingBeforeHand = shoe.cardsRemaining;
      final handShoeIndex = shoeIndex;
      final handTableMoves = tableMoves;
      final lossStepAtBet = lossStep;
      final hand = BaccaratHand.deal(shoe);
      if (hand == null) {
        shoeIndex++;
        shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
        continue;
      }
      final net = payoutFor(
        betOn: betOn,
        outcome: hand.outcome,
        amount: wager,
        noCommission: config.noCommission,
        bankerCommission: config.bankerCommission,
        bankerFinalTotal: hand.bankerTotal,
        tiePayout: config.tiePayout,
      );
      balance += net;
      hands++;
      final shoeEnded = shoe.finishHand();
      final betWon = switch (betOn) {
        BetSide.player => hand.outcome == HandOutcome.playerWin,
        BetSide.banker => hand.outcome == HandOutcome.bankerWin,
        BetSide.tie => hand.outcome == HandOutcome.tie,
      };
      final transition = settleStrategyStep(
        lossStep: lossStep,
        outcome: hand.outcome,
        betWon: betWon,
        shoeEnded: shoeEnded,
        baseUnit: config.baseUnit,
        multiplier: config.multiplier,
        maxBet: config.maxBet,
        maxSteps: config.maxSteps,
        maxBetLossAction: config.maxBetLossAction,
      );

      if (hand.outcome != HandOutcome.tie) previousOutcome = hand.outcome;
      if (hand.outcome == HandOutcome.tie) {
        lossStep = transition.nextLossStep;
        if (transition.startNewShoe) {
          shoeIndex++;
          shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
        }
      } else if (transition.cycleCompleted) {
        completedCycles++;
        lossStep = transition.nextLossStep;
        if (transition.moveToNewTable) {
          tableMoves++;
          shoeIndex = 0;
          shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
        } else if (transition.startNewShoe) {
          shoeIndex++;
          shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
        }
      } else {
        if (balance <= 0) {
          reason = SessionEndReason.bankruptcy;
        } else if (transition.stopAfterMaxBetLoss) {
          reason = SessionEndReason.maxBetLoss;
        } else {
          lossStep = transition.nextLossStep;
          if (transition.moveToNewTable) {
            tableMoves++;
            shoeIndex = 0;
            shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
          } else if (transition.startNewShoe) {
            shoeIndex++;
            shoe = _newShoe(config, sessionIndex, tableMoves, shoeIndex);
          }
        }
      }

      if (keepDetails) details.add(DetailedHandLog(session: sessionIndex + 1, hand: hands, shoe: handShoeIndex + 1, shoeAfterHand: shoeIndex + 1, tableMoves: handTableMoves, tableMovesAfterHand: tableMoves, movedToNewTable: transition.moveToNewTable, startedNewShoe: transition.startNewShoe, stage: transition.stageAtBet, lossStepAtBet: lossStepAtBet, betOn: betOn, bet: wager, playerCards: hand.playerCards, playerTotal: hand.playerTotal, bankerCards: hand.bankerCards, bankerTotal: hand.bankerTotal, outcome: hand.outcome, balance: balance, cycleCount: completedCycles, cardsRemaining: shoe.cardsRemaining, cardsRemainingBeforeHand: cardsRemainingBeforeHand));
      if (reason == null &&
          transition.moveToNewTable &&
          config.maxTableMoves != null &&
          tableMoves >= config.maxTableMoves!) {
        reason = SessionEndReason.maxTableMoves;
      }

      if (reason != null) break;
      if (!config.runUntilBankruptcy && balance >= config.initialBankroll + config.profitTarget) {
        reason = SessionEndReason.profitTarget;
      } else if (balance <= 0) {
        reason = SessionEndReason.bankruptcy;
      } else if (config.stopLoss != null &&
          balance <= config.initialBankroll - config.stopLoss!) {
        reason = SessionEndReason.stopLoss;
      } else if (config.maxHands != null && hands >= config.maxHands!) {
        reason = SessionEndReason.maxHands;
      } else if (config.maxCycles != null &&
          completedCycles >= config.maxCycles!) {
        reason = SessionEndReason.maxCycles;
      } else if (config.maxTableMoves != null &&
          tableMoves >= config.maxTableMoves!) {
        reason = SessionEndReason.maxTableMoves;
      }
    }

    final netResult = balance - config.initialBankroll;
    var bankruptcyLossSeries = 0.0;
    for (var step = 0; step <= config.maxSteps; step++) {
      bankruptcyLossSeries += betForStep(
        step: step,
        baseUnit: config.baseUnit,
        multiplier: config.multiplier,
        maxBet: config.maxBet,
        maxSteps: config.maxSteps,
      );
    }
    final endedByBankruptcy =
        reason == SessionEndReason.bankruptcy ||
        reason == SessionEndReason.maxBetLoss;
    final cumulativeProfitBeforeBankruptcy =
        config.runUntilBankruptcy && endedByBankruptcy
        ? netResult + bankruptcyLossSeries
        : null;
    return SessionRecord(
      finalBalance: balance,
      netResult: netResult,
      handCount: hands,
      tableMoves: tableMoves,
      cycleCount: completedCycles + (config.runUntilBankruptcy && endedByBankruptcy ? 1 : 0),
      cumulativeProfitBeforeBankruptcy: cumulativeProfitBeforeBankruptcy,
      endReason: reason,
      details: List.unmodifiable(details),
    );
  }

  BaccaratShoe _newShoe(
    SimulatorConfig config,
    int sessionIndex,
    int tableVisit,
    int shoeIndex,
  ) => BaccaratShoe.create(
    seed: deriveSeed(config.masterSeed, sessionIndex, tableVisit, shoeIndex),
    cutCardFromEnd: config.cutCardFromEnd,
    extraHandsAfterCut: config.extraHandsAfterCut,
    zeroValueBurnCards: config.zeroValueBurnCards,
  );

  SimulationResult _summarize(
    SimulatorConfig config,
    List<SessionRecord> sessions,
    bool cancelled,
  ) {
    final count = sessions.length;
    final reasonCounts = <SessionEndReason, int>{
      for (final reason in SessionEndReason.values) reason: 0,
    };
    for (final session in sessions) {
      reasonCounts[session.endReason] = reasonCounts[session.endReason]! + 1;
    }
    final successes = reasonCounts[SessionEndReason.profitTarget]!;
    final bankruptcies =
        reasonCounts[SessionEndReason.bankruptcy]! +
        reasonCounts[SessionEndReason.maxBetLoss]!;
    final other = count - successes - bankruptcies;
    final nets = sessions.map((session) => session.netResult).toList();
    final mean = count == 0 ? 0.0 : nets.reduce((a, b) => a + b) / count;
    final handsMean = count == 0
        ? 0.0
        : sessions.fold<int>(0, (sum, item) => sum + item.handCount) / count;
    final cyclesMean = count == 0
        ? 0.0
        : sessions.fold<int>(0, (sum, item) => sum + item.cycleCount) / count;
    final sortedHands = sessions.map((item) => item.handCount).toList()..sort();
    final medianHands = count == 0
        ? 0.0
        : count.isOdd
        ? sortedHands[count ~/ 2].toDouble()
        : (sortedHands[count ~/ 2 - 1] + sortedHands[count ~/ 2]) / 2;
    final cumulativeProfits = sessions
        .map((session) => session.cumulativeProfitBeforeBankruptcy)
        .whereType<double>()
        .toList();
    final cumulativeProfitMean = cumulativeProfits.isEmpty
        ? 0.0
        : cumulativeProfits.reduce((a, b) => a + b) / cumulativeProfits.length;
    final movesMean = count == 0
        ? 0.0
        : sessions.fold<int>(0, (sum, item) => sum + item.tableMoves) / count;
    final targetRate = count == 0 ? 0.0 : successes / count;
    final targetInterval = _wilsonInterval(successes, count);
    final standardDeviation = count < 2
        ? 0.0
        : math.sqrt(
            nets.fold<double>(
                  0,
                  (sum, value) => sum + math.pow(value - mean, 2),
                ) /
                (count - 1),
          );
    final netMargin = count == 0
        ? 0.0
        : 1.96 * standardDeviation / math.sqrt(count);
    final allDetails = sessions.expand((session) => session.details).toList();
    final histogramCounts = <int, int>{};
    for (final net in nets) {
      final bucket = (net / 10).floor() * 10;
      histogramCounts[bucket] = (histogramCounts[bucket] ?? 0) + 1;
    }
    final histogram = histogramCounts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return SimulationResult(
      requestedSessions: config.sessionCount,
      completedSessions: count,
      wasCancelled: cancelled,
      targetReachedRate: targetRate,
      bankruptcyRate: count == 0 ? 0 : bankruptcies / count,
      otherTerminationRate: count == 0 ? 0 : other / count,
      expectedNetResult: mean,
      averageFinalNetResult: mean,
      averageCycles: cyclesMean,
      medianHands: medianHands,
      averageCumulativeProfit: cumulativeProfitMean,
      runUntilBankruptcy: config.runUntilBankruptcy,
      averageHands: handsMean,
      averageTableMoves: movesMean,
      targetReached95Ci: targetInterval,
      expectedNet95Ci: ConfidenceInterval(mean - netMargin, mean + netMargin),
      histogram: List.unmodifiable(
        histogram.map(
          (entry) => HistogramBin(entry.key, entry.key + 10, entry.value),
        ),
      ),
      endReasonCounts: Map.unmodifiable(reasonCounts),
      sessions: List.unmodifiable(sessions),
      details: List.unmodifiable(allDetails),
    );
  }

  ConfidenceInterval _wilsonInterval(int successes, int count) {
    if (count == 0) return const ConfidenceInterval(0, 0);
    const z = 1.96;
    final p = successes / count;
    final z2 = z * z;
    final denominator = 1 + z2 / count;
    final center = (p + z2 / (2 * count)) / denominator;
    final margin =
        z *
        math.sqrt(p * (1 - p) / count + z2 / (4 * count * count)) /
        denominator;
    return ConfidenceInterval(
      (center - margin).clamp(0, 1),
      (center + margin).clamp(0, 1),
    );
  }
}

String _number(num value) => value.toStringAsFixed(2);

String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';
