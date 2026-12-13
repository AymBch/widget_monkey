// The old import keeps the tests running on Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Crashes when the last item is removed while it is selected.
class StaleIndex extends StatefulWidget {
  const StaleIndex({super.key});

  @override
  State<StaleIndex> createState() => _StaleIndexState();
}

class _StaleIndexState extends State<StaleIndex> {
  final _items = ['Tea', 'Milk'];
  int _selected = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        if (_items.isNotEmpty) Text('Selected ${_items[_selected]}'),
        TextButton(
          onPressed: _items.isEmpty
              ? null
              : () =>
                    setState(() => _selected = (_selected + 1) % _items.length),
          child: const Text('Next'),
        ),
        TextButton(
          onPressed: _items.isEmpty ? null : () => setState(_items.removeLast),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
}

/// Crashes when the amount is not a number.
class Quantity extends StatefulWidget {
  const Quantity({super.key});

  @override
  State<Quantity> createState() => _QuantityState();
}

class _QuantityState extends State<Quantity> {
  final _amount = TextEditingController(text: '1');
  int _value = 1;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextField(
          controller: _amount,
          decoration: const InputDecoration(labelText: 'Amount'),
        ),
        Text('$_value'),
        FilledButton(
          onPressed: () => setState(() => _value = int.parse(_amount.text)),
          child: const Text('Apply'),
        ),
      ],
    ),
  );
}

class Home extends StatelessWidget {
  const Home({super.key, this.saving = const Duration(seconds: 1)});

  final Duration saving;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => SlowSave(saving)),
          ),
          child: const Text('Open'),
        ),
        TextButton(onPressed: () {}, child: const Text('Nothing')),
      ],
    ),
  );
}

/// Crashes when the user leaves before saving is done.
class SlowSave extends StatefulWidget {
  const SlowSave(this.saving, {super.key});

  final Duration saving;

  @override
  State<SlowSave> createState() => _SlowSaveState();
}

class _SlowSaveState extends State<SlowSave> {
  bool _saved = false;

  Future<void> _save() async {
    await Future<void>.delayed(widget.saving);
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Save')),
    body: TextButton(onPressed: _save, child: Text(_saved ? 'Saved' : 'Save')),
  );
}

/// Overflows when the text is long.
class Echo extends StatefulWidget {
  const Echo({super.key});

  @override
  State<Echo> createState() => _EchoState();
}

class _EchoState extends State<Echo> {
  String _text = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextField(onChanged: (text) => setState(() => _text = text)),
        Row(children: [Text(_text, maxLines: 1)]),
      ],
    ),
  );
}

/// Crashes on one row that is only reached by scrolling.
class LongList extends StatelessWidget {
  const LongList({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        for (var i = 0; i < 30; i++)
          ListTile(
            title: Text('Row $i'),
            onTap: () => i == 29 ? throw StateError('bad row') : null,
          ),
      ],
    ),
  );
}

/// Has many kinds of control and no bug.
class Healthy extends StatefulWidget {
  const Healthy({super.key});

  @override
  State<Healthy> createState() => _HealthyState();
}

class _HealthyState extends State<Healthy> {
  int _count = 0;
  bool _dark = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Healthy'),
      actions: [
        IconButton(
          tooltip: 'Settings',
          onPressed: () {},
          icon: const Icon(Icons.settings),
        ),
      ],
    ),
    body: Column(
      children: [
        Text('$_count'),
        TextButton(
          onPressed: () => setState(() => _count++),
          child: const Text('Add'),
        ),
        const TextButton(onPressed: null, child: Text('Disabled')),
        const TextField(decoration: InputDecoration(hintText: 'Name')),
        Switch(
          key: const ValueKey('dark'),
          value: _dark,
          onChanged: (value) => setState(() => _dark = value),
        ),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              content: const Text('Hello'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.maybePop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
          child: const Text('Info'),
        ),
        Stack(
          children: [
            TextButton(onPressed: () {}, child: const Text('Covered')),
            const Positioned.fill(
              child: AbsorbPointer(child: ColoredBox(color: Colors.white)),
            ),
          ],
        ),
      ],
    ),
  );
}
