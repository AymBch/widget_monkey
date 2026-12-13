import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'failure.dart';
import 'shrink.dart';
import 'step.dart';
import 'targets.dart';

/// What the monkey did when it found no crash.
class MonkeyReport {
  MonkeyReport._(this.runs, this.steps, this.controls);

  /// How many times the app was started.
  final int runs;

  /// How many steps were taken in all runs together.
  final int steps;

  /// The names of the controls that were used.
  ///
  /// Look here to see whether the monkey reached the screens you care about.
  final Set<String> controls;

  @override
  String toString() =>
      'widget_monkey: no crash in $runs runs, $steps steps, '
      '${controls.length} different controls';
}

/// Adds the monkey to [WidgetTester].
extension WidgetMonkey on WidgetTester {
  /// Uses the app at random and fails the test if the app crashes.
  ///
  /// [app] is called at the start of every run and must build a fresh app.
  /// Reset singletons, routers and other state that lives outside widgets in
  /// the same function.
  ///
  /// The monkey starts the app [runs] times and takes up to [steps] steps each
  /// time. The same [seed] always gives the same steps. Change it to explore
  /// other paths.
  ///
  /// Controls whose name is in [avoid] are left alone. Errors for which
  /// [ignore] returns true do not fail the test. Failed image downloads never
  /// do, because images cannot be downloaded in widget tests.
  ///
  /// Throws a [MonkeyFailure] when the app crashes, and a [TestFailure] when
  /// the monkey never found a control to use.
  Future<MonkeyReport> unleashMonkey(
    Widget Function() app, {
    int runs = 20,
    int steps = 50,
    int seed = 0,
    Set<String> avoid = const {},
    bool Function(Object error)? ignore,
  }) async {
    if (runs < 1) throw ArgumentError.value(runs, 'runs', 'must be 1 or more');
    if (steps < 1) {
      throw ArgumentError.value(steps, 'steps', 'must be 1 or more');
    }
    return TestAsyncUtils.guard(
      () => _unleash(app, runs, steps, seed, avoid, ignore),
    );
  }

  Future<MonkeyReport> _unleash(
    Widget Function() app,
    int runs,
    int steps,
    int seed,
    Set<String> avoid,
    bool Function(Object error)? ignore,
  ) async {
    final session = _Session(this, app, ignore);
    final controls = <String>{};
    final uses = <String, int>{};
    var total = 0;
    for (var run = 0; run < runs; run++) {
      final random = Random(seed + run);
      final result = await session.run((i) {
        if (i >= steps) return null;
        return _choose(this, random, avoid, uses);
      });
      total += result.steps.length;
      for (final step in result.steps) {
        if (step.target.isNotEmpty) controls.add(step.target);
      }
      final crash = result.crash;
      if (crash == null) continue;

      // Fewer steps can crash at another moment, such as when the app closes,
      // so the report must describe the crash that belongs to its steps.
      final crashes = Map<List<MonkeyStep>, Crash>.identity();
      Future<List<MonkeyStep>?> crashesAgain(List<MonkeyStep> list) async {
        final again = await session.replay(list, strict: false);
        final repeated = again.crash;
        if (repeated?.signature != crash.signature) return null;
        crashes[again.steps] = repeated!;
        return again.steps;
      }

      final confirmed = await crashesAgain(result.steps);
      final shortest = confirmed == null
          ? result.steps
          : await _simplify(
              await shrink(confirmed, crashesAgain),
              crashesAgain,
            );
      _fail(
        crashes[shortest] ?? crash,
        steps: shortest,
        originalStepCount: result.steps.length,
        reproducible: confirmed != null,
        seed: seed,
      );
    }
    if (controls.isEmpty) {
      throw TestFailure(
        'The monkey found no control to use in $runs runs, so this test proves '
        'nothing. The app may be stuck on a loading screen. Real network and '
        'file access do not finish in widget tests, so replace them with '
        'fakes.',
      );
    }
    final report = MonkeyReport._(runs, total, controls);
    debugPrint('$report');
    return report;
  }

  /// Repeats [steps] and fails the test if the app crashes.
  ///
  /// Use this to keep a bug fixed after [unleashMonkey] found it. The test also
  /// fails when a step cannot be done because its control is not on screen.
  Future<void> replayMonkey(
    Widget Function() app,
    List<MonkeyStep> steps, {
    bool Function(Object error)? ignore,
  }) => TestAsyncUtils.guard(() async {
    final session = _Session(this, app, ignore);
    final result = await session.replay(steps, strict: true);
    final crash = result.crash;
    if (crash != null) {
      _fail(
        crash,
        steps: result.steps,
        originalStepCount: result.steps.length,
        reproducible: true,
        seed: null,
      );
    }
  });
}

/// Turns double taps into single taps where one tap is enough.
Future<List<MonkeyStep>> _simplify(
  List<MonkeyStep> steps,
  Future<List<MonkeyStep>?> Function(List<MonkeyStep> steps) check,
) async {
  var best = steps;
  for (var i = 0; i < best.length; i++) {
    final step = best[i];
    if (step.kind != MonkeyStepKind.tapTwice) continue;
    final simpler = [...best]..[i] = MonkeyStep.tap(step.target, at: step.at);
    final used = await check(simpler);
    if (used != null && used.length == best.length) best = used;
  }
  return best;
}

Never _fail(
  Crash crash, {
  required List<MonkeyStep> steps,
  required int originalStepCount,
  required bool reproducible,
  required int? seed,
}) => Error.throwWithStackTrace(
  MonkeyFailure(
    error: crash.error,
    stack: crash.stack,
    steps: List.unmodifiable(steps),
    originalStepCount: originalStepCount,
    reproducible: reproducible,
    message: describe(
      crash,
      steps: steps,
      originalStepCount: originalStepCount,
      reproducible: reproducible,
      seed: seed,
    ),
  ),
  // Test output then shows where the app failed, not where the monkey did.
  crash.stack ?? StackTrace.current,
);

typedef _Result = ({List<MonkeyStep> steps, Crash? crash});

/// Text that often breaks parsing, layout or string handling.
final _texts = [
  '',
  ' ',
  '0',
  '-1',
  '3.14',
  '1e309',
  '99999999999999999999',
  'abc',
  "O'Brien",
  'a\nb',
  '👩‍👩‍👧',
  'مرحبا',
  '%s {0} <b>',
  'a' * 500,
];

/// Picks a random step, first by kind and then by control.
///
/// Choosing the kind first keeps a screen full of buttons from crowding out
/// scrolling and typing. Controls that were used less often in [uses] are more
/// likely, so the monkey spreads out instead of pressing the same button.
MonkeyStep _choose(
  WidgetTester tester,
  Random random,
  Set<String> avoid,
  Map<String, int> uses,
) {
  final byAbility = <Ability, List<Target>>{};
  for (final target in findTargets(tester)) {
    if (avoid.contains(target.name)) continue;
    for (final ability in target.abilities) {
      (byAbility[ability] ??= []).add(target);
    }
  }
  final taps = byAbility[Ability.tap] ?? const [];
  final holds = byAbility[Ability.longPress] ?? const [];
  final fields = byAbility[Ability.type] ?? const [];
  final scrollables = [
    ...?byAbility[Ability.scrollVertical],
    ...?byAbility[Ability.scrollHorizontal],
  ];
  final kind = _weighted(random, {
    MonkeyStepKind.tap: taps.isEmpty ? 0 : 10,
    MonkeyStepKind.tapTwice: taps.isEmpty ? 0 : 1,
    MonkeyStepKind.longPress: holds.isEmpty ? 0 : 1,
    MonkeyStepKind.enterText: fields.isEmpty ? 0 : 4,
    MonkeyStepKind.scroll: scrollables.isEmpty ? 0 : 4,
    MonkeyStepKind.back: 1,
    MonkeyStepKind.wait: 1,
  });

  Target pick(List<Target> targets) {
    final target = _weighted(random, {
      for (final t in targets) t: 1 / (1 + (uses['${t.name}#${t.at}'] ?? 0)),
    });
    uses.update('${target.name}#${target.at}', (n) => n + 1, ifAbsent: () => 1);
    return target;
  }

  switch (kind) {
    case MonkeyStepKind.tap:
      final Target(:name, :at) = pick(taps);
      return MonkeyStep.tap(name, at: at);
    case MonkeyStepKind.tapTwice:
      final Target(:name, :at) = pick(taps);
      return MonkeyStep.tapTwice(name, at: at);
    case MonkeyStepKind.longPress:
      final Target(:name, :at) = pick(holds);
      return MonkeyStep.longPress(name, at: at);
    case MonkeyStepKind.enterText:
      final Target(:name, :at) = pick(fields);
      final text = _texts[random.nextInt(_texts.length)];
      return MonkeyStep.enterText(name, text, at: at);
    case MonkeyStepKind.scroll:
      final Target(:name, :at) = pick(scrollables);
      // Mostly forward, or long lists would never be seen to the end.
      final delta = random.nextInt(5) == 0 ? -300.0 : 300.0;
      return MonkeyStep.scroll(name, delta, at: at);
    case MonkeyStepKind.back:
      return const MonkeyStep.back();
    case MonkeyStepKind.wait:
      return const MonkeyStep.wait();
  }
}

T _weighted<T>(Random random, Map<T, num> weights) {
  var rest = random.nextDouble() * weights.values.fold(0, (a, b) => a + b);
  for (final MapEntry(:key, :value) in weights.entries) {
    if (value == 0) continue;
    if (rest < value) return key;
    rest -= value;
  }
  return weights.entries.lastWhere((entry) => entry.value > 0).key;
}

/// Starts the app, uses it and collects what goes wrong.
class _Session {
  _Session(this.tester, this.app, this.ignore);

  final WidgetTester tester;
  final Widget Function() app;
  final bool Function(Object error)? ignore;

  /// Repeats [steps]. When [strict] is false, steps whose control is missing
  /// are left out instead of failing the test.
  Future<_Result> replay(List<MonkeyStep> steps, {required bool strict}) async {
    String? missing;
    final result = await run(
      (i) {
        if (i >= steps.length || missing != null) return null;
        return steps[i];
      },
      onMissing: (step) {
        if (strict) missing ??= '$step';
      },
    );
    if (missing != null && result.crash == null) {
      throw TestFailure(
        'The monkey could not $missing, because that control is not on '
        'screen. If the app was changed on purpose, update the steps.',
      );
    }
    return result;
  }

  /// Runs the app once. [next] gives the step for each turn, or null to stop.
  Future<_Result> run(
    MonkeyStep? Function(int turn) next, {
    void Function(MonkeyStep step)? onMissing,
  }) {
    final done = <MonkeyStep>[];
    final timers = <Timer>[];
    var closing = false;
    var closed = false;
    final result = Completer<_Result>();
    Crash? crash;

    void report(Object error, StackTrace? stack, {String? widget}) {
      if (crash != null || (ignore?.call(error) ?? false)) return;
      crash = Crash(error, stack, widget: widget, whileClosing: closing);
    }

    Future<void> body() async {
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.silent || details.library == 'image resource service') {
          return;
        }
        report(details.exception, details.stack, widget: widgetOf(details));
      };
      try {
        await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: app()));
        await _settle();
        for (var turn = 0; crash == null; turn++) {
          final step = next(turn);
          if (step == null) break;
          if (!await _perform(step, () => done.add(step))) {
            onMissing?.call(step);
            continue;
          }
          await _settle();
        }
      } on Object catch (error, stack) {
        report(error, stack);
      }
      closing = true;
      // Close the app and let late work finish. Errors here count too, such as
      // a setState call after the screen is gone.
      try {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      } on Object catch (error, stack) {
        report(error, stack);
      } finally {
        FlutterError.onError = previous;
      }
      // Work that is still scheduled must not leak into the next run.
      closed = true;
      for (final timer in timers) {
        timer.cancel();
      }
    }

    // The app runs in its own zone. Otherwise an error in unawaited app code
    // would end the test before the monkey can shorten the steps.
    runZonedGuarded(
      () => unawaited(
        body().whenComplete(() => result.complete((steps: done, crash: crash))),
      ),
      report,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          final timer = parent.createTimer(zone, duration, callback);
          closed ? timer.cancel() : timers.add(timer);
          return timer;
        },
        createPeriodicTimer: (self, parent, zone, period, callback) {
          final timer = parent.createPeriodicTimer(zone, period, callback);
          closed ? timer.cancel() : timers.add(timer);
          return timer;
        },
      ),
    );
    return result.future;
  }

  /// Draws a few frames. Not pumpAndSettle, which never ends while a progress
  /// indicator is on screen.
  Future<void> _settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Does [step], or returns false if its control is not on screen. Calls
  /// [begin] right before touching the app.
  Future<bool> _perform(MonkeyStep step, VoidCallback begin) async {
    switch (step.kind) {
      case MonkeyStepKind.back:
        begin();
        // The same message that Android sends for its back button.
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.navigation.name,
          SystemChannels.navigation.codec.encodeMethodCall(
            const MethodCall('popRoute'),
          ),
          (_) {},
        );
        return true;
      case MonkeyStepKind.wait:
        begin();
        await tester.pump(const Duration(seconds: 1));
        return true;
      case MonkeyStepKind.tap ||
          MonkeyStepKind.tapTwice ||
          MonkeyStepKind.longPress ||
          MonkeyStepKind.enterText ||
          MonkeyStepKind.scroll:
        break;
    }
    Target? target;
    for (final candidate in findTargets(tester)) {
      if (candidate.name == step.target &&
          candidate.at == step.at &&
          _can(candidate, step.kind)) {
        target = candidate;
      }
    }
    if (target == null) return false;
    begin();
    switch (step.kind) {
      case MonkeyStepKind.tap:
        await tester.tapAt(target.point);
      case MonkeyStepKind.tapTwice:
        await tester.tapAt(target.point);
        await tester.tapAt(target.point);
      case MonkeyStepKind.longPress:
        await tester.longPressAt(target.point);
      case MonkeyStepKind.enterText:
        final element = target.element;
        await tester.enterText(
          find.byElementPredicate((e) => identical(e, element)),
          step.text,
        );
      case MonkeyStepKind.scroll:
        final axis = (target.element.widget as Scrollable).axisDirection;
        final distance = switch (axis) {
          AxisDirection.down => Offset(0, -step.delta),
          AxisDirection.up => Offset(0, step.delta),
          AxisDirection.right => Offset(-step.delta, 0),
          AxisDirection.left => Offset(step.delta, 0),
        };
        await tester.dragFrom(target.point, distance);
      case MonkeyStepKind.back || MonkeyStepKind.wait:
        break;
    }
    return true;
  }

  bool _can(Target target, MonkeyStepKind kind) => switch (kind) {
    MonkeyStepKind.tap ||
    MonkeyStepKind.tapTwice => target.abilities.contains(Ability.tap),
    MonkeyStepKind.longPress => target.abilities.contains(Ability.longPress),
    MonkeyStepKind.enterText => target.abilities.contains(Ability.type),
    MonkeyStepKind.scroll =>
      target.abilities.contains(Ability.scrollVertical) ||
          target.abilities.contains(Ability.scrollHorizontal),
    MonkeyStepKind.back || MonkeyStepKind.wait => true,
  };
}
