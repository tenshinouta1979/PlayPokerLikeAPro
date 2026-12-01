import 'cards.dart';

final class HandRange {
  HandRange._(Set<int> cells) : _cells = Set.unmodifiable(cells);

  factory HandRange.fromCells(Iterable<int> cells) {
    final unique = cells.toSet();
    for (final index in unique) {
      RangeError.checkValueInInterval(index, 0, 168, 'cell');
    }
    return HandRange._(unique);
  }

  factory HandRange.parse(String notation) {
    final cells = <int>{};
    for (final token in notation.trim().split(RegExp(r'[,\s]+'))) {
      if (token.isEmpty) continue;
      final match = _token.firstMatch(token.toUpperCase());
      if (match == null)
        throw FormatException('Invalid hand range token', token);
      final high = _symbols.indexOf(match[1]!);
      final low = _symbols.indexOf(match[2]!);
      final kind = match[3]!;
      final plus = match[4]!.isNotEmpty;
      if (high > low || (high == low && kind.isNotEmpty)) {
        throw FormatException('Invalid hand range token', token);
      }
      if (high == low) {
        for (var i = high; i >= (plus ? 0 : high); i--) {
          cells.add(_index(i, i));
        }
      } else {
        for (var j = low; j >= (plus ? high + 1 : low); j--) {
          if (kind != 'O') cells.add(_index(high, j));
          if (kind != 'S') cells.add(_index(j, high));
        }
      }
    }
    return HandRange._(cells);
  }

  static const _symbols = 'AKQJT98765432';
  static final _token =
      RegExp(r'^([AKQJT98765432])([AKQJT98765432])([SO]?)(\+?)$');
  final Set<int> _cells;
  Set<int> get cells => _cells;

  bool containsCell(int row, int column) {
    RangeError.checkValueInInterval(row, 0, 12, 'row');
    RangeError.checkValueInInterval(column, 0, 12, 'column');
    return _cells.contains(_index(row, column));
  }

  bool contains(Card first, Card second) {
    if (first == second) return false;
    return _cells.contains(cellFor(first, second));
  }

  static int cellFor(Card first, Card second) {
    if (first == second) throw ArgumentError('Duplicate hole cards.');
    final a = 12 - first.rank.index;
    final b = 12 - second.rank.index;
    final high = a < b ? a : b;
    final low = a < b ? b : a;
    return first.suit == second.suit ? _index(high, low) : _index(low, high);
  }

  static int combinationsForCell(int cell) {
    RangeError.checkValueInInterval(cell, 0, 168, 'cell');
    final row = cell ~/ 13;
    final column = cell % 13;
    return row == column ? 6 : (row < column ? 4 : 12);
  }

  static String notationForCell(int cell) {
    RangeError.checkValueInInterval(cell, 0, 168, 'cell');
    final row = cell ~/ 13;
    final column = cell % 13;
    if (row == column) return '${_symbols[row]}${_symbols[row]}';
    return row < column
        ? '${_symbols[row]}${_symbols[column]}s'
        : '${_symbols[column]}${_symbols[row]}o';
  }

  int get combinationCount =>
      _cells.fold(0, (sum, cell) => sum + combinationsForCell(cell));
  double get fraction => combinationCount / 1326;

  String toNotation() {
    final remaining = _cells.toSet();
    final tokens = <String>[];
    var pairs = 0;
    while (remaining.remove(_index(pairs, pairs))) {
      pairs++;
      if (pairs == 13) break;
    }
    if (pairs > 0) {
      final rank = _symbols[pairs - 1];
      tokens.add('$rank$rank${pairs > 1 ? '+' : ''}');
    }
    for (var rank = pairs; rank < 13; rank++) {
      if (remaining.remove(_index(rank, rank))) {
        tokens.add('${_symbols[rank]}${_symbols[rank]}');
      }
    }
    for (var high = 0; high < 12; high++) {
      for (final suited in [true, false]) {
        int cell(int low) => suited ? _index(high, low) : _index(low, high);
        String label(int low) =>
            '${_symbols[high]}${_symbols[low]}${suited ? 's' : 'o'}';
        var low = high + 1;
        while (low < 13 && remaining.remove(cell(low))) {
          low++;
        }
        if (low > high + 1) {
          tokens.add('${label(low - 1)}${low > high + 2 ? '+' : ''}');
        }
        for (; low < 13; low++) {
          if (remaining.remove(cell(low))) tokens.add(label(low));
        }
      }
    }
    return tokens.join(', ');
  }

  static int _index(int row, int column) => row * 13 + column;
}
