import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'keyboard_bridge.dart';

/// Configurações do Teclado Safereen. Abre pelo app (Configurações) ou pela
/// engrenagem do próprio teclado ([standalone]).
class KeyboardSettingsPage extends StatefulWidget {
  const KeyboardSettingsPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<KeyboardSettingsPage> createState() => _KeyboardSettingsPageState();
}

class _KeyboardSettingsPageState extends State<KeyboardSettingsPage>
    with WidgetsBindingObserver {
  KeyboardPrefs? _prefs;
  ({bool enabled, bool selected})? _status;

  static const _languages = {
    'pt': 'Português (Brasil)',
    'en': 'English (US)',
    'es': 'Español',
  };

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
    final prefs = await KeyboardBridge.prefs();
    final status = await KeyboardBridge.status();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _status = status;
    });
  }

  Future<void> _set(String key, Object value) async {
    final prefs = await KeyboardBridge.set(key, value);
    if (mounted) setState(() => _prefs = prefs);
  }

  void _back() {
    if (widget.standalone) {
      KeyboardBridge.close();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _back,
        ),
        title: const Text(
          'Teclado',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: prefs == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                _statusTile(),
                const _Section('Idioma'),
                _Card(
                  children: [
                    for (final entry in _languages.entries)
                      RadioListTile<String>(
                        value: entry.key,
                        // ignore: deprecated_member_use
                        groupValue: prefs.language,
                        // ignore: deprecated_member_use
                        onChanged: (v) => _set('language', v!),
                        activeColor: AppColors.purple,
                        title: Text(entry.value),
                        secondary: const Icon(
                          Icons.translate_rounded,
                          color: AppColors.purple,
                        ),
                      ),
                  ],
                ),
                const _Note(
                  'O sublinhado vermelho vem do corretor do Android e segue '
                  'o idioma escolhido aqui.',
                ),
                const _Section('Toque'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.vibration_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Vibrar ao tocar'),
                      value: prefs.vibrate,
                      onChanged: (v) => _set('vibrate', v),
                    ),
                    if (prefs.vibrate)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'light', label: Text('Leve')),
                            ButtonSegment(
                              value: 'medium',
                              label: Text('Média'),
                            ),
                            ButtonSegment(
                              value: 'strong',
                              label: Text('Forte'),
                            ),
                          ],
                          selected: {prefs.vibrateStrength},
                          showSelectedIcon: false,
                          onSelectionChanged: (v) =>
                              _set('vibrateStrength', v.first),
                        ),
                      ),
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.volume_up_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Som ao tocar'),
                      value: prefs.sound,
                      onChanged: (v) => _set('sound', v),
                    ),
                  ],
                ),
                const _Section('Digitação'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.text_fields_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Maiúscula automática'),
                      subtitle: const Text('No começo de cada frase.'),
                      value: prefs.autoCaps,
                      onChanged: (v) => _set('autoCaps', v),
                    ),
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.space_bar_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Ponto com espaço duplo'),
                      subtitle: const Text('Dois espaços seguidos viram ". ".'),
                      value: prefs.doubleSpacePeriod,
                      onChanged: (v) => _set('doubleSpacePeriod', v),
                    ),
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.pin_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Números nas teclas de cima'),
                      subtitle: const Text(
                        'Segure a letra para digitar o número.',
                      ),
                      value: prefs.numberHints,
                      onChanged: (v) => _set('numberHints', v),
                    ),
                  ],
                ),
                const _Section('Sistema'),
                _Card(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.spellcheck_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Corretor ortográfico'),
                      subtitle: const Text(
                        'Ligar, desligar ou trocar o corretor.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: KeyboardBridge.openSpellChecker,
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.keyboard_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Teclados do Android'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: KeyboardBridge.openSystemSettings,
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _statusTile() {
    final status = _status;
    final (title, subtitle, icon, color) = switch (status) {
      null => ('Teclado', '…', Icons.keyboard_rounded, AppColors.purple),
      (enabled: false, selected: _) => (
        'Ativar o teclado',
        'Ligue "Safereen Zone" na lista de teclados.',
        Icons.keyboard_rounded,
        AppColors.purple,
      ),
      (enabled: true, selected: false) => (
        'Usar este teclado',
        'Toque e escolha "Safereen Zone".',
        Icons.keyboard_alt_outlined,
        AppColors.purple,
      ),
      (enabled: true, selected: true) => (
        'Safereen Zone em uso',
        'Toque para trocar de teclado.',
        Icons.check_circle_rounded,
        AppColors.green,
      ),
    };
    return _Card(
      children: [
        ListTile(
          leading: Icon(icon, color: color),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            if (status?.enabled == true) {
              await KeyboardBridge.pick();
              await Future<void>.delayed(const Duration(seconds: 1));
              await _load();
            } else {
              await KeyboardBridge.openSystemSettings();
            }
          },
        ),
      ],
    );
  }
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
      side: const BorderSide(color: AppColors.sand),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}
