/// Je eigen server kiezen (server/selfhost, Docker): adres invullen, nakijken met /health, dan registreren of
/// inloggen op die server.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../i18n.dart';
import '../../sync/backend.dart';
import '../theme.dart';
import 'auth_screens.dart' show AuthScreen, tryServer;

class SelfHostScreen extends StatefulWidget {
  const SelfHostScreen({super.key});

  @override
  State<SelfHostScreen> createState() => _SelfHostScreenState();
}

class _SelfHostScreenState extends State<SelfHostScreen> {
  late final _url = TextEditingController(text: Backend.selfUrl);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _connect({required bool register}) async {
    final url = Backend.normalizeUrl(_url.text);
    if (url.isEmpty) return setState(() => _error = tr('Fill in the address of your server.', 'Vul het adres van je server in.'));
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      final r = await http.get(Uri.parse('$url/health')).timeout(const Duration(seconds: 10));
      ok = r.statusCode == 200 && (jsonDecode(r.body) as Map?)?['ok'] == true;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      return setState(
        () => _error = tr(
          'No MacroMatrix server answered at $url. Check the address and that the server is running.',
          'Geen MacroMatrix-server antwoordde op $url. Controleer het adres en of de server draait.',
        ),
      );
    }
    await tryServer(context, Storage.selfHosted, AuthScreen(register: register), url: url);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final plain = Backend.normalizeUrl(_url.text).startsWith('http://');
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('Your own server', 'Je eigen server'), style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'Run MacroMatrix on your own computer, NAS or server with Docker (see the README). Your data then only goes there.',
                      'Draai MacroMatrix op je eigen pc, NAS of server met Docker (zie de README). Je gegevens gaan dan alleen daarheen.',
                    ),
                    style: TextStyle(fontSize: 14, height: 1.5, color: p.ink2),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    key: const ValueKey('self-host-url'),
                    controller: _url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: tr('Server address', 'Adres van de server'),
                      hintText: 'https://mm.example.org',
                      prefixIcon: const Icon(Icons.dns_outlined),
                      errorText: _error,
                      errorMaxLines: 4,
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  if (plain) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        'Without https your password travels unencrypted: only use this at home. For access from outside, use the https option in the README.',
                        'Zonder https gaat je wachtwoord onversleuteld over het netwerk: gebruik dit alleen thuis. Voor gebruik van buitenaf: de https-optie in de README.',
                      ),
                      style: TextStyle(fontSize: 12.5, height: 1.4, color: p.high),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _busy ? null : () => _connect(register: true),
                    child: Text(tr('Create account', 'Account aanmaken')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _busy ? null : () => _connect(register: false),
                    child: Text(tr('Log in', 'Inloggen')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
