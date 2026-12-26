import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'bismuto.dart';

/// Abre direto o Bismuto já configurado; sem endereço, pergunta qual é.
Future<void> openBismuto(BuildContext context) async {
  final home = Bismuto.home;
  if (home != null) return Bismuto.open(home);
  await Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const BismutoPage()),
  );
}

/// Endereço do servidor do Bismuto.
class BismutoPage extends StatefulWidget {
  const BismutoPage({super.key, this.answers = Bismuto.answers});

  /// Trocado nos testes, que não têm internet.
  final Future<bool> Function(String home) answers;

  @override
  State<BismutoPage> createState() => _BismutoPageState();
}

class _BismutoPageState extends State<BismutoPage> {
  final _address = TextEditingController(text: Bismuto.home);
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _enter() async {
    if (_checking) return;
    final address = Bismuto.parse(_address.text);
    if (address == null) {
      setState(() => _error = 'Confira o endereço.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });
    final found = await widget.answers(address.home);
    if (!mounted) return;
    if (!found) {
      setState(() {
        _checking = false;
        _error =
            'Não achei um Bismuto nesse endereço. Se ele foi ligado de novo, '
            'o endereço pode ter mudado.';
      });
      return;
    }
    await Bismuto.save(address.home);
    await Bismuto.open(address.home, path: address.path);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Bismuto'),
      backgroundColor: Colors.transparent,
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
          children: [
            const Text(
              'Onde está o seu Bismuto?',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Cole o endereço ou o link de convite que você recebeu de quem '
              'hospeda.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _address,
              enabled: !_checking,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _enter(),
              decoration: InputDecoration(
                labelText: 'Endereço',
                hintText: 'bismuto.seudominio.com',
                errorText: _error,
                errorMaxLines: 3,
                prefixIcon: const Icon(Icons.link_rounded),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _checking ? null : _enter,
              child: _checking
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : const Text('Entrar'),
            ),
          ],
        ),
      ),
    ),
  );
}
