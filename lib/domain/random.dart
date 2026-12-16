/// Versioned, platform independent random stream used by every simulation.
/// All operations are reduced to 32 bits for matching VM and Web output.
const int rngAlgorithmVersion = 1;
const String rngAlgorithmName = 'xoshiro128**/fy-v1';
const int _mask32 = 0xffffffff;

int _mix32(int value) {
  var x = value & _mask32;
  x = _multiplyLow32(x ^ (x >>> 16), 0x7feb352d);
  x = _multiplyLow32(x ^ (x >>> 15), 0x846ca68b);
  return (x ^ (x >>> 16)) & _mask32;
}

int _multiplyLow32(int left, int right) {
  final lowLeft = left & 0xffff;
  final highLeft = left >>> 16;
  final lowRight = right & 0xffff;
  final highRight = right >>> 16;
  final lowProduct = lowLeft * lowRight;
  final crossProduct = highLeft * lowRight + lowLeft * highRight;
  return (lowProduct + ((crossProduct & 0xffff) << 16)) & _mask32;
}

int deriveSeed(
  int masterSeed,
  int sessionIndex,
  int tableVisit,
  int shoeIndex,
) {
  var value = _mix32(masterSeed);
  value = _mix32(value ^ _mix32(sessionIndex + 0x9e3779b9));
  value = _mix32(value ^ _mix32(tableVisit + 0x85ebca6b));
  return _mix32(value ^ _mix32(shoeIndex + rngAlgorithmVersion * 0xc2b2ae35));
}

class Xoshiro128 {
  Xoshiro128(int seed) {
    var value = seed & _mask32;
    for (var i = 0; i < 4; i++) {
      value = (value + 0x9e3779b9) & _mask32;
      _state[i] = _mix32(value);
    }
    if (_state.every((part) => part == 0)) _state[0] = 1;
  }

  final List<int> _state = List<int>.filled(4, 0);

  int nextUint32() {
    final result = (_rotateLeft((_state[1] * 5) & _mask32, 7) * 9) & _mask32;
    final temporary = (_state[1] << 9) & _mask32;
    _state[2] = (_state[2] ^ _state[0]) & _mask32;
    _state[3] = (_state[3] ^ _state[1]) & _mask32;
    _state[1] = (_state[1] ^ _state[2]) & _mask32;
    _state[0] = (_state[0] ^ _state[3]) & _mask32;
    _state[2] = (_state[2] ^ temporary) & _mask32;
    _state[3] = _rotateLeft(_state[3], 11);
    return result;
  }

  int nextInt(int upperBound) {
    if (upperBound <= 0 || upperBound > 0x100000000) {
      throw RangeError.range(upperBound, 1, 0x100000000, 'upperBound');
    }
    final limit = (0x100000000 ~/ upperBound) * upperBound;
    int value;
    do {
      value = nextUint32();
    } while (value >= limit);
    return value % upperBound;
  }

  bool nextBool() => nextUint32().isOdd;

  static int _rotateLeft(int value, int shift) =>
      ((value << shift) | (value >>> (32 - shift))) & _mask32;
}

void fisherYatesShuffle<T>(List<T> values, Xoshiro128 random) {
  for (var i = values.length - 1; i > 0; i--) {
    final j = random.nextInt(i + 1);
    final temporary = values[i];
    values[i] = values[j];
    values[j] = temporary;
  }
}
