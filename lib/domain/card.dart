enum Suit { clubs, diamonds, hearts, spades }

enum Rank {
  ace,
  two,
  three,
  four,
  five,
  six,
  seven,
  eight,
  nine,
  ten,
  jack,
  queen,
  king,
}

extension RankValue on Rank {
  int get baccaratValue => switch (this) {
    Rank.ace => 1,
    Rank.two => 2,
    Rank.three => 3,
    Rank.four => 4,
    Rank.five => 5,
    Rank.six => 6,
    Rank.seven => 7,
    Rank.eight => 8,
    Rank.nine => 9,
    _ => 0,
  };

  String get shortName => switch (this) {
    Rank.ace => 'A',
    Rank.two => '2',
    Rank.three => '3',
    Rank.four => '4',
    Rank.five => '5',
    Rank.six => '6',
    Rank.seven => '7',
    Rank.eight => '8',
    Rank.nine => '9',
    Rank.ten => '10',
    Rank.jack => 'J',
    Rank.queen => 'Q',
    Rank.king => 'K',
  };
}

extension SuitMark on Suit {
  String get mark => switch (this) {
    Suit.clubs => '♣',
    Suit.diamonds => '♦',
    Suit.hearts => '♥',
    Suit.spades => '♠',
  };
}

class Card {
  const Card(this.rank, this.suit);

  final Rank rank;
  final Suit suit;
  int get baccaratValue => rank.baccaratValue;
  String get shortLabel => '${rank.shortName}${suit.mark}';

  @override
  String toString() => shortLabel;

  @override
  bool operator ==(Object other) =>
      other is Card && other.rank == rank && other.suit == suit;

  @override
  int get hashCode => Object.hash(rank, suit);
}
