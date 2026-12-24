import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'keyboard_bridge.dart';

/// App do Teclado Safereen. Abre pelo card na tela inicial ou segurando a
/// engrenagem (ou a vírgula) no próprio teclado ([standalone]).
class KeyboardSettingsPage extends StatefulWidget {
  const KeyboardSettingsPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<KeyboardSettingsPage> createState() => _KeyboardSettingsPageState();
}

class _KeyboardSettingsPageState extends State<KeyboardSettingsPage>
    with WidgetsBindingObserver {
  KeyboardPrefs? _prefs;
  ({bool enabled, bool selected, bool spellChecker})? _status;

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

  Future<void> _editGiphyKey() async {
    final controller = TextEditingController(text: _prefs?.giphyKey);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chave do GIPHY'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Crie uma conta grátis no GIPHY Developers, toque em "Create an '
              'API Key", escolha "API" e cole a chave aqui.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Chave da API'),
            ),
            TextButton.icon(
              onPressed: KeyboardBridge.openGiphy,
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Abrir o GIPHY Developers'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (value != null) await _set('giphyKey', value);
  }

  Future<void> _set(String key, Object value) async {
    final prefs = await KeyboardBridge.set(key, value);
    if (mounted) setState(() => _prefs = prefs);
  }

  Future<void> _spellChecker() async {
    final done =
        _status?.spellChecker != true && await KeyboardBridge.useSpellChecker();
    if (!done) await KeyboardBridge.openSpellChecker();
    await _load();
  }

  Future<void> _forgetWords() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Esquecer palavras aprendidas?'),
        content: const Text('O corretor volta a corrigir essas palavras.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Esquecer'),
          ),
        ],
      ),
    );
    if (sure == true) await KeyboardBridge.forgetWords();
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
                        secondary: Icon(
                          Icons.translate_rounded,
                          color: AppColors.purple,
                        ),
                      ),
                  ],
                ),
                const _Note(
                  'O corretor e as sugestões seguem o idioma escolhido aqui.',
                ),
                const _Section('Toque'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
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
                      secondary: Icon(
                        Icons.volume_up_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Som ao tocar'),
                      value: prefs.sound,
                      onChanged: (v) => _set('sound', v),
                    ),
                    SwitchListTile(
                      secondary: Icon(
                        Icons.zoom_in_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Ampliar a letra tocada'),
                      value: prefs.keyPreview,
                      onChanged: (v) => _set('keyPreview', v),
                    ),
                  ],
                ),
                const _Section('Corretor'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        Icons.auto_fix_high_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Corrigir ao digitar'),
                      subtitle: const Text(
                        'Ao apertar espaço. Apagar logo depois desfaz.',
                      ),
                      value: prefs.autoCorrect,
                      onChanged: (v) => _set('autoCorrect', v),
                    ),
                    SwitchListTile(
                      secondary: Icon(
                        Icons.short_text_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Sugestões acima das teclas'),
                      value: prefs.suggestions,
                      onChanged: (v) => _set('suggestions', v),
                    ),
                    ListTile(
                      leading: Icon(
                        _status?.spellChecker == true
                            ? Icons.check_circle_rounded
                            : Icons.spellcheck_rounded,
                        color: _status?.spellChecker == true
                            ? AppColors.green
                            : AppColors.purple,
                      ),
                      title: const Text('Sublinhado vermelho'),
                      subtitle: Text(
                        _status?.spellChecker == true
                            ? 'Usando o corretor do Safereen.'
                            : 'Toque para usar o corretor do Safereen, que '
                                  'conhece as gírias.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _spellChecker,
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.delete_sweep_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Esquecer palavras aprendidas'),
                      onTap: _forgetWords,
                    ),
                  ],
                ),
                const _Note(
                  'Gírias e abreviações (pqp, wtf, rt, dd, prc, pprt, fdp, '
                  'mn, vc, tmj…) não são corrigidas. Toque na palavra '
                  'digitada, acima das teclas, para o teclado aprender.',
                ),
                const _Section('Digitação'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        Icons.text_fields_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Maiúscula automática'),
                      subtitle: const Text('No começo de cada frase.'),
                      value: prefs.autoCaps,
                      onChanged: (v) => _set('autoCaps', v),
                    ),
                    SwitchListTile(
                      secondary: Icon(
                        Icons.space_bar_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Ponto com espaço duplo'),
                      subtitle: const Text('Dois espaços seguidos viram ". ".'),
                      value: prefs.doubleSpacePeriod,
                      onChanged: (v) => _set('doubleSpacePeriod', v),
                    ),
                    SwitchListTile(
                      secondary: Icon(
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
                    SwitchListTile(
                      secondary: Icon(
                        Icons.alternate_email_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Símbolos nas outras letras'),
                      subtitle: const Text('Segure a letra para digitar.'),
                      value: prefs.symbolHints,
                      onChanged: (v) => _set('symbolHints', v),
                    ),
                    if (prefs.language == 'pt')
                      SwitchListTile(
                        secondary: Icon(
                          Icons.keyboard_alt_outlined,
                          color: AppColors.purple,
                        ),
                        title: const Text('Tecla Ç'),
                        subtitle: const Text(
                          'Desligada, o ç sai ao segurar o C.',
                        ),
                        value: prefs.cedillaKey,
                        onChanged: (v) => _set('cedillaKey', v),
                      ),
                  ],
                ),
                const _Section('Área de transferência'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        Icons.content_paste_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Histórico do que foi copiado'),
                      subtitle: const Text(
                        'Fica só neste celular, por 1 dia. Desligar apaga.',
                      ),
                      value: prefs.clipboard,
                      onChanged: (v) => _set('clipboard', v),
                    ),
                    if (prefs.clipboard)
                      ListTile(
                        leading: Icon(
                          Icons.delete_sweep_rounded,
                          color: AppColors.purple,
                        ),
                        title: const Text('Limpar o histórico'),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await KeyboardBridge.clearClipboard();
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Histórico apagado.')),
                          );
                        },
                      ),
                  ],
                ),
                const _Note(
                  'Senhas marcadas pelos apps, ou que parecem senha, não são '
                  'guardadas.',
                ),
                const _Section('Ditado'),
                _Card(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        Icons.mic_rounded,
                        color: AppColors.purple,
                      ),
                      title: const Text('Pontuação automática'),
                      subtitle: const Text(
                        'Põe vírgula, ponto e interrogação quando o '
                        'reconhecedor não põe.',
                      ),
                      value: prefs.autoPunctuation,
                      onChanged: (v) => _set('autoPunctuation', v),
                    ),
                  ],
                ),
                const _Note(
                  'Você também pode falar "vírgula", "ponto final", '
                  '"interrogação", "nova linha" e "novo parágrafo". A voz é '
                  'entendida pelo reconhecedor do celular (em geral, o do '
                  'Google), que pode usar a internet.',
                ),
                const _Section('GIFs'),
                _Card(
                  children: [
                    ListTile(
                      leading: Icon(
                        prefs.gifsReady
                            ? Icons.check_circle_rounded
                            : Icons.gif_box_rounded,
                        color: prefs.gifsReady
                            ? AppColors.green
                            : AppColors.purple,
                      ),
                      title: const Text('Busca de GIFs'),
                      subtitle: Text(
                        prefs.gifsReady
                            ? 'Pronta. Powered by GIPHY.'
                            : 'Falta a chave grátis do GIPHY.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _editGiphyKey,
                    ),
                  ],
                ),
                const _Note(
                  'Na aba de GIFs, só o texto da busca é enviado ao GIPHY. O '
                  'que você digita nos apps não sai do celular.',
                ),
                const _Section('Sistema'),
                _Card(
                  children: [
                    ListTile(
                      leading: Icon(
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
      (enabled: false, selected: _, spellChecker: _) => (
        'Ativar o teclado',
        'Ligue "Safereen Zone" na lista de teclados.',
        Icons.keyboard_rounded,
        AppColors.purple,
      ),
      (enabled: true, selected: false, spellChecker: _) => (
        'Usar este teclado',
        'Toque e escolha "Safereen Zone".',
        Icons.keyboard_alt_outlined,
        AppColors.purple,
      ),
      (enabled: true, selected: true, spellChecker: _) => (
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
      side: BorderSide(color: AppColors.sand),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}
