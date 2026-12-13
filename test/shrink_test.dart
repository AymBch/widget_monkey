import 'package:flutter_test/flutter_test.dart';
import 'package:widget_monkey/src/shrink.dart';

void main() {
  test('keeps only the items that matter', () async {
    final result = await shrink(List.generate(50, (i) => i), (list) async {
      return list.contains(7) && list.contains(31) ? list : null;
    });
    expect(result, [7, 31]);
  });

  test('removes two items that cancel each other out', () async {
    final result = await shrink(['x', 'x', 'x', 'end'], (list) async {
      final odd = list.where((e) => e == 'x').length.isOdd;
      return odd && list.last == 'end' ? list : null;
    });
    expect(result, ['x', 'end']);
  });

  test('stops when the budget is spent', () async {
    var checks = 0;
    await shrink(List.generate(100, (i) => i), (list) async {
      checks++;
      return null;
    }, budget: 10);
    expect(checks, 10);
  });

  test('can end with nothing left', () async {
    expect(await shrink([1, 2, 3], (list) async => list), isEmpty);
  });
}
