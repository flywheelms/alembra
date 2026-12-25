import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a count is singular for one, plural otherwise', () {
    expect(countOf(1, 'response'), '1 response');
    expect(countOf(2, 'response'), '2 responses');
    expect(countOf(0, 'response'), '0 responses');
    expect(countOf(3, 'entry', 'entries'), '3 entries');
  });
}
