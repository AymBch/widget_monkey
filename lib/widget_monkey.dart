/// Monkey testing for Flutter widget tests.
///
/// Call `tester.unleashMonkey(() => const MyApp())` inside `testWidgets`. The
/// monkey uses the app at random. When the app crashes, the test fails with the
/// shortest steps it found and a ready-to-paste regression test.
library;

export 'src/failure.dart' show MonkeyFailure;
export 'src/monkey.dart' show MonkeyReport, WidgetMonkey;
export 'src/step.dart' show MonkeyStep, MonkeyStepKind;
