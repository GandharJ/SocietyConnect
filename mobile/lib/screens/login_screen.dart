import 'package:flutter/material.dart';

import '../api.dart';
import 'admin_screen.dart';
import 'change_password_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // 10.0.2.2 is how the Android emulator reaches your computer.
  // On a real phone, use your computer's Wi-Fi IP, e.g. http://192.168.1.100:5000
  final _server = TextEditingController(text: 'http://10.0.2.2:5000');
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _server.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      final api = Api(_server.text.trim());
      final me = await api.login(_phone.text.trim(), _password.text);
      if (!mounted) return;
      _password.clear();

      if (me['mustChangePassword'] == true) {
        final changed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
              builder: (_) => ChangePasswordScreen(api: api)),
        );
        if (changed != true || !mounted) return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => me['role'] == 'Admin'
              ? AdminScreen(api: api, name: me['name'])
              : HomeScreen(api: api, name: me['name'], role: me['role']),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SocietyConnect')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone number'),
          ),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          TextField(
            controller: _server,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Server address'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _login,
            child: Text(_busy ? 'Please wait...' : 'Log in'),
          ),
        ],
      ),
    );
  }
}
