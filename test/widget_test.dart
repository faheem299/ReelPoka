import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/main.dart';

void main() {
  test('formatDistance picks the right unit', () {
    expect(formatDistance(42), '42 cm');
    expect(formatDistance(250), '2.50 m');
    expect(formatDistance(150000), '1.50 km');
  });
}
