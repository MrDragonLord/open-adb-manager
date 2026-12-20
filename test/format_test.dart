import 'package:flutter_test/flutter_test.dart';

import '../tool/format.dart' as formatter;

void main() {
  test('inserts blank lines between methods and around control flow', () {
    const dense = '''
class Counter {
  final int start = 0;
  final int limit = 5;
  int count(int n) {
    final next = n + 1;
    if (next > limit) {
      return start;
    }
    return next;
  }
  int reset() => start;
}
''';
    const expected = '''
class Counter {
  final int start = 0;
  final int limit = 5;

  int count(int n) {
    final next = n + 1;

    if (next > limit) {
      return start;
    }

    return next;
  }

  int reset() => start;
}
''';

    expect(formatter.addSpacing(dense), expected);
    expect(formatter.addSpacing(expected), expected);
  });

  test('does not split a multiline string or a comment attached to a return', () {
    const source = """
String sample() {
  const text = '''
if (value) {
  return 3;
}
return 42;
''';
  // This is the literal source shown to the reader.
  return text;
}
""";

    expect(formatter.addSpacing(source), source);
  });
}
