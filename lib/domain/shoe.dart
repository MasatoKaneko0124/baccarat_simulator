import 'card.dart';
import 'random.dart';

const int cardsPerDeck = 52;
const int defaultDeckCount = 8;

class BaccaratShoe {
  BaccaratShoe._(this._cards, this.cutCardFromEnd, this.extraHandsAfterCut);

  factory BaccaratShoe.create({
    required int seed,
    int deckCount = defaultDeckCount,
    int cutCardFromEnd = 14,
    int extraHandsAfterCut = 0,
    int zeroValueBurnCards = 10,
  }) {
    if (deckCount <= 0) throw ArgumentError.value(deckCount, 'deckCount');
    final cards = <Card>[
      for (var deck = 0; deck < deckCount; deck++)
        for (final suit in Suit.values)
          for (final rank in Rank.values) Card(rank, suit),
    ];
    fisherYatesShuffle(cards, Xoshiro128(seed));
    final shoe = BaccaratShoe._(cards, cutCardFromEnd, extraHandsAfterCut);
    shoe._applyIndicatorBurn(zeroValueBurnCards);
    return shoe;
  }

  /// Creates a controlled shoe for tests. [topFirst] gives the next card first.
  factory BaccaratShoe.fromCards({
    required List<Card> topFirst,
    int cutCardFromEnd = 14,
    int extraHandsAfterCut = 0,
  }) => BaccaratShoe._(
    topFirst.reversed.toList(),
    cutCardFromEnd,
    extraHandsAfterCut,
  );

  final List<Card> _cards;
  final int cutCardFromEnd;
  final int extraHandsAfterCut;
  int _extraHandsRemaining = -1;
  bool _ended = false;
  Card? indicatorCard;
  int burnedCardCount = 0;

  int get cardsRemaining => _cards.length;
  bool get isEnded => _ended;
  bool get canDealHand => !_ended && cardsRemaining >= 6;

  Card? draw() => _cards.isEmpty ? null : _cards.removeLast();

  void _applyIndicatorBurn(int zeroValueBurnCards) {
    if (zeroValueBurnCards < 0 || zeroValueBurnCards > 20) {
      throw ArgumentError.value(zeroValueBurnCards, 'zeroValueBurnCards');
    }
    indicatorCard = draw();
    if (indicatorCard == null) return;
    final burn = indicatorCard!.baccaratValue == 0
        ? zeroValueBurnCards
        : indicatorCard!.baccaratValue;
    for (var i = 0; i < burn && _cards.isNotEmpty; i++) {
      draw();
      burnedCardCount++;
    }
  }

  /// Call once after each complete hand. A cut marker ends the shoe after the
  /// hand that reaches it, plus any configured extra complete hands.
  bool finishHand() {
    if (_ended) return true;
    if (_extraHandsRemaining >= 0) {
      if (_extraHandsRemaining > 0) _extraHandsRemaining--;
      if (_extraHandsRemaining == 0) _ended = true;
      return _ended;
    }
    if (cutCardFromEnd > 0 && cardsRemaining <= cutCardFromEnd) {
      if (extraHandsAfterCut <= 0) {
        _ended = true;
      } else {
        _extraHandsRemaining = extraHandsAfterCut;
      }
    } else if (cardsRemaining < 6) {
      _ended = true;
    }
    return _ended;
  }
}
