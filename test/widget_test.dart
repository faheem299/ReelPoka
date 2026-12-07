import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/avatar.dart';
import 'package:reel_counter/main.dart';

void main() {
  test('formatDistance picks the right unit', () {
    expect(formatDistance(42), '42 cm');
    expect(formatDistance(250), '2.50 m');
    expect(formatDistance(150000), '1.50 km');
  });

  test('parseAvatar falls back on bad input', () {
    expect(parseAvatar('cat:3'), (animal: 'cat', color: 3));
    expect(parseAvatar('nope:99'), (animal: 'fox', color: 0));
    expect(parseAvatar(null), (animal: 'fox', color: 0));
  });
}
