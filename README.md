# widget_monkey

Monkey testing for Flutter. Add one test, and the monkey taps, types, scrolls
and goes back at random until your app crashes. Then it shows you the shortest
steps it found to repeat the crash.

You don't write any steps, and you don't need an emulator.

![The monkey taps around a small app, finds a crash, and shows the two taps that cause it.](https://raw.githubusercontent.com/AymBch/widget_monkey/main/doc/demo.gif)

## Install

```sh
flutter pub add dev:widget_monkey
```

## Use

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/main.dart';
import 'package:widget_monkey/widget_monkey.dart';

void main() {
  testWidgets('the app survives the monkey', (tester) async {
    await tester.unleashMonkey(() => const MyApp());
  });
}
```

Run `flutter test`. If the monkey finds a crash, you see this:

```text
The monkey crashed the app.

setState() called after dispose(): _ProfilePageState#db6ed(lifecycle state: defunct, not mounted)
  at _ProfilePageState._save (package:widget_monkey_example/main.dart:47:5)

Steps (shortened from 50):
  1. tap "Edit profile"
  2. tap "Save"
  3. close the app (always done last)

To keep this bug fixed, add a test with these steps:

  await tester.replayMonkey(() => const MyApp(), const [
    MonkeyStep.tap('Edit profile'),
    MonkeyStep.tap('Save'),
  ]);

Seed: 0
```

Paste the `replayMonkey` call into a test. It fails until you fix the bug, and
it protects you if the bug comes back.

## What counts as a crash

Any error that would make a normal widget test fail: exceptions in your code,
errors in unawaited futures, failed Flutter assertions and layout overflows.
Failed image downloads are ignored.

## Options

```dart
final report = await tester.unleashMonkey(
  () => const MyApp(),
  runs: 20,             // how many times to start the app
  steps: 50,            // how many steps to take each time
  seed: 0,              // change it to explore other paths
  avoid: {'Log out'},   // controls to leave alone
  ignore: (error) => error is KnownProblem,
);
print(report.controls); // what the monkey used
```

The same seed gives the same steps, so results don't change between your
computer and CI unless your app behaves differently there.

## Get good results

- **Build a fresh app every time.** The function you pass is called many times.
  Reset singletons, service locators and routers inside it.
- **Use fakes for the network, files and databases.** Real ones never finish in
  a widget test, so the monkey would only see a loading screen.
- **Check `report.controls`.** A pass means little if the monkey never got past
  the login screen. Start it on an inner screen if you need to.

## Limits

- It finds errors, not wrong results. A wrong price on screen looks fine to a
  monkey.
- It can miss bugs. A pass is not proof that there are none.
- It stops at the first crash. Fix it, or use `ignore` to look for more.
- It doesn't press links inside text (`TextSpan` recognizers), drag sliders, or
  use platform views such as maps and web views.

## License

MIT
