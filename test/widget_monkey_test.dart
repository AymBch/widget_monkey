import 'dart:async';

// The old import keeps the tests running on Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:widget_monkey/widget_monkey.dart';

import 'screens.dart';

Widget _app(Widget home) => MaterialApp(home: home);

Future<MonkeyFailure> _crash(
  WidgetTester tester,
  Widget Function() app, {
  int seed = 0,
}) async {
  try {
    await tester.unleashMonkey(app, seed: seed);
  } on MonkeyFailure catch (failure) {
    return failure;
  }
  fail('The monkey found no crash.');
}

Future<Object?> _errorOf(Future<void> Function() body) async {
  try {
    await body();
  } on Object catch (error) {
    return error;
  }
  return null;
}

void main() {
  group('finds and shortens', () {
    testWidgets('an index that is out of date', (tester) async {
      final failure = await _crash(tester, () => _app(const StaleIndex()));
      expect(failure.error, isRangeError);
      expect(failure.reproducible, isTrue);
      expect(failure.steps, const [
        MonkeyStep.tap('Next'),
        MonkeyStep.tap('Remove'),
      ]);
    });

    testWidgets('input that cannot be parsed', (tester) async {
      final failure = await _crash(tester, () => _app(const Quantity()));
      expect(failure.error, isFormatException);
      expect(failure.steps, hasLength(lessThan(failure.originalStepCount)));
      expect(failure.steps.first.kind, MonkeyStepKind.enterText);
      expect(failure.steps.first.target, 'Amount');
      expect(failure.steps.first.at, 0);
      expect(failure.steps.last, const MonkeyStep.tap('Apply'));
    });

    testWidgets('setState after the screen is gone', (tester) async {
      final failure = await _crash(tester, () => _app(const Home()));
      expect(failure.error, isFlutterError);
      expect(failure.message, contains('setState() called after dispose()'));
      expect(failure.reproducible, isTrue);
      expect(failure.message, contains('not mounted'));
      expect(failure.message, contains('3. close the app'));
      expect(failure.steps, const [
        MonkeyStep.tap('Open'),
        MonkeyStep.tap('Save'),
      ]);
    });

    testWidgets('a crash that moves to the end when shortened', (tester) async {
      // Saving is slow enough for the monkey to leave the screen and go on, so
      // the first crash comes in the middle of a run. The shortest steps only
      // crash when the app is closed, and the report has to say so.
      final failure = await _crash(
        tester,
        () => _app(const Home(saving: Duration(seconds: 3))),
      );
      expect(failure.originalStepCount, lessThan(50));
      expect(failure.steps, const [
        MonkeyStep.tap('Open'),
        MonkeyStep.tap('Save'),
      ]);
      expect(failure.message, contains('3. close the app'));
    });

    testWidgets('an overflow caused by long text', (tester) async {
      final failure = await _crash(tester, () => _app(const Echo()));
      expect(failure.message, contains('overflowed'));
      expect(failure.message, contains('in Row'));
      expect(failure.message, contains('screens.dart:'));
      expect(failure.steps, hasLength(1));
      expect(failure.message, contains("'a' * 500"));
      expect(failure.message, isNot(contains('const [')));
    });

    testWidgets('a crash below the fold', (tester) async {
      final failure = await _crash(tester, () => _app(const LongList()));
      expect(failure.error, isStateError);
      expect(failure.steps.last, const MonkeyStep.tap('Row 29'));
      expect(failure.steps.first.kind, MonkeyStepKind.scroll);
    });

    testWidgets('an app that crashes on its own', (tester) async {
      final failure = await _crash(
        tester,
        () => _app(Builder(builder: (_) => throw StateError('no config'))),
      );
      expect(failure.steps, isEmpty);
      expect(failure.message, contains('before any step'));
    });
  });

  testWidgets('the same seed gives the same result', (tester) async {
    final first = await _crash(tester, () => _app(const Home()), seed: 7);
    final second = await _crash(tester, () => _app(const Home()), seed: 7);
    expect(second.steps, first.steps);
    expect(second.originalStepCount, first.originalStepCount);
  });

  testWidgets('says so when the crash depends on outside state', (
    tester,
  ) async {
    var crashes = 1;
    final failure = await _crash(
      tester,
      () => _app(
        Scaffold(
          body: TextButton(
            onPressed: () {
              if (crashes-- > 0) throw StateError('once');
            },
            child: const Text('Go'),
          ),
        ),
      ),
    );
    expect(failure.reproducible, isFalse);
    expect(failure.message, contains('singleton'));
    expect(failure.message, isNot(contains('replayMonkey')));
  });

  group('a healthy app', () {
    testWidgets('passes and reports what was used', (tester) async {
      final report = await tester.unleashMonkey(() => _app(const Healthy()));
      expect(report.runs, 20);
      expect(
        report.controls,
        containsAll([
          'Add',
          'Info',
          'Settings',
          'Name',
          'dark',
          'Close',
          'ModalBarrier',
        ]),
      );
      expect(report.controls, isNot(contains('Disabled')));
      expect(report.controls, isNot(contains('Covered')));
    });

    testWidgets('may leave a timer running', (tester) async {
      await tester.unleashMonkey(() {
        Timer.periodic(const Duration(seconds: 1), (_) {});
        return _app(const Healthy());
      }, runs: 2);
    });

    testWidgets('may show an image from the network', (tester) async {
      await tester.unleashMonkey(
        () => _app(
          Column(
            children: [
              Image.network('https://example.com/a.png'),
              TextButton(onPressed: () {}, child: const Text('Go')),
            ],
          ),
        ),
        runs: 2,
      );
    });
  });

  testWidgets('avoid leaves a control alone', (tester) async {
    final report = await tester.unleashMonkey(
      () => _app(const StaleIndex()),
      avoid: {'Remove'},
    );
    expect(report.controls, {'Next'});
  });

  testWidgets('ignore accepts known errors', (tester) async {
    await tester.unleashMonkey(
      () => _app(const Quantity()),
      ignore: (error) => error is FormatException,
    );
  });

  testWidgets('fails when there is nothing to use', (tester) async {
    expect(
      await _errorOf(
        () => tester.unleashMonkey(
          () => _app(const CircularProgressIndicator()),
          runs: 2,
        ),
      ),
      isA<TestFailure>().having(
        (f) => f.message,
        'message',
        contains('no control to use'),
      ),
    );
  });

  group('replay', () {
    testWidgets('repeats a crash found by the monkey', (tester) async {
      for (final screen in const <Widget>[StaleIndex(), Quantity(), Home()]) {
        final found = await _crash(tester, () => _app(screen));
        expect(
          await _errorOf(
            () => tester.replayMonkey(() => _app(screen), found.steps),
          ),
          isA<MonkeyFailure>(),
        );
      }
    });

    testWidgets('passes when the steps work', (tester) async {
      await tester.replayMonkey(() => _app(const StaleIndex()), const [
        MonkeyStep.tap('Next'),
        MonkeyStep.tap('Next'),
        MonkeyStep.tap('Remove'),
      ]);
    });

    testWidgets('fails when a control is missing', (tester) async {
      expect(
        await _errorOf(
          () => tester.replayMonkey(() => _app(const StaleIndex()), const [
            MonkeyStep.tap('Nope'),
          ]),
        ),
        isA<TestFailure>().having(
          (f) => f.message,
          'message',
          contains('could not tap "Nope"'),
        ),
      );
    });

    testWidgets('picks between controls with the same name', (tester) async {
      var tapped = -1;
      await tester.replayMonkey(
        () => _app(
          Column(
            children: [
              for (var i = 0; i < 3; i++)
                TextButton(
                  onPressed: () => tapped = i,
                  child: const Text('Delete'),
                ),
            ],
          ),
        ),
        const [MonkeyStep.tap('Delete', at: 2)],
      );
      expect(tapped, 2);
    });

    testWidgets('restores the error handler', (tester) async {
      final before = FlutterError.onError;
      await tester.replayMonkey(() => _app(const StaleIndex()), const []);
      expect(FlutterError.onError, same(before));
    });
  });

  test('steps print as valid Dart', () {
    expect(
      const MonkeyStep.enterText('A\$b', "it's\n\u202E").toCode(),
      r"MonkeyStep.enterText('A\$b', 'it\'s\n\u{202e}')",
    );
    expect(
      const MonkeyStep.tap('Delete', at: 1).toCode(),
      "MonkeyStep.tap('Delete', at: 1)",
    );
    expect(
      const MonkeyStep.scroll('ListView', -300).toCode(),
      "MonkeyStep.scroll('ListView', -300)",
    );
  });
}
