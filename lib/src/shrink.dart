/// Removes items from [items] for as long as [check] still succeeds.
///
/// [check] returns the items that were really used, which may be fewer than it
/// was given, or null when the shorter list no longer works. Large pieces are
/// tried first, then smaller ones, then single items. At most [budget] checks
/// are made.
Future<List<T>> shrink<T>(
  List<T> items,
  Future<List<T>?> Function(List<T> shorter) check, {
  int budget = 300,
}) async {
  var best = items;
  var size = (best.length / 2).ceil();
  while (size >= 1 && best.isNotEmpty) {
    var removed = false;
    var start = 0;
    while (start < best.length) {
      if (budget-- <= 0) return best;
      final end = (start + size).clamp(0, best.length);
      final shorter = [...best.take(start), ...best.skip(end)];
      final used = await check(shorter);
      if (used != null && used.length < best.length) {
        best = used;
        removed = true;
      } else {
        start += size;
      }
    }
    if (size == 1 && !removed) break;
    if (size > 1) size = (size / 2).floor();
  }
  // Two steps can cancel each other out, such as switching something on and
  // off. Neither can go alone, so try every pair while the list is short.
  for (var a = 0; a < best.length - 1 && best.length <= 12; a++) {
    for (var b = a + 1; b < best.length; b++) {
      if (budget-- <= 0) return best;
      final used = await check([
        for (final (i, item) in best.indexed)
          if (i != a && i != b) item,
      ]);
      if (used != null && used.length < best.length) {
        best = used;
        a = -1;
        break;
      }
    }
  }
  return best;
}
