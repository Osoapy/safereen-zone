import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'call_filter.dart';

/// Filtro de chamadas: recusa golpes e telemarketing antes de tocar.
class CallFilterPage extends StatefulWidget {
  const CallFilterPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<CallFilterPage> createState() => _CallFilterPageState();
}

class _CallFilterPageState extends State<CallFilterPage>
    with WidgetsBindingObserver {
  late final _account =
      widget.account ??
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid);
  CallFilterState? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final state = await CallFilter.state();
    if (mounted) setState(() => _state = state);
  }

  Future<void> _save(CallConfig config) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await CallFilter.save(_account, config);
    } catch (error) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Não foi possível salvar na conta.')),
      );
    }
    await _load();
  }

  Future<void> _toggle(bool on) async {
    await _save(_state!.config.having('enabled', on));
    if (on && _state?.granted == false) await CallFilter.requestRole();
  }

  Future<void> _add(String list, String title, String hint) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _NumberDialog(title: title, hint: hint),
    );
    if (value == null || !mounted) return;
    final config = _state!.config;
    await _save(
      list == 'prefixes'
          ? config.having(list, {...config.list(list), value}.toList())
          : config.moving(value, list),
    );
  }

  Future<void> _callActions(ScreenedCall call) async {
    final target = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                call.number,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('É golpe: bloquear sempre'),
              onTap: () => Navigator.pop(context, 'blocked'),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline_rounded),
              title: const Text('Confiar: deixar tocar sempre'),
              onTap: () => Navigator.pop(context, 'allowed'),
            ),
          ],
        ),
      ),
    );
    if (target != null) {
      await _save(_state!.config.moving(call.number, target));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chamadas'),
        backgroundColor: Colors.transparent,
      ),
      body: state == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: state.available
                  ? _content(state)
                  : const [
                      _Note(
                        'O filtro precisa de um celular com telefone e '
                        'Android 10 ou mais novo.',
                      ),
                    ],
            ),
    );
  }

  List<Widget> _content(CallFilterState state) {
    final config = state.config;
    final on = config.flag('enabled');
    Widget option(String name, IconData icon, String title, String subtitle) =>
        SwitchListTile(
          secondary: Icon(icon, color: AppColors.purple),
          title: Text(title),
          subtitle: Text(subtitle),
          value: config.flag(name),
          onChanged: on ? (v) => _save(config.having(name, v)) : null,
        );
    return [
      _Card(
        children: [
          SwitchListTile(
            secondary: Icon(
              Icons.phone_disabled_rounded,
              color: on && state.granted ? AppColors.green : AppColors.purple,
            ),
            title: const Text('Bloquear chamadas de golpe'),
            subtitle: Text(
              on && state.granted
                  ? 'Ligado. Quem está nos contatos sempre toca.'
                  : 'Recusa antes de tocar.',
            ),
            value: on,
            onChanged: _toggle,
          ),
          if (on && !state.granted)
            ListTile(
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.orange,
              ),
              title: const Text('Falta permitir'),
              subtitle: const Text(
                'Escolha o Safereen Zone como app de identificação de '
                'chamadas e spam.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: CallFilter.requestRole,
            ),
        ],
      ),
      const _Section('O que bloquear'),
      _Card(
        children: [
          option(
            'unverified',
            Icons.gpp_bad_rounded,
            'Origem falsa',
            'Quando a operadora avisa que o número foi forjado.',
          ),
          option(
            'hidden',
            Icons.visibility_off_rounded,
            'Número oculto',
            'Chamadas sem identificação.',
          ),
          option(
            'international',
            Icons.public_rounded,
            'Do exterior',
            'Números de fora do Brasil que não estão nos contatos.',
          ),
          option(
            'unknown',
            Icons.person_off_rounded,
            'Todos fora dos contatos',
            'O mais forte. Pode barrar entrega, médico e banco.',
          ),
          if (config.flag('unknown'))
            option(
              'allowRepeat',
              Icons.replay_rounded,
              'Deixar passar quem insiste',
              'A segunda ligação em até 5 minutos toca.',
            ),
        ],
      ),
      const _Section('Como bloquear'),
      _Card(
        children: [
          option(
            'silence',
            Icons.volume_off_rounded,
            'Só silenciar',
            'A tela mostra a chamada, mas o celular não toca.',
          ),
        ],
      ),
      _numbers(
        config,
        'prefixes',
        'Começos bloqueados',
        'Bloquear começo',
        '0303',
      ),
      _numbers(
        config,
        'blocked',
        'Números bloqueados',
        'Bloquear número',
        '11 98765-4321',
      ),
      _numbers(
        config,
        'allowed',
        'Sempre deixar tocar',
        'Liberar número',
        '11 98765-4321',
      ),
      Row(
        children: [
          const Expanded(child: _Section('Últimas chamadas')),
          if (state.history.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextButton(
                onPressed: () async {
                  await CallFilter.clearHistory();
                  await _load();
                },
                child: const Text('Limpar'),
              ),
            ),
        ],
      ),
      if (state.history.isEmpty)
        const _Note('As chamadas de fora dos contatos aparecem aqui.')
      else
        _Card(
          children: [
            for (final call in state.history)
              ListTile(
                leading: Icon(
                  call.reason == null
                      ? Icons.call_received_rounded
                      : Icons.block_rounded,
                  color: call.reason == null
                      ? AppColors.green
                      : AppColors.coral,
                ),
                title: Text(
                  call.number.isEmpty ? 'Número oculto' : call.number,
                ),
                subtitle: Text('${call.reason ?? 'Tocou'} · ${_when(call.at)}'),
                onTap: call.number.isEmpty ? null : () => _callActions(call),
              ),
          ],
        ),
      const _Note(
        'O app não consulta uma lista de golpistas na internet: decide só '
        'pelas suas regras. O histórico fica neste celular.',
      ),
    ];
  }

  String _when(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)} às ${two(at.hour)}:${two(at.minute)}';
  }

  Widget _numbers(
    CallConfig config,
    String list,
    String title,
    String dialog,
    String hint,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Section(title),
      _Card(
        children: [
          for (final number in config.list(list))
            ListTile(
              title: Text(number),
              trailing: IconButton(
                tooltip: 'Tirar da lista',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _save(
                  config.having(list, [
                    ...config.list(list).where((item) => item != number),
                  ]),
                ),
              ),
            ),
          ListTile(
            leading: Icon(Icons.add_rounded, color: AppColors.purple),
            title: Text(dialog),
            onTap: () => _add(list, dialog, hint),
          ),
        ],
      ),
    ],
  );
}

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({required this.title, required this.hint});
  final String title;
  final String hint;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    // Um começo de 1 dígito bloquearia quase tudo.
    if (value.replaceAll(RegExp(r'\D'), '').length < 2) return;
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.phone,
      decoration: InputDecoration(hintText: widget.hint),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Salvar')),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Text(
      text,
      style: TextStyle(color: AppColors.ink.withValues(alpha: .65)),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.softCream,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: AppColors.sand),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}
