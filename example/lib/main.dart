// The old import keeps the example running on Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() => runApp(const MyApp());

/// An app with one bug: leaving the profile while it saves causes an error.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(home: HomePage());
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Home')),
    body: Center(
      child: FilledButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const ProfilePage()),
        ),
        child: const Text('Edit profile'),
      ),
    ),
  );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _saved = false;

  Future<void> _save() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    // The bug: the page may be closed by now. The fix is:
    // if (!mounted) return;
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profile')),
    body: Column(
      children: [
        const TextField(decoration: InputDecoration(labelText: 'Name')),
        FilledButton(onPressed: _save, child: Text(_saved ? 'Saved' : 'Save')),
      ],
    ),
  );
}
