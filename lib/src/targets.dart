import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A control on screen that can be used right now.
class Target {
  Target(this.element, this.name, this.point, this.abilities);

  final Element element;
  final String name;

  /// A global position where the control really receives touches.
  final Offset point;
  final Set<Ability> abilities;

  /// Position among the controls on screen with the same [name].
  int at = 0;
}

enum Ability { tap, longPress, type, scrollVertical, scrollHorizontal }

/// Finds every control that a user could touch at this moment.
List<Target> findTargets(WidgetTester tester) {
  final found = <(Element, RenderBox, Set<Ability>)>[];
  final fieldOwners = <Element>{};

  void visit(Element element) {
    final abilities = _abilities(element);
    if (abilities.isNotEmpty) {
      final box = element.renderObject;
      if (box is RenderBox &&
          box.attached &&
          box.hasSize &&
          !box.size.isEmpty) {
        found.add((element, box, abilities));
      }
    }
    // A text field brings its own gesture detectors. Typing covers those.
    if (element.widget is EditableText) {
      if (_owner(element) case final owner?) fieldOwners.add(owner);
      return;
    }
    // Skips offstage routes and tabs.
    element.debugVisitOnstageChildren(visit);
  }

  tester.binding.rootElement?.visitChildren(visit);
  // So does the decoration around the field.
  found.removeWhere(
    (entry) =>
        entry.$1.widget is RawGestureDetector &&
        fieldOwners.contains(_owner(entry.$1)),
  );

  final touchable = {
    for (final (_, box, abilities) in found)
      if (!_onlyScrolls(abilities)) box,
  };
  final targets = <Target>[];
  final seen = <String, int>{};
  for (final (element, box, abilities) in found) {
    final point = _touchPoint(
      tester,
      element,
      box,
      _onlyScrolls(abilities) ? null : touchable,
    );
    if (point == null) continue;
    final target = Target(element, _nameOf(element), point, abilities);
    target.at = seen.update(target.name, (n) => n + 1, ifAbsent: () => 0);
    targets.add(target);
  }
  return targets;
}

bool _onlyScrolls(Set<Ability> abilities) => abilities.every(
  (a) => a == Ability.scrollVertical || a == Ability.scrollHorizontal,
);

Set<Ability> _abilities(Element element) {
  final widget = element.widget;
  if (widget is EditableText) {
    return widget.readOnly ? const {} : const {Ability.type};
  }
  if (widget is Scrollable) {
    final position = (element as StatefulElement).state as ScrollableState;
    if (!position.position.hasContentDimensions ||
        !position.position.physics.shouldAcceptUserOffset(position.position)) {
      return const {};
    }
    return {
      axisDirectionToAxis(widget.axisDirection) == Axis.vertical
          ? Ability.scrollVertical
          : Ability.scrollHorizontal,
    };
  }
  // The area around a dialog that closes it.
  if (widget is ModalBarrier && widget.dismissible) return const {Ability.tap};
  if (widget is RawGestureDetector) {
    return {
      for (final type in widget.gestures.keys)
        if (type == TapGestureRecognizer)
          Ability.tap
        else if (type == LongPressGestureRecognizer)
          Ability.longPress,
    };
  }
  return const {};
}

/// Returns a point where [box] is the front-most control, or null if it is
/// covered, disabled for touch or outside the screen.
Offset? _touchPoint(
  WidgetTester tester,
  Element element,
  RenderBox box,
  Set<RenderBox>? touchable,
) {
  final view = View.of(element);
  final screen = Offset.zero & view.physicalSize / view.devicePixelRatio;
  for (final spot in const [
    Alignment.center,
    Alignment(-0.8, 0),
    Alignment(0.8, 0),
    Alignment(0, -0.8),
    Alignment(0, 0.8),
  ]) {
    final point = box.localToGlobal(spot.alongSize(box.size));
    if (!point.isFinite || !screen.contains(point)) continue;
    final result = HitTestResult();
    tester.binding.hitTestInView(result, point, view.viewId);
    for (final entry in result.path) {
      final hit = entry.target;
      if (identical(hit, box)) return point;
      // Another control is in front and would win the tap.
      if (touchable != null && touchable.contains(hit)) break;
    }
  }
  return null;
}

/// Names a control the way a person would: by its text, then its tooltip or
/// semantics label, then its key, then its widget type.
String _nameOf(Element element) {
  final widget = element.widget;
  if (widget is Scrollable) return _key(element) ?? _ownWidget(element);
  if (widget is ModalBarrier) return 'ModalBarrier';

  final above = <Element>[];
  element.visitAncestorElements((ancestor) {
    // Stop where the ancestor also contains other controls.
    if (ancestor is MultiChildRenderObjectElement ||
        ancestor.widget is RawGestureDetector ||
        ancestor.widget is Scrollable ||
        ancestor.renderObject is! RenderBox) {
      return false;
    }
    above.add(ancestor);
    return true;
  });

  if (widget is EditableText) {
    return _fieldHint(element) ?? _key(element) ?? _ownWidget(element);
  }

  String? text;
  String? label;
  void down(Element child) {
    if (text != null) return;
    final w = child.widget;
    if (w is RichText) {
      final plain = w.text.toPlainText(includePlaceholders: false).trim();
      // Icons are drawn as text from the private use area.
      if (plain.isNotEmpty && !plain.runes.every(_isPrivateUse)) text = plain;
    } else if (w is Semantics) {
      label ??= _semanticsName(w);
    }
    child.visitChildren(down);
  }

  element.visitChildren(down);
  for (final ancestor in above) {
    final w = ancestor.widget;
    if (w is Semantics) label ??= _semanticsName(w);
  }
  final name = text ?? label ?? _key(element) ?? _ownWidget(element);
  final oneLine = name.replaceAll(RegExp(r'\s+'), ' ');
  return oneLine.length <= 60 ? oneLine : oneLine.substring(0, 60).trimRight();
}

bool _isPrivateUse(int rune) =>
    (rune >= 0xE000 && rune <= 0xF8FF) || rune >= 0xF0000;

String? _semanticsName(Semantics widget) {
  final properties = widget.properties;
  for (final value in [
    properties.label,
    properties.attributedLabel?.string,
    properties.tooltip,
  ]) {
    if (value != null && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

/// Reads the label or hint of the decoration around a text field.
///
/// The decoration belongs to a design library, which this package does not
/// depend on, so the text is found by position: the first text that is drawn
/// inside the same field but outside the editable area.
String? _fieldHint(Element field) {
  final owner = _owner(field);
  if (owner == null || identical(owner, field)) return null;
  String? text;
  void down(Element child) {
    if (text != null || identical(child, field)) return;
    final w = child.widget;
    if (w is RichText) {
      final plain = w.text.toPlainText(includePlaceholders: false).trim();
      if (plain.isNotEmpty && !plain.runes.every(_isPrivateUse)) text = plain;
    }
    child.visitChildren(down);
  }

  owner.visitChildren(down);
  return text;
}

String? _key(Element element) {
  String? read(Key? key) =>
      key is ValueKey<String> && key.value.isNotEmpty ? key.value : null;

  var name = read(element.widget.key);
  if (name != null) return name;
  element.visitAncestorElements((ancestor) {
    name = read(ancestor.widget.key);
    // The widget the developer wrote is the last one whose key counts.
    return name == null && !_isLocal(ancestor.widget);
  });
  return name;
}

/// The type of the nearest widget written by the developer, such as
/// `FilledButton`, instead of the detector buried inside it.
String _ownWidget(Element element) =>
    '${(_owner(element) ?? element).widget.runtimeType}';

Element? _owner(Element element) {
  if (_isLocal(element.widget)) return element;
  Element? owner;
  element.visitAncestorElements((ancestor) {
    if (!_isLocal(ancestor.widget)) return true;
    owner = ancestor;
    return false;
  });
  return owner;
}

bool _isLocal(Widget widget) => debugIsWidgetLocalCreation(widget);
