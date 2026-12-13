import 'package:flutter_test/flutter_test.dart';
import 'package:widget_monkey/widget_monkey.dart';
import 'package:widget_monkey_example/main.dart';

void main() {
  // This test fails on purpose, to show what the monkey reports.
  // Fix the bug in lib/main.dart and it passes.
  testWidgets('the app survives the monkey', (tester) async {
    await tester.unleashMonkey(() => const MyApp());
  });
}
