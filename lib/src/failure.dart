import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'step.dart';

/// An error raised by the app while the monkey was using it.
class Crash {
  Crash(this.error, this.stack, {this.widget, this.whileClosing = false});

  final Object error;
  final StackTrace? stack;

  /// The widget that caused the error and where it was created, if known.
  final String? widget;

  /// Whether the error came after the last step, when the app was closed.
  final bool whileClosing;

  /// The first line of the stack that is not Flutter, Dart or this package.
  late final String? appFrame = () {
    for (final line in '${stack ?? ''}'.split('\n')) {
      if (!line.startsWith('#')) continue;
      if (line.contains(
        RegExp(
          r'\((dart:|package:(flutter|flutter_test|widget_monkey|test_api|'
          r'stack_trace|fake_async)/)',
        ),
      )) {
        continue;
      }
      return line.replaceFirst(RegExp(r'^#\d+\s+'), '').trim();
    }
    return null;
  }();

  /// The first line of the error message.
  late final String summary = () {
    final error = this.error;
    final text = error is FlutterError
        ? error.diagnostics.first.toDescription()
        : '$error';
    return text.trim().split('\n').first.trim();
  }();

  /// Equal for two crashes with the same cause, even if hash codes, sizes or
  /// values in the message differ.
  late final String signature =
      '${error.runtimeType}|'
      '${appFrame ?? widget ?? summary.replaceAll(RegExp(r'#[0-9a-f]{5}|\d+'), '#')}';
}

/// Finds the widget that Flutter blames for an error, with its file and line.
String? widgetOf(FlutterErrorDetails details) {
  for (final node in details.toDiagnosticsNode().getProperties()) {
    if (node.name == 'The relevant error-causing widget was') {
      return node.getChildren().firstOrNull?.toDescription().trim();
    }
  }
  return null;
}

/// Thrown when the monkey crashes the app.
class MonkeyFailure extends TestFailure {
  /// Creates a failure. Used by the monkey, and public so that a test can
  /// catch it and look at [steps].
  MonkeyFailure({
    required this.error,
    required this.stack,
    required this.steps,
    required this.originalStepCount,
    required this.reproducible,
    required String message,
  }) : super(message);

  /// The error raised by the app.
  final Object error;

  /// Where [error] was raised, if known.
  final StackTrace? stack;

  /// The shortest steps found that lead to [error].
  final List<MonkeyStep> steps;

  /// How many steps the monkey took before it shortened them.
  final int originalStepCount;

  /// Whether the same steps crashed the app a second time.
  ///
  /// When false, the app probably keeps state outside its widgets.
  final bool reproducible;
}

/// Builds the text a developer reads when the test fails.
String describe(
  Crash crash, {
  required List<MonkeyStep> steps,
  required int originalStepCount,
  required bool reproducible,
  required int? seed,
}) {
  final out = StringBuffer()
    ..writeln('The monkey crashed the app.')
    ..writeln()
    ..writeln(crash.summary);
  if (crash.appFrame != null) {
    out.writeln('  at ${crash.appFrame}');
  } else if (crash.widget != null) {
    out.writeln('  in ${crash.widget}');
  } else {
    // Nothing says where it happened, so show more of the message.
    for (final line in '${crash.error}'.trim().split('\n').skip(1).take(6)) {
      out.writeln('  $line');
    }
  }
  out.writeln();
  if (steps.isEmpty && !crash.whileClosing) {
    out.writeln('It crashed on its own, before any step.');
  } else {
    final shortened = steps.length < originalStepCount
        ? ' (shortened from $originalStepCount)'
        : '';
    out.writeln('Steps$shortened:');
    for (final (i, step) in steps.indexed) {
      out.writeln('  ${i + 1}. $step');
    }
    if (crash.whileClosing) {
      out.writeln('  ${steps.length + 1}. close the app (always done last)');
    }
  }
  out.writeln();
  if (reproducible) {
    out
      ..writeln('To keep this bug fixed, add a test with these steps:')
      ..writeln()
      // Repeated text such as 'a' * 500 is not a constant expression.
      ..writeln(
        '  await tester.replayMonkey(() => const MyApp(), '
        "${steps.any((s) => s.toCode().contains("' * ")) ? '' : 'const '}[",
      );
    for (final step in steps) {
      out.writeln('    ${step.toCode()},');
    }
    out.writeln('  ]);');
  } else {
    out.writeln(
      'The same steps did not crash the app a second time. It probably keeps '
      'state outside its widgets, such as a singleton. Reset that state in the '
      'function that builds the app.',
    );
  }
  if (seed != null) {
    out
      ..writeln()
      ..writeln('Seed: $seed');
  }
  return out.toString().trimRight();
}
