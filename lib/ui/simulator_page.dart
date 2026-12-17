import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/baccarat.dart';
import '../domain/card.dart' as domain;
import '../domain/config.dart';
import '../domain/engine.dart';
import '../domain/strategy.dart';
import 'casino_theme.dart';

class RoadPosition {
  const RoadPosition(this.column, this.row);

  final int column;
  final int row;

  @override
  bool operator ==(Object other) =>
      other is RoadPosition && other.column == column && other.row == row;

  @override
  int get hashCode => Object.hash(column, row);
}

class BigRoadCell {
  const BigRoadCell({
    required this.position,
    required this.outcome,
    this.tieCount = 0,
  });

  final RoadPosition position;
  final HandOutcome outcome;
  final int tieCount;

  BigRoadCell withTie() =>
      BigRoadCell(position: position, outcome: outcome, tieCount: tieCount + 1);
}

/// The Big Road is scoped to one table visit, so table moves clear it.
class BigRoad {
  static const int rowCount = 6;

  final Map<RoadPosition, BigRoadCell> _cells = {};
  RoadPosition? _lastPosition;
  HandOutcome? _lastSide;
  bool _dragonTail = false;

  List<BigRoadCell> get cells => List.unmodifiable(_cells.values);
  int get columnCount => _cells.keys.fold<int>(
    0,
    (max, position) => position.column + 1 > max ? position.column + 1 : max,
  );

  void add(HandOutcome outcome) {
    final last = _lastPosition;
    if (outcome == HandOutcome.tie) {
      if (last == null) {
        const position = RoadPosition(0, 0);
        final current = _cells[position];
        _cells[position] = current == null
            ? const BigRoadCell(
                position: position,
                outcome: HandOutcome.tie,
                tieCount: 1,
              )
            : current.withTie();
      } else {
        _cells[last] = _cells[last]!.withTie();
      }
      return;
    }
    if (last == null) {
      final first = _nextFreeInRow(0, 0);
      _place(first, outcome);
      _lastPosition = first;
      _lastSide = outcome;
      return;
    }

    late RoadPosition next;
    if (outcome == _lastSide) {
      if (_dragonTail || last.row == rowCount - 1) {
        _dragonTail = true;
        next = _nextFreeInRow(last.column + 1, last.row);
      } else {
        final down = RoadPosition(last.column, last.row + 1);
        if (!_cells.containsKey(down)) {
          next = down;
        } else {
          _dragonTail = true;
          next = _nextFreeInRow(last.column + 1, last.row);
        }
      }
    } else {
      _dragonTail = false;
      next = _nextFreeInRow(last.column + 1, 0);
    }

    _place(next, outcome);
    _lastPosition = next;
    _lastSide = outcome;
  }

  void clear() {
    _cells.clear();
    _lastPosition = null;
    _lastSide = null;
    _dragonTail = false;
  }

  void _place(RoadPosition position, HandOutcome outcome) {
    _cells[position] = BigRoadCell(position: position, outcome: outcome);
  }

  RoadPosition _nextFreeInRow(int column, int row) {
    var candidate = RoadPosition(column, row);
    while (_cells.containsKey(candidate)) {
      candidate = RoadPosition(candidate.column + 1, row);
    }
    return candidate;
  }
}

class _VisibleCard {
  const _VisibleCard({required this.isPlayer, required this.card});

  final bool isPlayer;
  final domain.Card card;
}

class GameReplayHelpers {
  static int speedFromSlider(double value) =>
      math.pow(100, value.clamp(0.0, 1.0)).round().clamp(1, 100).toInt();

  static double sliderFromSpeed(int speed) =>
      math.log(speed.clamp(1, 100)) / math.log(100);

  static Duration cardDelay(int speed) {
    final bounded = speed.clamp(1, 100);
    if (bounded >= 25) return Duration.zero;
    return Duration(milliseconds: (400 ~/ bounded).clamp(1, 400).toInt());
  }

  static Duration resultPause(int speed) {
    // Show a 700 ms result at 1x; keep a 50 ms flash even at 100x.
    final milliseconds = (700 / speed.clamp(1, 100)).round().clamp(50, 700);
    return Duration(milliseconds: milliseconds.toInt());
  }

  static String resultLabel(HandOutcome outcome) => switch (outcome) {
    HandOutcome.playerWin => 'PLAYER WINS!!',
    HandOutcome.bankerWin => 'BANKER WINS!!',
    HandOutcome.tie => 'TIE',
  };

  static List<_VisibleCard> _dealOrder(DetailedHandLog hand) {
    final cards = <_VisibleCard>[];
    if (hand.playerCards.isNotEmpty) {
      cards.add(_VisibleCard(isPlayer: true, card: hand.playerCards[0]));
    }
    if (hand.bankerCards.isNotEmpty) {
      cards.add(_VisibleCard(isPlayer: false, card: hand.bankerCards[0]));
    }
    if (hand.playerCards.length > 1) {
      cards.add(_VisibleCard(isPlayer: true, card: hand.playerCards[1]));
    }
    if (hand.bankerCards.length > 1) {
      cards.add(_VisibleCard(isPlayer: false, card: hand.bankerCards[1]));
    }
    if (hand.playerCards.length > 2) {
      cards.add(_VisibleCard(isPlayer: true, card: hand.playerCards[2]));
    }
    if (hand.bankerCards.length > 2) {
      cards.add(_VisibleCard(isPlayer: false, card: hand.bankerCards[2]));
    }
    return List.unmodifiable(cards);
  }

  static List<int> indexesForSkip({
    required int? activeIndex,
    required int nextIndex,
    required int handCount,
  }) => List.unmodifiable([?activeIndex, if (nextIndex < handCount) nextIndex]);
}

class GamePage extends StatefulWidget {
  const GamePage({super.key, required this.config, this.onHome});

  final SimulatorConfig config;
  final VoidCallback? onHome;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  final SimulationEngine _engine = const SimulationEngine();
  final TextEditingController _seedController = TextEditingController();
  final BigRoad _road = BigRoad();
  final List<_VisibleCard> _visibleCards = [];
  final List<DetailedHandLog> _hands = [];
  Timer? _timer;
  Timer? _noticeTimer;
  SimulationResult? _result;
  DetailedHandLog? _displayedHand;
  DetailedHandLog? _activeHand;
  SimulatorConfig? _runConfig;
  int? _activeIndex;
  int? _playedSeed;
  int _nextHandIndex = 0;
  int _speed = 1;
  bool _loading = false;
  bool _playing = false;
  bool _finished = false;
  bool _waitingForNextHand = false;
  bool _showRoad = true;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _seedController.text = widget.config.masterSeed.toString();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _noticeTimer?.cancel();
    _seedController.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (_loading || _finished) return;
    if (_result == null) {
      await _prepareAndPlay();
      return;
    }
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    if (_waitingForNextHand || _activeHand == null) {
      _startNextHand();
    } else {
      _scheduleCard();
    }
  }

  Future<void> _prepareAndPlay() async {
    final seed = int.tryParse(_seedController.text);
    if (seed == null || seed < 0 || seed > 0xffffffff) {
      _showMessage("シードは0〜4,294,967,295で入力してください");
      return;
    }
    final config = presetConfig(
      CasinoPreset.paradiseCity,
      widget.config.copyWith(masterSeed: seed, sessionCount: 1),
    );
    final errors = config.validate();
    if (errors.isNotEmpty) {
      _showMessage(errors.first);
      return;
    }

    _timer?.cancel();
    setState(() {
      _loading = true;
      _playing = true;
      _finished = false;
      _notice = null;
    });
    try {
      final result = await _engine.run(config, collectDetails: true);
      if (!mounted) return;
      setState(() {
        _result = result;
        _runConfig = config;
        _playedSeed = seed;
        _hands
          ..clear()
          ..addAll(
            result.sessions.isEmpty ? const [] : result.sessions.first.details,
          );
        _nextHandIndex = 0;
        _activeHand = null;
        _activeIndex = null;
        _displayedHand = null;
        _visibleCards.clear();
        _road.clear();
        _loading = false;
      });
      if (_hands.isEmpty) {
        setState(() {
          _playing = false;
          _finished = true;
        });
      } else {
        _startNextHand();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _playing = false;
        });
        _showMessage("ゲームを準備できませんでした: $error");
      }
    }
  }

  void _startNextHand() {
    if (_nextHandIndex >= _hands.length) {
      setState(() {
        _activeHand = null;
        _activeIndex = null;
        _playing = false;
        _finished = true;
        _waitingForNextHand = false;
      });
      return;
    }
    final index = _nextHandIndex++;
    setState(() {
      _waitingForNextHand = false;
      _activeIndex = index;
      _activeHand = _hands[index];
      _displayedHand = _activeHand;
      _visibleCards.clear();
    });
    if (_playing) _scheduleCard();
  }

  void _scheduleCard() {
    final hand = _activeHand;
    if (!_playing || hand == null) return;
    final sequence = GameReplayHelpers._dealOrder(hand);
    if (_visibleCards.length >= sequence.length) {
      _completeHand();
      return;
    }
    _timer?.cancel();
    _timer = Timer(GameReplayHelpers.cardDelay(_speed), () {
      if (!mounted || !_playing || _activeHand == null) return;
      setState(() => _visibleCards.add(sequence[_visibleCards.length]));
      if (_visibleCards.length >= sequence.length) {
        _completeHand();
      } else {
        _scheduleCard();
      }
    });
  }

  void _completeHand({bool continuePlayback = true}) {
    final hand = _activeHand;
    if (hand == null) return;
    _timer?.cancel();
    _road.add(hand.outcome);
    final next = _nextHandIndex < _hands.length ? _hands[_nextHandIndex] : null;
    final waitForNextHand = continuePlayback && _playing && next != null;
    String? notice;
    if (hand.movedToNewTable) {
      // Real casinos use a fresh Big Road at a new table.
      _road.clear();
      notice = next == null ? "卓移動・新シュー" : "${next.stage.japanese}へ移動・新シュー";
    } else if (hand.startedNewShoe) {
      notice = "新シュー";
    }
    setState(() {
      _activeHand = null;
      _activeIndex = null;
      _displayedHand = hand;
      _visibleCards
        ..clear()
        ..addAll(GameReplayHelpers._dealOrder(hand));
      _waitingForNextHand = waitForNextHand;
      if (notice != null) _notice = notice;
      if (_nextHandIndex >= _hands.length) {
        _finished = true;
        _playing = false;
      }
    });
    if (notice != null) {
      _noticeTimer?.cancel();
      _noticeTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && _notice == notice) setState(() => _notice = null);
      });
    }
    if (waitForNextHand) {
      _timer = Timer(GameReplayHelpers.resultPause(_speed), () {
        if (!mounted || !_playing || !_waitingForNextHand) return;
        _startNextHand();
      });
    }
  }

  void _skipToNextHand() {
    if (_waitingForNextHand) {
      _timer?.cancel();
      setState(() => _waitingForNextHand = false);
      _startNextHand();
      return;
    }
    final indexes = GameReplayHelpers.indexesForSkip(
      activeIndex: _activeIndex,
      nextIndex: _nextHandIndex,
      handCount: _hands.length,
    );
    if (indexes.isEmpty) return;
    final resumeAfterSkip = _playing;
    _timer?.cancel();
    setState(() => _playing = false);

    for (final index in indexes) {
      if (_activeIndex == index && _activeHand != null) {
        setState(
          () => _visibleCards
            ..clear()
            ..addAll(GameReplayHelpers._dealOrder(_activeHand!)),
        );
        _completeHand(continuePlayback: false);
      } else if (index == _nextHandIndex) {
        _startNextHand();
        if (_activeHand != null) {
          setState(
            () => _visibleCards
              ..clear()
              ..addAll(GameReplayHelpers._dealOrder(_activeHand!)),
          );
          _completeHand(continuePlayback: false);
        }
      }
    }

    if (resumeAfterSkip && !_finished) {
      setState(() => _playing = true);
      _timer = Timer(const Duration(milliseconds: 100), _startNextHand);
    }
  }

  void _reset() {
    _timer?.cancel();
    _noticeTimer?.cancel();
    _road.clear();
    setState(() {
      _result = null;
      _runConfig = null;
      _playedSeed = null;
      _hands.clear();
      _visibleCards.clear();
      _displayedHand = null;
      _activeHand = null;
      _activeIndex = null;
      _nextHandIndex = 0;
      _playing = false;
      _finished = false;
      _waitingForNextHand = false;
      _loading = false;
      _notice = null;
    });
  }

  void _restartSameSession() {
    if (_result == null) {
      _prepareAndPlay();
      return;
    }
    _timer?.cancel();
    _noticeTimer?.cancel();
    _road.clear();
    setState(() {
      _nextHandIndex = 0;
      _activeHand = null;
      _activeIndex = null;
      _displayedHand = null;
      _visibleCards.clear();
      _playing = true;
      _finished = false;
      _waitingForNextHand = false;
      _notice = null;
    });
    _startNextHand();
  }

  void _changeSpeed(double value) {
    final speed = GameReplayHelpers.speedFromSlider(value);
    if (speed == _speed) return;
    setState(() => _speed = speed);
    if (_playing && _activeHand != null) _scheduleCard();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<domain.Card> _cardsFor(bool player) => _visibleCards
      .where((entry) => entry.isPlayer == player)
      .map((entry) => entry.card)
      .toList();

  int _totalFor(bool player) =>
      _cardsFor(player).fold<int>(0, (sum, card) => sum + card.baccaratValue) %
      10;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text("ゲーム画面"),
      backgroundColor: CasinoPalette.background,
      foregroundColor: CasinoPalette.cream,
      leading: IconButton(
        tooltip: "ホームへ戻る",
        onPressed: widget.onHome ?? () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.home_outlined),
      ),
    ),
    body: LayoutBuilder(
      builder: (context, constraints) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            children: [
              _seedPanel(),
              const SizedBox(height: 12),
              _controlPanel(),
              const SizedBox(height: 12),
              if (_notice != null) _noticePanel(),
              _tablePanel(constraints.maxWidth < 620),
              const SizedBox(height: 12),
              _statusPanel(),
              if (_showRoad) ...[const SizedBox(height: 12), _roadPanel()],
              if (_finished && _result != null) ...[
                const SizedBox(height: 12),
                _resultPanel(),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _seedPanel() => Card(
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("シード指定", style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _seedController,
                  enabled: !_loading && _result == null,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: "シード",
                    hintText: "0〜4,294,967,295",
                    prefixIcon: Icon(Icons.tag),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "現在のシード: ${_playedSeed ?? (_seedController.text.isEmpty ? "未設定" : _seedController.text)}",
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            "同じシードと条件で同じシューを再生できます。Paradise City風の手順を使います。",
            style: TextStyle(color: CasinoPalette.mutedText, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _controlPanel() => Card(
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _loading || _finished ? null : _play,
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                label: Text(
                  _loading
                      ? "準備中…"
                      : _playing
                      ? "一時停止"
                      : "再生／再開",
                ),
              ),
              OutlinedButton.icon(
                onPressed:
                    _loading ||
                        _result == null ||
                        (_activeHand == null && _nextHandIndex >= _hands.length)
                    ? null
                    : _skipToNextHand,
                icon: const Icon(Icons.skip_next),
                label: const Text("次ハンドへスキップ"),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _reset,
                icon: const Icon(Icons.restart_alt),
                label: const Text("リセット"),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _showRoad = !_showRoad),
                icon: Icon(_showRoad ? Icons.visibility_off : Icons.visibility),
                label: Text(_showRoad ? "大路 OFF" : "大路 ON"),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text("速度"),
              Expanded(
                child: Slider(
                  value: GameReplayHelpers.sliderFromSpeed(_speed),
                  min: 0,
                  max: 1,
                  divisions: 100,
                  label: "$_speed倍",
                  onChanged: _changeSpeed,
                ),
              ),
              SizedBox(
                width: 58,
                child: Text("$_speed倍", textAlign: TextAlign.end),
              ),
            ],
          ),
          if (_loading) const LinearProgressIndicator(),
        ],
      ),
    ),
  );

  Widget _noticePanel() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: CasinoPalette.noticeSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: CasinoPalette.gold),
    ),
    child: Row(
      children: [
        const Icon(Icons.swap_horiz, color: CasinoPalette.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _notice!,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: CasinoPalette.cream,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _tablePanel(bool compact) {
    final playerCards = _cardsFor(true);
    final bankerCards = _cardsFor(false);
    final casinoColors = CasinoColors.of(context);
    final revealed = _activeHand == null && _displayedHand != null;
    final outcome = revealed ? _displayedHand!.outcome : null;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [CasinoPalette.felt, CasinoPalette.feltHighlight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: CasinoPalette.shadow,
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.casino_outlined, color: CasinoPalette.cream70),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "PARADISE CITY  ·  BACCARAT",
                  style: TextStyle(
                    color: CasinoPalette.cream,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Text(
                _displayedHand == null ? "待機中" : "HAND ${_displayedHand!.hand}",
                style: const TextStyle(color: CasinoPalette.cream70),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (compact) ...[
            _handPanel(
              "PLAYER",
              playerCards,
              _totalFor(true),
              casinoColors.player,
            ),
            const Divider(color: CasinoPalette.cream24, height: 24),
            _handPanel(
              "BANKER",
              bankerCards,
              _totalFor(false),
              casinoColors.banker,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _handPanel(
                    "PLAYER",
                    playerCards,
                    _totalFor(true),
                    casinoColors.player,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _handPanel(
                    "BANKER",
                    bankerCards,
                    _totalFor(false),
                    casinoColors.banker,
                  ),
                ),
              ],
            ),
          if (outcome != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: outcome == HandOutcome.playerWin
                    ? CasinoPalette.playerSurface
                    : outcome == HandOutcome.bankerWin
                    ? CasinoPalette.bankerSurface
                    : CasinoPalette.tieSurface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  GameReplayHelpers.resultLabel(outcome),
                  style: const TextStyle(
                    color: CasinoPalette.cream,
                    fontWeight: FontWeight.w900,
                    fontSize: 34,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ),
          ] else if (_activeHand != null) ...[
            const SizedBox(height: 10),
            const Text(
              "カード配布中…",
              style: TextStyle(color: CasinoPalette.cream70),
            ),
          ],
        ],
      ),
    );
  }

  Widget _handPanel(
    String title,
    List<domain.Card> cards,
    int total,
    Color accent,
  ) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accent.withValues(alpha: 0.65)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const Spacer(),
            Text(
              '$total',
              style: const TextStyle(
                color: CasinoPalette.cream,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final card in cards)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: _PlayingCard(key: ValueKey(card), card: card),
              ),
            if (cards.isEmpty) const _EmptyCard(),
          ],
        ),
      ],
    ),
  );

  Widget _statusPanel() {
    final log = _displayedHand;
    final config = _runConfig ?? widget.config;
    final active = _activeHand != null;
    final previous = active && _activeIndex != null && _activeIndex! > 0
        ? _hands[_activeIndex! - 1]
        : null;
    final step = log?.lossStepAtBet ?? 0;
    final betLabel = switch (log?.betOn) {
      BetSide.player => "プレイヤー",
      BetSide.banker => "バンカー",
      BetSide.tie => "タイ",
      null => "プレイヤー",
    };
    final balance = active
        ? previous?.balance ?? config.initialBankroll.toDouble()
        : log?.balance ?? config.initialBankroll.toDouble();
    final cycleCount = active
        ? (previous?.cycleCount ?? 0)
        : (log?.cycleCount ?? 0);
    final tableMoves = active
        ? (log?.tableMoves ?? 0)
        : (log?.tableMovesAfterHand ?? 0);
    final shoe = active ? (log?.shoe ?? 1) : (log?.shoeAfterHand ?? 1);
    final remaining = active
        ? log?.cardsRemainingBeforeHand ?? 0
        : log?.cardsRemaining ?? 0;
    return Column(
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _GameMetricCard(
              "STAGE",
              log?.stage.japanese ?? "Stage 1",
              Icons.layers_outlined,
            ),
            _GameMetricCard(
              "ベット",
              (log?.bet ?? config.baseUnit).toStringAsFixed(2),
              Icons.payments_outlined,
            ),
            _GameMetricCard(
              "残高",
              balance.toStringAsFixed(2),
              Icons.account_balance_wallet_outlined,
            ),
            _GameMetricCard("サイクル", "$cycleCount", Icons.loop),
            _GameMetricCard("卓移動", "$tableMoves", Icons.swap_horiz),
            _GameMetricCard(
              "シュー",
              "$shoe  /  残り $remaining枚",
              Icons.style_outlined,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "倍賭け進行  ·  $betLabelにベット",
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i <= config.maxSteps; i++)
                      _StepChip(
                        amount: betForStep(
                          step: i,
                          baseUnit: config.baseUnit,
                          multiplier: config.multiplier,
                          maxBet: config.maxBet,
                          maxSteps: config.maxSteps,
                        ),
                        active: i == step,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _roadPanel() {
    final byPosition = {for (final cell in _road.cells) cell.position: cell};
    final columns = math.max(1, _road.columnCount);
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.grid_on, color: CasinoPalette.gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    "大路  ·  Big Road",
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text("${_road.cells.length}件"),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              "プレイヤー=赤、バンカー=青、タイ=緑の斜線。卓移動で大路をリセットします。",
              style: TextStyle(color: CasinoPalette.mutedText, fontSize: 12),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var column = 0; column < columns; column++)
                    Column(
                      children: [
                        for (var row = 0; row < BigRoad.rowCount; row++)
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: Center(
                              child:
                                  byPosition[RoadPosition(column, row)] == null
                                  ? const SizedBox.shrink()
                                  : _RoadMarker(
                                      cell:
                                          byPosition[RoadPosition(
                                            column,
                                            row,
                                          )]!,
                                    ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultPanel() {
    final session = _result!.sessions.isEmpty ? null : _result!.sessions.first;
    final reason = session?.endReason.japanese ?? "終了";
    return Card(
      color: CasinoPalette.surfaceRaised,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "セッション終了：$reason",
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text:
                        "最終残高 ${(session?.finalBalance ?? 0).toStringAsFixed(2)}  ·  損益 ",
                  ),
                  TextSpan(
                    text: (session?.netResult ?? 0).toStringAsFixed(2),
                    style: TextStyle(
                      color: (session?.netResult ?? 0) >= 0
                          ? CasinoPalette.profit
                          : CasinoPalette.loss,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              "ハンド ${session?.handCount ?? 0}  ·  卓移動 ${session?.tableMoves ?? 0}  ·  サイクル ${session?.cycleCount ?? 0}",
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _restartSameSession,
                  icon: const Icon(Icons.replay),
                  label: const Text("同じ条件でもう一度"),
                ),
                OutlinedButton.icon(
                  onPressed:
                      widget.onHome ?? () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.home_outlined),
                  label: const Text("ホームへ戻る"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GameMetricCard extends StatelessWidget {
  const _GameMetricCard(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 168,
    child: Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Row(
          children: [
            Icon(icon, color: CasinoPalette.gold, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: CasinoPalette.mutedText,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.amount, required this.active});

  final double amount;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: active ? CasinoPalette.gold : CasinoPalette.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: active ? CasinoPalette.gold : CasinoPalette.border,
      ),
    ),
    child: Text(
      amount == amount.roundToDouble()
          ? amount.toInt().toString()
          : amount.toStringAsFixed(2),
      style: TextStyle(
        color: active ? CasinoPalette.background : CasinoPalette.cream,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _PlayingCard extends StatelessWidget {
  const _PlayingCard({super.key, required this.card});

  final domain.Card card;

  @override
  Widget build(BuildContext context) {
    final red =
        card.suit == domain.Suit.hearts || card.suit == domain.Suit.diamonds;
    final color = red ? CasinoPalette.cardRed : CasinoPalette.cardInk;
    return Container(
      width: 58,
      height: 86,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      decoration: BoxDecoration(
        color: CasinoPalette.cardFace,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CasinoPalette.border),
        boxShadow: const [
          BoxShadow(
            color: CasinoPalette.shadow,
            blurRadius: 4,
            offset: Offset(1, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            card.rank.shortName,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 16,
              height: 1,
            ),
          ),
          Text(
            card.suit.mark,
            style: TextStyle(color: color, fontSize: 13, height: 1),
          ),
          Expanded(
            child: Center(
              child: Text(
                card.suit.mark,
                style: TextStyle(color: color, fontSize: 30, height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 86,
    decoration: BoxDecoration(
      color: CasinoPalette.cream.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: CasinoPalette.cream38),
    ),
    child: const Center(
      child: Icon(Icons.style_outlined, color: CasinoPalette.cream54),
    ),
  );
}

class _RoadMarker extends StatelessWidget {
  const _RoadMarker({required this.cell});

  final BigRoadCell cell;

  @override
  Widget build(BuildContext context) {
    final initialTie = cell.outcome == HandOutcome.tie;
    final casinoColors = CasinoColors.of(context);
    final color = initialTie
        ? casinoColors.tie
        : cell.outcome == HandOutcome.playerWin
        ? casinoColors.player
        : casinoColors.banker;
    return SizedBox(
      width: 23,
      height: 23,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: initialTie ? color : Colors.transparent,
                border: Border.all(color: color, width: 2.5),
              ),
            ),
          ),
          if (cell.tieCount > 0 && !initialTie)
            Positioned.fill(child: CustomPaint(painter: _TieSlashPainter())),
          if (cell.tieCount > 1)
            Positioned(
              right: -2,
              bottom: -3,
              child: Text(
                "${cell.tieCount}",
                style: const TextStyle(
                  fontSize: 8,
                  color: CasinoPalette.tie,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TieSlashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CasinoPalette.tie
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.2, size.height * 0.8),
      Offset(size.width * 0.8, size.height * 0.2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Game playback and table displays are implemented below.
class SimulatorPage extends StatefulWidget {
  const SimulatorPage({super.key, this.onHome});
  final VoidCallback? onHome;

  @override
  State<SimulatorPage> createState() => _SimulatorPageState();
}

class _SavedCondition {
  const _SavedCondition(this.name, this.config);
  final String name;
  final SimulatorConfig config;

  Map<String, Object?> toJson() => {'name': name, 'config': config.toJson()};
}

class _SimulatorPageState extends State<SimulatorPage> {
  static const _savedKey = 'baccarat_simulator.conditions.v1';
  final _engine = const SimulationEngine();
  final _controllers = <String, TextEditingController>{};
  final _savedConditions = <_SavedCondition>[];
  final _comparisonScenarios = <ComparisonScenario>[];
  SimulatorConfig _config = const SimulatorConfig();
  SimulationResult? _result;
  List<ComparisonResult> _comparisonResults = const [];
  CancellationToken? _cancellationToken;
  double _progress = 0;
  bool _running = false;
  bool _collectDetails = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _syncControllers();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_savedKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _savedConditions
          ..clear()
          ..addAll(
            decoded.map((item) {
              final map = item as Map<String, dynamic>;
              return _SavedCondition(
                map['name'] as String? ?? '保存条件',
                SimulatorConfig.fromJson(map['config'] as Map<String, dynamic>),
              );
            }),
          );
      }
    } catch (_) {
      _loadError = '保存条件を読み込めませんでした';
    }
    final shared = Uri.base.queryParameters['config'];
    final sharedConfig = shared == null
        ? null
        : SimulatorConfig.decodeShared(shared);
    if (!mounted) return;
    setState(() {
      if (sharedConfig != null && sharedConfig.validate().isEmpty) {
        _config = sharedConfig;
        _syncControllers();
      }
    });
  }

  void _syncControllers() {
    final values = <String, int?>{
      'masterSeed': _config.masterSeed,
      'sessionCount': _config.sessionCount,
      'initialBankroll': _config.initialBankroll,
      'profitTarget': _config.profitTarget,
      'baseUnit': _config.baseUnit,
      'multiplier': _config.multiplier,
      'maxBet': _config.maxBet,
      'maxSteps': _config.maxSteps,
      'stopLoss': _config.stopLoss,
      'maxHands': _config.maxHands,
      'maxCycles': _config.maxCycles,
      'maxTableMoves': _config.maxTableMoves,
      'cutCardFromEnd': _config.cutCardFromEnd,
      'extraHandsAfterCut': _config.extraHandsAfterCut,
      'zeroValueBurnCards': _config.zeroValueBurnCards,
      'tiePayout': _config.tiePayout,
    };
    for (final entry in values.entries) {
      final controller = _controllers.putIfAbsent(
        entry.key,
        () => TextEditingController(),
      );
      controller.text = entry.value?.toString() ?? '';
    }
  }

  void _numberChanged(String key, String text) {
    final parsed = int.tryParse(text);
    final optional = const {
      'stopLoss',
      'maxHands',
      'maxCycles',
      'maxTableMoves',
    };
    if (parsed == null && text.isNotEmpty) return;
    setState(() {
      if (optional.contains(key)) {
        final value = parsed;
        _config = switch (key) {
          'stopLoss' => _config.copyWith(stopLoss: value),
          'maxHands' => _config.copyWith(maxHands: value),
          'maxCycles' => _config.copyWith(maxCycles: value),
          _ => _config.copyWith(maxTableMoves: value),
        };
        return;
      }
      if (parsed == null) return;
      _config = switch (key) {
        'masterSeed' => _config.copyWith(masterSeed: parsed),
        'sessionCount' => _config.copyWith(sessionCount: parsed),
        'initialBankroll' => _config.copyWith(initialBankroll: parsed),
        'profitTarget' => _config.copyWith(profitTarget: parsed),
        'baseUnit' => _config.copyWith(baseUnit: parsed),
        'multiplier' => _config.copyWith(multiplier: parsed),
        'maxBet' => _config.copyWith(maxBet: parsed),
        'maxSteps' => _config.copyWith(maxSteps: parsed),
        'cutCardFromEnd' => _config.copyWith(
          cutCardFromEnd: parsed,
          casinoPreset: CasinoPreset.custom,
        ),
        'extraHandsAfterCut' => _config.copyWith(
          extraHandsAfterCut: parsed,
          casinoPreset: CasinoPreset.custom,
        ),
        'zeroValueBurnCards' => _config.copyWith(
          zeroValueBurnCards: parsed,
          casinoPreset: CasinoPreset.custom,
        ),
        'tiePayout' => _config.copyWith(tiePayout: parsed),
        _ => _config,
      };
    });
  }

  void _changePreset(CasinoPreset? preset) {
    if (preset == null) return;
    setState(() {
      _config = presetConfig(preset, _config);
      _syncControllers();
    });
  }

  Future<void> _run() async {
    final errors = _config.validate();
    if (errors.isNotEmpty) {
      _message(errors.first);
      return;
    }
    final token = CancellationToken();
    setState(() {
      _running = true;
      _progress = 0;
      _cancellationToken = token;
      _comparisonResults = const [];
    });
    try {
      if (_comparisonScenarios.isEmpty) {
        final result = await _engine.run(
          _config,
          cancellationToken: token,
          collectDetails: _collectDetails,
          onProgress: (completed, total) {
            if (mounted) setState(() => _progress = completed / total);
          },
        );
        if (mounted) setState(() => _result = result);
      } else {
        final scenarios = [
          ComparisonScenario(name: '現在の条件', config: _config),
          for (final scenario in _comparisonScenarios)
            ComparisonScenario(
              name: scenario.name,
              config: scenario.config.copyWith(
                masterSeed: _config.masterSeed,
                sessionCount: _config.sessionCount,
              ),
            ),
        ];
        final totalSessions = scenarios.fold<int>(
          0,
          (sum, scenario) => sum + scenario.config.sessionCount,
        );
        var completedBefore = 0;
        final results = <ComparisonResult>[];
        for (final scenario in scenarios) {
          if (token.isCancelled) break;
          final result = await _engine.run(
            scenario.config,
            cancellationToken: token,
            collectDetails: _collectDetails,
            onProgress: (completed, _) {
              if (mounted) {
                setState(
                  () =>
                      _progress = (completedBefore + completed) / totalSessions,
                );
              }
            },
          );
          results.add(ComparisonResult(scenario: scenario, result: result));
          completedBefore += result.completedSessions;
          if (result.wasCancelled) break;
        }
        if (mounted) {
          setState(() {
            _comparisonResults = results;
            _result = results.isEmpty ? null : results.first.result;
          });
        }
      }
    } catch (error) {
      if (mounted) _message('実行できませんでした: $error');
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _cancellationToken = null;
        });
      }
    }
  }

  void _cancel() {
    _cancellationToken?.cancel();
    _message('キャンセルしています…');
  }

  void _addComparison() {
    final name = '条件${_comparisonScenarios.length + 2}';
    setState(() {
      _comparisonScenarios.add(ComparisonScenario(name: name, config: _config));
    });
    _message('$nameを比較条件に追加しました。同じシードで比較します。');
  }

  void _removeComparison(int index) {
    setState(() => _comparisonScenarios.removeAt(index));
  }

  Future<void> _saveCondition() async {
    final controller = TextEditingController(
      text: '条件 ${_savedConditions.length + 1}',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('条件を保存'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '条件名'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    final saved = _SavedCondition(name, _config);
    setState(() => _savedConditions.add(saved));
    await _persistConditions();
    if (mounted) _message('「$name」を保存しました');
  }

  Future<void> _persistConditions() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _savedKey,
      jsonEncode(
        _savedConditions.map((condition) => condition.toJson()).toList(),
      ),
    );
  }

  Future<void> _deleteCondition(int index) async {
    setState(() => _savedConditions.removeAt(index));
    await _persistConditions();
  }

  void _loadCondition(SimulatorConfig config) {
    setState(() {
      _config = config;
      _syncControllers();
    });
    _message('条件を読み込みました');
  }

  Future<void> _copyShareUrl() async {
    final uri = Uri.base.replace(
      queryParameters: {
        ...Uri.base.queryParameters,
        'config': _config.encodeShared(),
      },
    );
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (mounted) _message('共有URLをコピーしました');
  }

  Future<void> _copyCsv() async {
    final result = _result;
    if (result == null || result.details.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: result.toCsv()));
    if (mounted) _message('詳細ログCSVをコピーしました');
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: CasinoPalette.background,
      appBar: AppBar(
        title: const Text('Baccarat Lab'),
        centerTitle: false,
        backgroundColor: CasinoPalette.background,
        foregroundColor: CasinoPalette.cream,
        actions: [
          if (widget.onHome != null)
            IconButton(
              tooltip: 'ホームへ戻る',
              onPressed: widget.onHome,
              icon: const Icon(Icons.home_outlined),
            ),
          IconButton(
            tooltip: '条件を保存',
            onPressed: _saveCondition,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
          IconButton(
            tooltip: '共有URLをコピー',
            onPressed: _copyShareUrl,
            icon: const Icon(Icons.link),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            children: [
              _intro(theme),
              const SizedBox(height: 16),
              _configPanel(),
              const SizedBox(height: 16),
              _savedPanel(),
              const SizedBox(height: 16),
              _runPanel(),
              if (_comparisonResults.isNotEmpty) ...[
                const SizedBox(height: 16),
                _comparisonPanel(),
              ],
              if (_result != null) ...[
                const SizedBox(height: 16),
                _resultsPanel(_result!),
              ],
              const SizedBox(height: 22),
              const Text(
                'シミュレーションは娯楽・検証用です。実際のゲーム結果を予測するものではありません。',
                textAlign: TextAlign.center,
                style: TextStyle(color: CasinoPalette.mutedText, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _intro(ThemeData theme) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        colors: [CasinoPalette.felt, CasinoPalette.feltHighlight],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return Flex(
          direction: compact ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: compact
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: compact ? 0 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '戦略を、何千回でも試す。',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: CasinoPalette.gold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '8デッキのバカラを再現し、マーチンゲール戦略の結果を比較します。',
                    style: TextStyle(color: CasinoPalette.mutedText),
                  ),
                ],
              ),
            ),
            if (!compact) const SizedBox(width: 20),
            const _VersionTag(),
          ],
        );
      },
    ),
  );

  Widget _configPanel() => _panel(
    title: 'シミュレーション条件',
    subtitle: 'プリセットを選んでから、各値を自由に調整できます。',
    trailing: TextButton.icon(
      onPressed: _copyShareUrl,
      icon: const Icon(Icons.ios_share, size: 18),
      label: const Text('共有'),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('カジノ手順'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _enumField<CasinoPreset>(
              label: 'プリセット',
              value: _config.casinoPreset,
              values: CasinoPreset.values,
              name: (value) => value.japanese,
              onChanged: _changePreset,
            ),
            _numberField('cutCardFromEnd', 'カットカード（後ろから）', width: 190),
            _numberField('extraHandsAfterCut', 'カット後の追加ハンド', width: 180),
            _numberField('zeroValueBurnCards', '10・絵札のバーン枚数', width: 190),
            _numberField('tiePayout', 'タイ配当（倍）', width: 150),
            SizedBox(
              width: 230,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'バンカー配当'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<bool>(
                    value: _config.noCommission,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: false, child: Text('5%コミッション')),
                      DropdownMenuItem(value: true, child: Text('ノーコミッション')),
                    ],
                    onChanged: (value) => setState(
                      () => _config = _config.copyWith(
                        noCommission: value,
                        casinoPreset: CasinoPreset.custom,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _SectionLabel('戦略と資金'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _numberField('initialBankroll', '予算（ユニット）', width: 160),
            _numberField('profitTarget', '利益目標（+ユニット）', width: 180),
            _numberField('baseUnit', '基本ベット', width: 140),
            _numberField('multiplier', '倍率', width: 110),
            _numberField('maxBet', '最大ベット', width: 140),
            _numberField('maxSteps', '最大ステップ', width: 145),
            _numberField('stopLoss', 'ストップロス（空欄で無効）', width: 210),
            _numberField('maxHands', '最大ハンド数（任意）', width: 190),
            _numberField('maxCycles', '最大サイクル数（任意）', width: 190),
            _numberField('maxTableMoves', '最大卓移動数（任意）', width: 190),
            _enumField<BetTargetPreset>(
              label: 'ベット先',
              value: _config.betTarget,
              values: BetTargetPreset.values,
              name: (value) => value.japanese,
              onChanged: (value) => value == null
                  ? null
                  : setState(
                      () => _config = _config.copyWith(betTarget: value),
                    ),
            ),
            _enumField<MaxBetLossAction>(
              label: '最大ベットで負けた後',
              value: _config.maxBetLossAction,
              values: MaxBetLossAction.values,
              name: (value) =>
                  value == MaxBetLossAction.stopSession ? 'セッション終了' : '上限額で継続',
              onChanged: (value) => value == null
                  ? null
                  : setState(
                      () => _config = _config.copyWith(maxBetLossAction: value),
                    ),
            ),
            _enumField<InsufficientFundsAction>(
              label: '残高不足時',
              value: _config.insufficientFundsAction,
              values: InsufficientFundsAction.values,
              name: (value) => value == InsufficientFundsAction.stopSession
                  ? 'セッション終了'
                  : '残高まで減額',
              onChanged: (value) => value == null
                  ? null
                  : setState(
                      () => _config = _config.copyWith(
                        insufficientFundsAction: value,
                      ),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _SectionLabel('実行'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _numberField('masterSeed', 'マスターシード', width: 180),
            _numberField('sessionCount', 'セッション数', width: 160),
          ],
        ),
        if (_config.sessionCount <= 100)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _collectDetails,
            onChanged: (value) =>
                setState(() => _collectDetails = value ?? false),
            title: const Text('ハンド単位の詳細ログを保存'),
            subtitle: const Text('100セッション以下では自動で記録します'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
      ],
    ),
  );

  Widget _numberField(String key, String label, {double width = 160}) =>
      SizedBox(
        width: width,
        child: TextField(
          controller: _controllers[key],
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
          ],
          onChanged: (text) => _numberChanged(key, text),
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon:
                key == 'stopLoss' ||
                    key == 'maxHands' ||
                    key == 'maxCycles' ||
                    key == 'maxTableMoves'
                ? IconButton(
                    tooltip: '無効にする',
                    onPressed: () {
                      _controllers[key]?.clear();
                      _numberChanged(key, '');
                    },
                    icon: const Icon(Icons.close, size: 16),
                  )
                : null,
          ),
        ),
      );

  Widget _enumField<T>({
    required String label,
    required T value,
    required List<T> values,
    required String Function(T) name,
    required ValueChanged<T?> onChanged,
  }) => SizedBox(
    width: 220,
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: values
              .map(
                (item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(name(item), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    ),
  );

  Widget _savedPanel() => _panel(
    title: '保存した条件',
    subtitle: 'このブラウザーに保存されます。',
    trailing: TextButton.icon(
      onPressed: _saveCondition,
      icon: const Icon(Icons.add, size: 18),
      label: const Text('現在の条件を保存'),
    ),
    child: _savedConditions.isEmpty
        ? Text(
            _loadError ?? '保存した条件はありません。右上の保存ボタンから追加できます。',
            style: const TextStyle(color: CasinoPalette.mutedText),
          )
        : Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _savedConditions.length; i++)
                InputChip(
                  label: Text(_savedConditions[i].name),
                  onPressed: () => _loadCondition(_savedConditions[i].config),
                  onDeleted: () => _deleteCondition(i),
                  deleteIcon: const Icon(Icons.close, size: 16),
                ),
            ],
          ),
  );

  Widget _runPanel() => _panel(
    title: '実行と条件比較',
    subtitle: '条件を追加すると、現在の設定と同じシードでまとめて実行します。',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _running ? _cancel : _run,
              icon: Icon(
                _running ? Icons.stop_circle_outlined : Icons.play_arrow,
              ),
              label: Text(_running ? 'キャンセル' : 'シミュレーション実行'),
              style: FilledButton.styleFrom(
                backgroundColor: _running
                    ? CasinoPalette.loss
                    : CasinoPalette.gold,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _running ? null : _addComparison,
              icon: const Icon(Icons.add_chart),
              label: const Text('現在の条件を比較に追加'),
            ),
            if (_comparisonScenarios.isNotEmpty)
              TextButton.icon(
                onPressed: _running
                    ? null
                    : () => setState(_comparisonScenarios.clear),
                icon: const Icon(Icons.clear_all),
                label: const Text('比較条件をクリア'),
              ),
          ],
        ),
        if (_comparisonScenarios.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _comparisonScenarios.length; i++)
                InputChip(
                  label: Text(_comparisonScenarios[i].name),
                  onDeleted: () => _removeComparison(i),
                ),
            ],
          ),
        ],
        if (_running) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: _progress == 0 ? null : _progress),
          const SizedBox(height: 6),
          Text(
            '進捗 ${(100 * _progress).toStringAsFixed(1)}%',
            style: const TextStyle(color: CasinoPalette.mutedText),
          ),
        ],
      ],
    ),
  );

  Widget _resultsPanel(SimulationResult result) => _panel(
    title: 'シミュレーション結果',
    subtitle:
        '${result.completedSessions.toString()} / ${result.requestedSessions} セッション'
        '${result.wasCancelled ? ' ・ キャンセル済み' : ''}',
    trailing: result.details.isEmpty
        ? null
        : TextButton.icon(
            onPressed: _copyCsv,
            icon: const Icon(Icons.content_copy, size: 18),
            label: const Text('CSVをコピー'),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              label: '目標到達率',
              value: _percent(result.targetReachedRate),
              detail:
                  '95% CI ${_percent(result.targetReached95Ci.low)} – ${_percent(result.targetReached95Ci.high)}',
              color: CasinoPalette.profit,
            ),
            _MetricCard(
              label: '破産率',
              value: _percent(result.bankruptcyRate),
              detail: '最大ベット終了を含む',
              color: CasinoPalette.loss,
            ),
            _MetricCard(
              label: '期待収支 / セッション',
              value: _money(result.expectedNetResult),
              detail:
                  '95% CI ${_money(result.expectedNet95Ci.low)} – ${_money(result.expectedNet95Ci.high)}',
              color: result.expectedNetResult >= 0
                  ? CasinoPalette.profit
                  : CasinoPalette.loss,
            ),
            _MetricCard(
              label: '平均ハンド数',
              value: result.averageHands.toStringAsFixed(1),
            ),
            _MetricCard(
              label: '平均卓移動数',
              value: result.averageTableMoves.toStringAsFixed(2),
            ),
            _MetricCard(
              label: 'その他の終了率',
              value: _percent(result.otherTerminationRate),
              detail: 'ストップロス・上限など',
            ),
          ],
        ),
        if (result.endReasonCounts.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in result.endReasonCounts.entries.where(
                (e) => e.value > 0,
              ))
                Chip(label: Text('${entry.key.japanese}: ${entry.value}')),
            ],
          ),
        ],
        const SizedBox(height: 18),
        const _SectionLabel('最終収支の分布（10ユニット幅）'),
        const SizedBox(height: 8),
        SizedBox(height: 220, child: _Histogram(result.histogram)),
        if (result.details.isNotEmpty) ...[
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('ハンド詳細ログ（${result.details.length}件）'),
            subtitle: const Text('CSVコピーでは全行を出力します。画面には先頭200行を表示。'),
            children: [
              SizedBox(
                height: 360,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SingleChildScrollView(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Session')),
                        DataColumn(label: Text('Hand')),
                        DataColumn(label: Text('Stage')),
                        DataColumn(label: Text('Bet')),
                        DataColumn(label: Text('Player')),
                        DataColumn(label: Text('Banker')),
                        DataColumn(label: Text('結果')),
                        DataColumn(label: Text('残高')),
                      ],
                      rows: result.details
                          .take(200)
                          .map(
                            (row) => DataRow(
                              cells: [
                                DataCell(Text('${row.session}')),
                                DataCell(Text('${row.hand}')),
                                DataCell(Text(row.stage.japanese)),
                                DataCell(
                                  Text(
                                    '${row.betOn.name} ${_money(row.bet)}',
                                    style: TextStyle(
                                      color: switch (row.betOn) {
                                        BetSide.player => CasinoPalette.player,
                                        BetSide.banker => CasinoPalette.banker,
                                        BetSide.tie => CasinoPalette.tie,
                                      },
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    '${row.playerCards.join(' ')} (${row.playerTotal})',
                                    style: const TextStyle(
                                      color: CasinoPalette.player,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    '${row.bankerCards.join(' ')} (${row.bankerTotal})',
                                    style: const TextStyle(
                                      color: CasinoPalette.banker,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    row.outcome.japanese,
                                    style: TextStyle(
                                      color: switch (row.outcome) {
                                        HandOutcome.playerWin =>
                                          CasinoPalette.player,
                                        HandOutcome.bankerWin =>
                                          CasinoPalette.banker,
                                        HandOutcome.tie => CasinoPalette.tie,
                                      },
                                    ),
                                  ),
                                ),
                                DataCell(Text(_money(row.balance))),
                              ],
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _comparisonPanel() => _panel(
    title: '条件比較',
    subtitle: '全条件で同じマスターシードとセッション数を使用しています。',
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('条件')),
          DataColumn(label: Text('到達率')),
          DataColumn(label: Text('破産率')),
          DataColumn(label: Text('期待収支')),
          DataColumn(label: Text('95% CI')),
          DataColumn(label: Text('平均ハンド')),
          DataColumn(label: Text('平均卓移動')),
        ],
        rows: _comparisonResults
            .map(
              (row) => DataRow(
                cells: [
                  DataCell(Text(row.scenario.name)),
                  DataCell(Text(_percent(row.result.targetReachedRate))),
                  DataCell(Text(_percent(row.result.bankruptcyRate))),
                  DataCell(Text(_money(row.result.expectedNetResult))),
                  DataCell(
                    Text(
                      '${_money(row.result.expectedNet95Ci.low)} – ${_money(row.result.expectedNet95Ci.high)}',
                    ),
                  ),
                  DataCell(Text(row.result.averageHands.toStringAsFixed(1))),
                  DataCell(
                    Text(row.result.averageTableMoves.toStringAsFixed(2)),
                  ),
                ],
              ),
            )
            .toList(),
      ),
    ),
  );

  Widget _panel({
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    color: CasinoPalette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: CasinoPalette.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: CasinoPalette.mutedText,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    this.detail,
    this.color,
  });
  final String label;
  final String value;
  final String? detail;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 172, maxWidth: 240),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: CasinoPalette.surfaceRaised,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: CasinoPalette.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: CasinoPalette.mutedText, fontSize: 12),
        ),
        const SizedBox(height: 7),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 5),
          Text(
            detail!,
            style: const TextStyle(
              color: CasinoPalette.mutedText,
              fontSize: 11,
            ),
          ),
        ],
      ],
    ),
  );
}

class _Histogram extends StatelessWidget {
  const _Histogram(this.bins);
  final List<HistogramBin> bins;

  @override
  Widget build(BuildContext context) {
    if (bins.isEmpty) {
      return const Center(child: Text('分布データがありません'));
    }
    return CustomPaint(
      painter: _HistogramPainter(bins, CasinoColors.of(context)),
      child: const SizedBox.expand(),
    );
  }
}

class _HistogramPainter extends CustomPainter {
  _HistogramPainter(this.bins, this.colors);
  final List<HistogramBin> bins;
  final CasinoColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 36.0;
    const bottom = 28.0;
    const top = 8.0;
    final chart = Rect.fromLTWH(
      left,
      top,
      size.width - left - 8,
      size.height - top - bottom,
    );
    final maxCount = bins
        .map((bin) => bin.count)
        .reduce((a, b) => a > b ? a : b);
    final grid = Paint()
      ..color = CasinoPalette.border
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var line = 0; line <= 4; line++) {
      final y = chart.bottom - chart.height * line / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
      textPainter.text = TextSpan(
        text: (maxCount * line / 4).round().toString(),
        style: const TextStyle(fontSize: 10, color: CasinoPalette.mutedText),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(0, y - textPainter.height / 2));
    }
    final slotWidth = chart.width / bins.length;
    for (var i = 0; i < bins.length; i++) {
      final bin = bins[i];
      final height = chart.height * bin.count / maxCount;
      final bar = Paint()
        ..color = bin.toExclusive <= 0
            ? colors.loss
            : bin.fromInclusive >= 0
            ? colors.profit
            : colors.gold;
      final rect = Rect.fromLTWH(
        chart.left + i * slotWidth + slotWidth * .12,
        chart.bottom - height,
        mathMax(1, slotWidth * .76),
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        bar,
      );
    }
    textPainter.text = TextSpan(
      text:
          '${bins.first.fromInclusive}        最終収支（ユニット）        ${bins.last.toExclusive}',
      style: const TextStyle(fontSize: 10, color: CasinoPalette.mutedText),
    );
    textPainter.layout(maxWidth: chart.width);
    textPainter.paint(canvas, Offset(chart.left, chart.bottom + 8));
  }

  double mathMax(double a, double b) => a > b ? a : b;

  @override
  bool shouldRepaint(covariant _HistogramPainter oldDelegate) =>
      oldDelegate.bins != bins;
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: CasinoPalette.gold,
      ),
    ),
  );
}

class _VersionTag extends StatelessWidget {
  const _VersionTag();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: CasinoPalette.cream.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: CasinoPalette.cream.withValues(alpha: .22)),
    ),
    child: const Text(
      '8 decks  ·  deterministic RNG',
      style: TextStyle(color: CasinoPalette.cream, fontSize: 12),
    ),
  );
}

String _percent(double value) => '${(value * 100).toStringAsFixed(2)}%';
String _money(double value) =>
    '${value >= 0 ? '+' : ''}${value.toStringAsFixed(2)}';

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: CasinoPalette.background,
    appBar: AppBar(
      title: const Text("Baccarat Lab"),
      backgroundColor: CasinoPalette.background,
      foregroundColor: CasinoPalette.cream,
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 36, 20, 48),
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: CasinoPalette.gold.withValues(alpha: 0.55),
                ),
                gradient: const LinearGradient(
                  colors: [CasinoPalette.felt, CasinoPalette.feltHighlight],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Baccarat Lab",
                    style: TextStyle(
                      color: CasinoPalette.gold,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    "バカラ戦略シミュレーター",
                    style: TextStyle(
                      color: CasinoPalette.cream,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "戦略と予算を選んで、シミュレーション結果を確認できます。",
                    style: TextStyle(
                      color: CasinoPalette.mutedText,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            _HomeAction(
              title: "簡単シミュレーション",
              description: "4ステップで条件を選んで実行します",
              icon: Icons.bolt,
              primary: true,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SimpleWizardPage(
                    onHome: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _HomeAction(
              title: "ゲーム画面で見る",
              description: "カードの配布と大路を1ハンドずつ再生します",
              icon: Icons.style_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GamePage(
                    config: const SimulatorConfig(sessionCount: 1),
                    onHome: () =>
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _HomeAction(
              title: "詳細シミュレーション",
              description: "資金・カジノ手順・実行条件を細かく設定します",
              icon: Icons.tune,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      SimulatorPage(onHome: () => Navigator.of(context).pop()),
                ),
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              "シミュレーションは検証用です。実際のゲーム結果を予測するものではありません。",
              textAlign: TextAlign.center,
              style: TextStyle(color: CasinoPalette.mutedText, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HomeAction extends StatelessWidget {
  const _HomeAction({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(
        color: primary ? CasinoPalette.gold : CasinoPalette.border,
        width: primary ? 2 : 1,
      ),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: Row(
          children: [
            Icon(icon, size: 34, color: CasinoPalette.gold),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    description,
                    style: const TextStyle(color: CasinoPalette.mutedText),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 18),
          ],
        ),
      ),
    ),
  );
}

class _WizardBudget {
  const _WizardBudget(
    this.title,
    this.description,
    this.bankroll,
    this.maxBet,
    this.maxSteps, {
    this.bankruptcy = false,
  });
  final String title;
  final String description;
  final int bankroll;
  final int maxBet;
  final int maxSteps;
  final bool bankruptcy;
}

const _wizardBudgets = [
  _WizardBudget("予算255", "8連敗まで許容 / 最大ベット128ユニット", 255, 128, 7),
  _WizardBudget("予算511", "9連敗まで許容 / 最大ベット256ユニット", 511, 256, 8),
  _WizardBudget("予算1023", "10連敗まで許容 / 最大ベット512ユニット", 1023, 512, 9),
  _WizardBudget(
    "破産するまで実行",
    "目標なし / 最大ベット256 / 9連敗で終了",
    511,
    256,
    8,
    bankruptcy: true,
  ),
];

class SimpleWizardPage extends StatefulWidget {
  const SimpleWizardPage({super.key, required this.onHome});
  final VoidCallback onHome;
  @override
  State<SimpleWizardPage> createState() => _SimpleWizardPageState();
}

class _SimpleWizardPageState extends State<SimpleWizardPage> {
  final _engine = const SimulationEngine();
  BetTargetPreset? _strategy;
  _WizardBudget? _budget;
  int? _target;
  int _step = 0;
  SimulationResult? _result;
  CancellationToken? _token;
  int? _seed;
  double _progress = 0;
  bool _running = false;

  int get _stepCount => _budget?.bankruptcy == true ? 3 : 4;
  int get _displayStep => _step == 3 ? _stepCount : _step + 1;

  void _back() {
    if (_step == 0) {
      widget.onHome();
      return;
    }
    setState(
      () => _step = _step == 3
          ? (_budget?.bankruptcy == true ? 1 : 2)
          : _step - 1,
    );
  }

  SimulatorConfig _configForSeed(int seed) {
    final budget = _budget!;
    final strategy = _strategy!;
    final isBankruptcy = budget.bankruptcy;
    return presetConfig(
      CasinoPreset.paradiseCity,
      SimulatorConfig(
        masterSeed: seed,
        sessionCount: 10000,
        initialBankroll: budget.bankroll,
        profitTarget: isBankruptcy ? 1 : (_target ?? 50),
        baseUnit: 1,
        multiplier: 2,
        maxBet: budget.maxBet,
        maxSteps: budget.maxSteps,
        maxHands: isBankruptcy ? 1000000 : null,
        maxBetLossAction: MaxBetLossAction.stopSession,
        insufficientFundsAction: InsufficientFundsAction.stopSession,
        betTarget: strategy,
        runUntilBankruptcy: isBankruptcy,
        casinoPreset: CasinoPreset.paradiseCity,
      ),
    );
  }

  void _openGame() {
    if (_budget == null || _strategy == null) return;
    final seed = math.Random.secure().nextInt(0x100000000);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GamePage(
          config: _configForSeed(seed),
          onHome: () =>
              Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ),
    );
  }

  Future<void> _run() async {
    final budget = _budget;
    final strategy = _strategy;
    if (budget == null || strategy == null) return;
    final seed = math.Random.secure().nextInt(0x100000000);
    final config = _configForSeed(seed);
    final token = CancellationToken();
    setState(() {
      _running = true;
      _progress = 0;
      _seed = seed;
      _token = token;
    });
    try {
      final result = await _engine.run(
        config,
        cancellationToken: token,
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = done / total);
        },
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("実行できませんでした: $error")));
      }
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _token = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: CasinoPalette.background,
    appBar: AppBar(
      title: Text(_result == null ? "簡単シミュレーション" : "シミュレーション結果"),
      backgroundColor: CasinoPalette.background,
      foregroundColor: CasinoPalette.cream,
      leading: IconButton(
        tooltip: "ホームへ戻る",
        onPressed: widget.onHome,
        icon: const Icon(Icons.home_outlined),
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: _result == null ? _wizardBody() : _resultBody(_result!),
      ),
    ),
  );
  Widget _wizardBody() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
    children: [
      Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "ステップ $_displayStep / $_stepCount",
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: _displayStep / _stepCount),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      if (_step > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _running ? null : _back,
            icon: const Icon(Icons.arrow_back),
            label: const Text("戻る"),
          ),
        ),
      if (_step == 0) _strategyStep(),
      if (_step == 1) _budgetStep(),
      if (_step == 2) _targetStep(),
      if (_step == 3) _confirmStep(),
    ],
  );
  Widget _strategyStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        "戦略を選んでください",
        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 14),
      for (final value in BetTargetPreset.values)
        _choice(
          value.japanese,
          _strategyDescription(value),
          Icons.casino_outlined,
          () => setState(() {
            _strategy = value;
            _step = 1;
          }),
        ),
    ],
  );
  String _strategyDescription(BetTargetPreset value) => switch (value) {
    BetTargetPreset.playerFixed => "毎回プレイヤーに賭けます",
    BetTargetPreset.bankerFixed => "毎回バンカーに賭けます",
    BetTargetPreset.random => "毎回ランダムに選びます",
    BetTargetPreset.alternating => "プレイヤーとバンカーを交互に選びます",
    BetTargetPreset.previousWinner => "前のハンドの勝者に賭けます",
    BetTargetPreset.previousLoser => "前のハンドの敗者に賭けます",
  };
  Widget _budgetStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        "予算を選んでください",
        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 14),
      for (final budget in _wizardBudgets)
        _choice(
          budget.title,
          budget.description,
          budget.bankruptcy
              ? Icons.all_inclusive
              : Icons.account_balance_wallet_outlined,
          () => setState(() {
            _budget = budget;
            _target = null;
            _step = budget.bankruptcy ? 3 : 2;
          }),
        ),
    ],
  );
  Widget _targetStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        "利益目標を選んでください",
        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 14),
      for (final target in const [50, 100, 200, 511])
        _choice(
          "+$targetユニット",
          "目標に到達した時点で1セッションを終了します",
          Icons.flag_outlined,
          () => setState(() {
            _target = target;
            _step = 3;
          }),
        ),
    ],
  );
  Widget _confirmStep() {
    final budget = _budget!;
    final strategy = _strategy!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "条件を確認してください",
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        _summary("戦略", strategy.japanese, 0),
        _summary(
          "予算",
          budget.bankruptcy ? "破産するまで実行" : "${budget.bankroll}ユニット",
          1,
        ),
        if (!budget.bankruptcy) _summary("利益目標", "+${_target ?? 50}ユニット", 2),
        _summary("最大ベット", "${budget.maxBet}ユニット", 1),
        _summary("セッション数", "10,000", 1),
        _summary("カジノ手順", "Paradise City風", 1),
        _summary("シード", "実行時に自動生成して結果に表示", 1),
        _summary("Stage", "Stage 1: 1〜4 / Stage 2: 5〜8 / Stage 3: 9以降", 1),
        if (budget.bankruptcy)
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Text(
              "最大ベット256、9連敗（損失511ユニット相当）で破産と判定します。",
              style: TextStyle(color: CasinoPalette.mutedText),
            ),
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _running ? null : _run,
            icon: const Icon(Icons.play_arrow),
            label: const Text("シミュレーションを実行"),
            style: FilledButton.styleFrom(
              backgroundColor: CasinoPalette.gold,
              padding: const EdgeInsets.symmetric(vertical: 18),
              textStyle: const TextStyle(fontSize: 17),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _running ? null : _openGame,
            icon: const Icon(Icons.style_outlined),
            label: const Text("ゲーム画面で再生"),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        if (_running) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: _progress == 0 ? null : _progress),
          const SizedBox(height: 8),
          Text("進捗 ${(_progress * 100).toStringAsFixed(1)}%"),
          TextButton.icon(
            onPressed: () => _token?.cancel(),
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text("キャンセル"),
          ),
        ],
      ],
    );
  }

  Widget _summary(String label, String value, int step) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      onTap: _running ? null : () => setState(() => _step = step),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            SizedBox(
              width: 105,
              child: Text(
                label,
                style: const TextStyle(color: CasinoPalette.mutedText),
              ),
            ),
            Expanded(child: Text(value)),
            const Icon(Icons.edit_outlined, size: 18),
          ],
        ),
      ),
    ),
  );
  Widget _choice(
    String title,
    String description,
    IconData icon,
    VoidCallback onTap,
  ) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: CasinoPalette.border),
    ),
    child: InkWell(
      onTap: _running ? null : onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: [
            Icon(icon, size: 27, color: CasinoPalette.gold),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(color: CasinoPalette.mutedText),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );
  Widget _resultBody(SimulationResult result) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
    children: [
      Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "シミュレーション結果",
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                "${result.completedSessions} / ${result.requestedSessions} セッション${result.wasCancelled ? " ・ キャンセル済み" : ""}",
                style: const TextStyle(color: CasinoPalette.mutedText),
              ),
              const SizedBox(height: 12),
              SelectableText("使用シード: $_seed"),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      if (result.runUntilBankruptcy)
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              label: "破産までの平均ハンド数",
              value: result.averageHands.toStringAsFixed(1),
            ),
            _MetricCard(
              label: "破産までのハンド数（中央値）",
              value: result.medianHands.toStringAsFixed(1),
            ),
            _MetricCard(
              label: "平均サイクル数",
              value: result.averageCycles.toStringAsFixed(2),
            ),
            _MetricCard(
              label: "平均累積利益（破産損失前）",
              value: _money(result.averageCumulativeProfit),
              detail: "破産サイクルの511ユニット損失を差し引く前",
              color: result.averageCumulativeProfit >= 0
                  ? CasinoPalette.profit
                  : CasinoPalette.loss,
            ),
            _MetricCard(
              label: "平均最終収支",
              value: _money(result.averageFinalNetResult),
              color: result.averageFinalNetResult >= 0
                  ? CasinoPalette.profit
                  : CasinoPalette.loss,
            ),
          ],
        )
      else
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              label: "目標到達率",
              value: _percent(result.targetReachedRate),
            ),
            _MetricCard(
              label: "破産率",
              value: _percent(result.bankruptcyRate),
              detail: "最大ベットでの終了を含む",
            ),
            _MetricCard(
              label: "平均最終収支",
              value: _money(result.averageFinalNetResult),
              color: result.averageFinalNetResult >= 0
                  ? CasinoPalette.profit
                  : CasinoPalette.loss,
            ),
            _MetricCard(
              label: "平均ハンド数",
              value: result.averageHands.toStringAsFixed(1),
            ),
          ],
        ),
      if (!result.runUntilBankruptcy) ...[
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in result.endReasonCounts.entries.where(
              (entry) => entry.value > 0,
            ))
              Chip(label: Text("${entry.key.japanese}: ${entry.value}")),
          ],
        ),
      ],
      const SizedBox(height: 16),
      const Text(
        "最終収支の分布（10ユニット幅）",
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      SizedBox(height: 220, child: _Histogram(result.histogram)),
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () => setState(() {
            _result = null;
            _step = 3;
          }),
          icon: const Icon(Icons.tune),
          label: const Text("条件を変えて再実行"),
          style: FilledButton.styleFrom(
            backgroundColor: CasinoPalette.gold,
            padding: const EdgeInsets.symmetric(vertical: 17),
          ),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: widget.onHome,
        icon: const Icon(Icons.home_outlined),
        label: const Text("ホームへ戻る"),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    ],
  );
}
