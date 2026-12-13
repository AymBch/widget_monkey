import 'package:flutter/foundation.dart';

/// What the monkey does in one [MonkeyStep].
enum MonkeyStepKind {
  /// Taps a control once.
  tap,

  /// Taps a control twice with no frame in between, like an impatient user.
  tapTwice,

  /// Presses a control for longer than the long press timeout.
  longPress,

  /// Replaces the text of a text field.
  enterText,

  /// Drags a scrollable area.
  scroll,

  /// Presses the system back button.
  back,

  /// Does nothing for one second, so that pending work can finish.
  wait,
}

/// One thing the monkey did.
///
/// Controls are named by what a person sees: their text, tooltip, semantics
/// label or hint. When several controls on screen share a name, [at] says which
/// one is meant, counting from 0.
@immutable
class MonkeyStep {
  const MonkeyStep._(
    this.kind, {
    this.target = '',
    this.at = 0,
    this.text = '',
    this.delta = 0,
  });

  /// Taps the control named [target].
  const MonkeyStep.tap(String target, {int at = 0})
    : this._(MonkeyStepKind.tap, target: target, at: at);

  /// Taps the control named [target] twice with no frame in between.
  const MonkeyStep.tapTwice(String target, {int at = 0})
    : this._(MonkeyStepKind.tapTwice, target: target, at: at);

  /// Long presses the control named [target].
  const MonkeyStep.longPress(String target, {int at = 0})
    : this._(MonkeyStepKind.longPress, target: target, at: at);

  /// Replaces the text of the field named [target] with [text].
  const MonkeyStep.enterText(String target, String text, {int at = 0})
    : this._(MonkeyStepKind.enterText, target: target, at: at, text: text);

  /// Scrolls the area named [target] by [delta] logical pixels.
  ///
  /// A positive [delta] moves towards the end of the content.
  const MonkeyStep.scroll(String target, double delta, {int at = 0})
    : this._(MonkeyStepKind.scroll, target: target, at: at, delta: delta);

  /// Presses the system back button.
  const MonkeyStep.back() : this._(MonkeyStepKind.back);

  /// Lets one second pass.
  const MonkeyStep.wait() : this._(MonkeyStepKind.wait);

  /// What this step does.
  final MonkeyStepKind kind;

  /// The name of the control, or an empty string for [back] and [wait].
  final String target;

  /// Which of the controls named [target] is meant, counting from 0.
  final int at;

  /// The text typed by an [MonkeyStepKind.enterText] step.
  final String text;

  /// The distance moved by a [MonkeyStepKind.scroll] step.
  final double delta;

  /// This step as Dart source code.
  String toCode() {
    final which = at == 0 ? '' : ', at: $at';
    final name = _literal(target);
    return switch (kind) {
      MonkeyStepKind.tap => 'MonkeyStep.tap($name$which)',
      MonkeyStepKind.tapTwice => 'MonkeyStep.tapTwice($name$which)',
      MonkeyStepKind.longPress => 'MonkeyStep.longPress($name$which)',
      MonkeyStepKind.enterText =>
        'MonkeyStep.enterText($name, ${_literal(text)}$which)',
      MonkeyStepKind.scroll =>
        'MonkeyStep.scroll($name, ${delta.round()}$which)',
      MonkeyStepKind.back => 'MonkeyStep.back()',
      MonkeyStepKind.wait => 'MonkeyStep.wait()',
    };
  }

  @override
  String toString() {
    final name = '"$target"${at == 0 ? '' : ' (number ${at + 1})'}';
    return switch (kind) {
      MonkeyStepKind.tap => 'tap $name',
      MonkeyStepKind.tapTwice => 'tap $name twice, fast',
      MonkeyStepKind.longPress => 'long press $name',
      MonkeyStepKind.enterText => 'type ${_literal(text)} into $name',
      MonkeyStepKind.scroll =>
        'scroll $name ${delta > 0 ? 'forward' : 'backward'}',
      MonkeyStepKind.back => 'press back',
      MonkeyStepKind.wait => 'wait 1 second',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is MonkeyStep &&
      other.kind == kind &&
      other.target == target &&
      other.at == at &&
      other.text == text &&
      other.delta == delta;

  @override
  int get hashCode => Object.hash(kind, target, at, text, delta);
}

/// [value] as a Dart string literal, with long repeated text kept short.
String _literal(String value) {
  if (value.length > 20 && value == value[0] * value.length) {
    return '${_literal(value[0])} * ${value.length}';
  }
  final out = StringBuffer("'");
  for (final rune in value.runes) {
    switch (rune) {
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      case 0x24 || 0x27 || 0x5C:
        out.write('\\${String.fromCharCode(rune)}');
      // Invisible and direction-changing characters would corrupt the source.
      case < 0x20 ||
          0x7F ||
          0xA0 ||
          (>= 0x200B && <= 0x200F) ||
          (>= 0x2028 && <= 0x202E) ||
          (>= 0x2060 && <= 0x2069) ||
          (>= 0xE000 && <= 0xF8FF) ||
          0xFEFF ||
          >= 0xF0000:
        out.write('\\u{${rune.toRadixString(16)}}');
      default:
        out.writeCharCode(rune);
    }
  }
  out.write("'");
  return out.toString();
}
