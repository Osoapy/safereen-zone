import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_colors.dart';
import '../widgets/bank_mode_tile.dart';
import 'launcher_bridge.dart';
import 'launcher_config.dart';
import 'launcher_widgets.dart';

/// Ativação e personalização do Safereen Launcher. Abre pelo app (card
/// "Launcher") ou segurando o dedo na tela inicial.
class LauncherSettingsPage extends StatefulWidget {
  const LauncherSettingsPage({super.key, this.insideLauncher = false});

  final bool insideLauncher;

  @override
  State<LauncherSettingsPage> createState() => _LauncherSettingsPageState();
}

class _LauncherSettingsPageState extends State<LauncherSettingsPage>
    with WidgetsBindingObserver {
  LauncherConfig? _config;
  LauncherStatus? _status;
  RootCheck? _root;
  bool _checkingRoot = false;
  List<AppEntry> _apps = const [];
  List<({String package, String label})> _packs = const [];
  bool _busy = false;

  static const _colors = [
    0xFFFFFFFF,
    0xFFFAF3E3,
    0xFFFDB34B,
    0xFFFA7B32,
    0xFFE57373,
    0xFF81C784,
    0xFF64B5F6,
    0xFFB39DDB,
    0xFF9E9E9E,
    0xFF31313D,
    0xFF000000,
  ];

  static const _backgrounds = [
    0xFF101014,
    0xFF000000,
    0xFF1B1F2A,
    0xFF2B1D33,
    0xFF1E2B22,
    0xFF31313D,
    0xFFFAF3E3,
    0xFFFFFFFF,
  ];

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
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _load() async {
    final config = await LauncherBridge.loadConfig();
    if (mounted) setState(() => _config = config);
    _refreshStatus();
    try {
      final apps = await LauncherBridge.apps();
      final packs = await LauncherBridge.iconPacks();
      if (mounted) {
        setState(() {
          _apps = apps;
          _packs = packs;
        });
      }
    } catch (_) {
      // Sem lista de apps os seletores ficam vazios.
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final status = await LauncherBridge.status();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Mantém o último estado.
    }
  }

  /// Muda na tela agora; [save] = false para sliders (salva ao soltar).
  void _set(void Function(LauncherConfig c) change, {bool save = true}) {
    final config = _config;
    if (config == null) return;
    setState(() => change(config));
    if (save) unawaited(LauncherBridge.saveConfig(config));
  }

  Future<void> _replace(LauncherConfig config) async {
    setState(() => _config = config);
    LauncherBridge.clearIcons();
    await LauncherBridge.saveConfig(config);
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _appName(String? key) {
    if (key == null) return 'Nenhum';
    for (final app in _apps) {
      if (app.key == key) return _config!.labelFor(app.key, app.label);
    }
    return 'App não encontrado';
  }

  Future<String?> _pickAppKey(String title) async {
    final app = await pickApp(context, _apps, _config!, title: title);
    return app?.key;
  }

  Future<void> _setWallpaper(String target) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      await LauncherBridge.setWallpaper(file.path, target);
      _snack(switch (target) {
        'home' => 'Papel de parede da tela inicial trocado.',
        'lock' => 'Papel de parede da tela de bloqueio trocado.',
        _ => 'Papel de parede trocado nas duas telas.',
      });
    } catch (error) {
      _snack('Não foi possível trocar o papel de parede: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Safereen Launcher'),
        backgroundColor: Colors.transparent,
        actions: [
          if (!widget.insideLauncher && (_status?.enabled ?? false))
            IconButton(
              tooltip: 'Abrir o launcher',
              onPressed: LauncherBridge.openLauncher,
              icon: const Icon(Icons.home_rounded),
            ),
        ],
      ),
      body: config == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 48),
                      children: [
                        _Preview(config: config, apps: _apps),
                        const SizedBox(height: 20),
                        ..._activation(),
                        ..._xiaomi(),
                        ..._presets(config),
                        ..._homeSection(config),
                        ..._clockSection(config),
                        ..._textSection(config),
                        ..._backgroundSection(config),
                        ..._iconSection(config),
                        ..._drawerSection(config),
                        ..._gestureSection(config),
                        ..._appsSection(config),
                        ..._backupSection(config),
                      ],
                    ),
                  ),
                ),
                if (_busy)
                  const Positioned.fill(
                    child: ColoredBox(
                      color: Color(0x33000000),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
              ],
            ),
    );
  }

  // Ativação

  List<Widget> _activation() {
    final status = _status;
    if (status == null) return const [];
    return [
      const _Title('Ativação'),
      _SwitchTile(
        icon: Icons.power_settings_new_rounded,
        title: 'Usar como tela inicial',
        subtitle: 'Mostra o Safereen Launcher na lista de telas iniciais.',
        value: status.enabled,
        onChanged: (value) async {
          await LauncherBridge.setEnabled(value);
          if (!value) {
            await LauncherBridge.setOwnGestures(false);
            if (status.isDefault) {
              _snack('Escolha a tela inicial da Xiaomi de novo, se pedir.');
              await LauncherBridge.openHomeSettings();
            }
          }
          await _refreshStatus();
        },
      ),
      if (status.enabled)
        _Tile(
          icon: status.isDefault
              ? Icons.check_circle_rounded
              : Icons.home_work_rounded,
          iconColor: status.isDefault ? AppColors.green : AppColors.purple,
          title: status.isDefault
              ? 'É a tela inicial padrão'
              : 'Definir como tela inicial padrão',
          subtitle: status.isDefault
              ? 'Toque para trocar de tela inicial.'
              : 'Escolha "Safereen Launcher" e "Sempre".',
          onTap: () async {
            final ok = status.isDefault
                ? await LauncherBridge.openHomeSettings()
                : await LauncherBridge.requestDefault();
            if (!ok) {
              _snack('Abra Configurações › Apps › Apps padrão › Tela inicial.');
            }
          },
        ),
      if (status.enabled) ..._ownGestures(status),
      const _Title('Banco'),
      _Card(children: [BankModeTile(onChanged: _refreshStatus)]),
    ];
  }

  List<Widget> _ownGestures(LauncherStatus status) {
    final grant =
        'adb shell pm grant ${status.package} android.permission.WRITE_SECURE_SETTINGS';
    final on = status.ownGestures;
    return [
      const _Title('Gestos do Safereen'),
      _Card(
        children: [
          const Text(
            'Gestos de navegação feitos pelo próprio Safereen, sem root: '
            'deslize de baixo para cima para ir ao início, deslize e segure '
            'para os recentes e deslize de uma borda lateral para dentro para '
            'voltar.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          _SwitchTile(
            icon: Icons.swipe_up_rounded,
            title: 'Usar os gestos do Safereen',
            subtitle: on && !status.lockService
                ? 'Falta ligar o serviço de acessibilidade (abaixo).'
                : 'Substitui os gestos do sistema.',
            value: on,
            onChanged: (value) async {
              await LauncherBridge.setOwnGestures(value);
              await _refreshStatus();
            },
          ),
          if (on) ...[
            _SwitchTile(
              icon: Icons.horizontal_rule_rounded,
              title: 'Mostrar a barrinha',
              subtitle: 'Linha branca na borda de baixo, como no sistema.',
              value: status.ownGesturesPill,
              onChanged: (value) async {
                await LauncherBridge.setOwnGestures(true, pill: value);
                await _refreshStatus();
              },
            ),
            _Tile(
              icon: status.lockService
                  ? Icons.check_circle_rounded
                  : Icons.accessibility_new_rounded,
              iconColor: status.lockService
                  ? AppColors.green
                  : AppColors.purple,
              title: status.lockService
                  ? 'Serviço de acessibilidade ligado'
                  : 'Ligar o serviço de acessibilidade',
              subtitle: status.lockService
                  ? 'É ele que faz os gestos.'
                  : 'Acessibilidade › Apps baixados › Safereen Launcher. Se '
                        'estiver cinza: Informações do app › ⋮ › Permitir '
                        'configurações restritas.',
              onTap: LauncherBridge.openAccessibilitySettings,
            ),
            if (status.xiaomi && !status.canWriteSecure) ...[
              const SizedBox(height: 8),
              const Text(
                'Para esconder os 3 botões do sistema, dê esta permissão uma '
                'vez pelo computador (Depuração USB ligada):',
              ),
              const SizedBox(height: 8),
              _Command(text: grant, onCopied: () => _snack('Comando copiado.')),
            ] else if (status.xiaomi)
              _Tile(
                icon: status.buttonsHidden
                    ? Icons.check_circle_rounded
                    : Icons.smart_button_rounded,
                iconColor: status.buttonsHidden
                    ? AppColors.green
                    : AppColors.muted,
                title: status.buttonsHidden
                    ? 'Botões do sistema escondidos'
                    : 'Os botões do sistema voltam quando os gestos param',
                subtitle: 'Se o serviço for desligado, os 3 botões voltam.',
                onTap: _refreshStatus,
              ),
          ],
        ],
      ),
    ];
  }

  List<Widget> _xiaomi() {
    final status = _status;
    if (status == null || !status.xiaomi || status.ownGestures) {
      return const [];
    }
    final root = _root;
    final grant =
        'adb shell pm grant ${status.package} android.permission.WRITE_SECURE_SETTINGS';
    const direct = 'adb shell settings put global force_fsg_nav_bar 1';
    // No HyperOS, ligar a chave sem o módulo deixa a barra de gestos morta.
    final canToggle =
        status.canWriteSecure && (!status.hyperOs || (root?.ready ?? false));
    return [
      const _Title('Gestos no Xiaomi / Redmi'),
      _Card(
        children: [
          Text(
            status.gesturesForced
                ? 'Gestos de tela cheia ligados.'
                : 'O ${status.osVersion ?? 'MIUI/HyperOS'} troca os gestos pelos 3 botões quando outro launcher vira o padrão.',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            status.hyperOs
                ? 'No HyperOS os gestos são feitos pelo launcher da Xiaomi, que '
                      'desliga quando não é o padrão. Sem root, a barra até aparece, '
                      'mas não responde. Com root + LSPosed, o módulo HyperLauncher '
                      'libera os gestos para o Safereen.'
                : 'O Android exige uma permissão que só pode ser dada pelo '
                      'computador (ADB) ou com root. Depois disso, este botão '
                      'mantém os gestos ligados.',
            style: const TextStyle(color: AppColors.muted),
          ),
          if (status.hyperOs) ...[
            const SizedBox(height: 12),
            ..._rootSteps(status, root),
          ],
          const SizedBox(height: 12),
          if (canToggle)
            _SwitchTile(
              icon: Icons.swipe_up_rounded,
              title: 'Gestos com este launcher',
              subtitle: status.wantGestures && !status.gesturesForced
                  ? 'O sistema desligou os gestos; o launcher religa ao voltar para a tela inicial.'
                  : 'Fica salvo: se o sistema desligar, o launcher religa.',
              value: status.wantGestures,
              onChanged: (value) async {
                if (!await LauncherBridge.setForceGestures(value)) {
                  _snack('O sistema recusou a mudança.');
                }
                await _refreshStatus();
              },
            )
          else if (!status.hyperOs) ...[
            const Text(
              '1. No celular: Configurações › Sobre o telefone › toque 7 vezes em '
              '"Versão do MIUI/OS" › Configurações adicionais › Opções do '
              'desenvolvedor › ligue "Depuração USB" (e, no Xiaomi, também '
              '"Depuração USB (Configurações de segurança)").\n'
              '2. Ligue o cabo no PC e rode:',
            ),
            const SizedBox(height: 8),
            _Command(text: grant, onCopied: () => _snack('Comando copiado.')),
            const SizedBox(height: 8),
            const Text(
              '3. Volte aqui e ligue "Gestos com este launcher". '
              'Ou rode só este comando, que liga os gestos direto:',
            ),
            const SizedBox(height: 8),
            _Command(text: direct, onCopied: () => _snack('Comando copiado.')),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: LauncherBridge.openSettings,
            icon: const Icon(Icons.settings_rounded),
            label: const Text('Abrir configurações do Android'),
          ),
        ],
      ),
    ];
  }

  static const _hyperLauncherUrl =
      'https://github.com/drake-lol/HyperLauncher/releases';

  List<Widget> _rootSteps(LauncherStatus status, RootCheck? root) {
    Widget step(bool? ok, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok == null
                ? Icons.radio_button_unchecked_rounded
                : ok
                ? Icons.check_circle_rounded
                : Icons.cancel_rounded,
            size: 20,
            color: ok == null
                ? AppColors.muted
                : ok
                ? Colors.green
                : Colors.redAccent,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );

    return [
      const Text('Com root', style: TextStyle(fontWeight: FontWeight.w700)),
      step(
        root?.granted ?? (status.suPresent ? null : false),
        'Root (Magisk, KernelSU ou APatch) liberado para o Safereen',
      ),
      step(root?.lsposed, 'LSPosed instalado (módulo Zygisk/KernelSU)'),
      step(
        root?.hyperLauncher,
        'Módulo HyperLauncher instalado e ativo no LSPosed, com '
        '"Launcher do sistema" e "Safereen Zone" marcados no escopo',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          FilledButton.tonalIcon(
            onPressed: _checkingRoot ? null : _checkRoot,
            icon: _checkingRoot
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_user_rounded),
            label: const Text('Verificar root'),
          ),
          if (root != null && root.granted && !root.hyperLauncher)
            OutlinedButton.icon(
              onPressed: () => LauncherBridge.openUrl(_hyperLauncherUrl),
              icon: const Icon(Icons.download_rounded),
              label: const Text('Baixar HyperLauncher'),
            ),
          if (root?.ready ?? false)
            FilledButton.icon(
              onPressed: () async {
                final ok = await LauncherBridge.rootApplyGestures();
                _snack(
                  ok
                      ? 'Gestos ligados. Se não responderem, reinicie o celular.'
                      : 'O root recusou o comando.',
                );
                await _refreshStatus();
              },
              icon: const Icon(Icons.swipe_up_rounded),
              label: const Text('Ligar gestos'),
            ),
        ],
      ),
      if (!status.suPresent && root == null)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Este celular não tem root. Sem ele, mantenha os 3 botões ou use '
            'a tela inicial da Xiaomi.',
            style: TextStyle(color: AppColors.muted),
          ),
        ),
    ];
  }

  Future<void> _checkRoot() async {
    setState(() => _checkingRoot = true);
    final result = await LauncherBridge.rootCheck();
    if (!mounted) return;
    setState(() {
      _root = result;
      _checkingRoot = false;
    });
    if (!result.granted) _snack('Root não liberado (ou não existe).');
  }

  // Personalização

  List<Widget> _presets(LauncherConfig c) => [
    const _Title('Estilos prontos'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (id, label) in const [
          ('classic', 'Clássico'),
          ('minimal', 'Minimalista'),
          ('centered', 'Centralizado'),
          ('grid', 'Grade'),
          ('mono', 'Monocromático'),
        ])
          ActionChip(
            label: Text(label),
            onPressed: () => _replace(c.withPreset(id)),
          ),
      ],
    ),
    const SizedBox(height: 6),
    const Text(
      'Os estilos mantêm seus favoritos, nomes, apps ocultos e gestos.',
      style: TextStyle(color: AppColors.muted),
    ),
  ];

  List<Widget> _homeSection(LauncherConfig c) => [
    const _Title('Tela inicial'),
    _Tile(
      icon: Icons.star_rounded,
      title: 'Favoritos (${c.favorites.length})',
      subtitle: 'Adicionar, tirar, renomear e reordenar.',
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _FavoritesPage(config: c, apps: _apps),
          ),
        );
        setState(() {});
      },
    ),
    _Choice(
      title: 'Alinhamento',
      value: c.align,
      options: const {
        'left': 'Esquerda',
        'center': 'Centro',
        'right': 'Direita',
      },
      onChanged: (v) => _set((c) => c.align = v),
    ),
    _Choice(
      title: 'Posição dos favoritos',
      value: c.favPosition,
      options: const {'top': 'Em cima', 'center': 'Meio', 'bottom': 'Embaixo'},
      onChanged: (v) => _set((c) => c.favPosition = v),
    ),
    _SwitchTile(
      icon: Icons.apps_rounded,
      title: 'Ícones nos favoritos',
      value: c.favIcons,
      onChanged: (v) => _set((c) => c.favIcons = v),
    ),
    _SliderTile(
      title: 'Tamanho do texto',
      value: c.favFontSize,
      min: 14,
      max: 36,
      onChanged: (v) => _set((c) => c.favFontSize = v, save: false),
      onEnd: () => _set((_) {}),
    ),
    _SliderTile(
      title: 'Espaço entre os favoritos',
      value: c.favSpacing,
      min: 0,
      max: 36,
      onChanged: (v) => _set((c) => c.favSpacing = v, save: false),
      onEnd: () => _set((_) {}),
    ),
    _Choice(
      title: 'Peso do texto',
      value: c.favWeight,
      options: const {'light': 'Fino', 'regular': 'Normal', 'bold': 'Negrito'},
      onChanged: (v) => _set((c) => c.favWeight = v),
    ),
  ];

  List<Widget> _clockSection(LauncherConfig c) => [
    const _Title('Relógio'),
    _Choice(
      title: 'Estilo',
      value: c.clockStyle,
      options: const {
        'digital': 'Digital',
        'stacked': 'Empilhado',
        'analog': 'Analógico',
        'none': 'Sem relógio',
      },
      onChanged: (v) => _set((c) => c.clockStyle = v),
    ),
    if (c.clockStyle != 'none') ...[
      _SliderTile(
        title: 'Tamanho',
        value: c.clockSize,
        min: 32,
        max: 120,
        onChanged: (v) => _set((c) => c.clockSize = v, save: false),
        onEnd: () => _set((_) {}),
      ),
      if (c.clockStyle != 'analog')
        _Choice(
          title: 'Peso',
          value: c.clockWeight,
          options: const {
            'thin': 'Extra fino',
            'light': 'Fino',
            'regular': 'Normal',
            'bold': 'Negrito',
          },
          onChanged: (v) => _set((c) => c.clockWeight = v),
        ),
      _SwitchTile(
        icon: Icons.schedule_rounded,
        title: 'Formato 24 horas',
        value: c.clock24h,
        onChanged: (v) => _set((c) => c.clock24h = v),
      ),
      _SwitchTile(
        icon: Icons.timer_outlined,
        title: 'Mostrar segundos',
        value: c.clockSeconds,
        onChanged: (v) => _set((c) => c.clockSeconds = v),
      ),
    ],
    _SwitchTile(
      icon: Icons.calendar_today_rounded,
      title: 'Mostrar data',
      value: c.showDate,
      onChanged: (v) => _set((c) => c.showDate = v),
    ),
    if (c.showDate)
      _Choice(
        title: 'Formato da data',
        value: c.dateFormat,
        options: const {
          'short': 'dom, 20 dez',
          'long': 'domingo, 20 de dezembro',
          'weekday': 'Só o dia da semana (domingo)',
          'dayMonth': 'Só dia e mês (20 de dezembro)',
          'dayMonthShort': 'Só dia e mês curto (20 dez)',
        },
        onChanged: (v) => _set((c) => c.dateFormat = v),
      ),
    _SwitchTile(
      icon: Icons.battery_5_bar_rounded,
      title: 'Bateria',
      value: c.showBattery,
      onChanged: (v) => _set((c) => c.showBattery = v),
    ),
  ];

  List<Widget> _textSection(LauncherConfig c) => [
    const _Title('Texto e cores'),
    _Choice(
      title: 'Fonte',
      value: c.font,
      options: const {
        'default': 'Padrão',
        'condensed': 'Condensada',
        'serif': 'Serifada',
        'mono': 'Monoespaçada',
        'app': 'Fredoka (do app)',
      },
      onChanged: (v) => _set((c) => c.font = v),
    ),
    _ColorRow(
      title: 'Cor do texto',
      colors: _colors,
      value: c.textColor,
      onChanged: (v) => _set((c) => c.textColor = v),
    ),
    _SwitchTile(
      icon: Icons.blur_on_rounded,
      title: 'Sombra no texto',
      subtitle: 'Ajuda a ler em papéis de parede claros.',
      value: c.textShadow,
      onChanged: (v) => _set((c) => c.textShadow = v),
    ),
    _SwitchTile(
      icon: Icons.text_fields_rounded,
      title: 'Tudo em maiúsculas',
      value: c.uppercase,
      onChanged: (v) => _set((c) => c.uppercase = v),
    ),
  ];

  List<Widget> _backgroundSection(LauncherConfig c) => [
    const _Title('Fundo e papel de parede'),
    _Choice(
      title: 'Fundo da tela inicial',
      value: c.background,
      options: const {'wallpaper': 'Papel de parede', 'color': 'Cor sólida'},
      onChanged: (v) => _set((c) => c.background = v),
    ),
    if (c.background == 'color')
      _ColorRow(
        title: 'Cor do fundo',
        colors: _backgrounds,
        value: c.backgroundColor,
        onChanged: (v) => _set((c) => c.backgroundColor = v),
      )
    else
      _SliderTile(
        title: 'Escurecer o papel de parede',
        value: c.dim,
        min: 0,
        max: .8,
        percent: true,
        onChanged: (v) => _set((c) => c.dim = v, save: false),
        onEnd: () => _set((_) {}),
      ),
    _SliderTile(
      title: 'Escurecer ao abrir a gaveta',
      value: c.drawerDim,
      min: 0,
      max: .95,
      percent: true,
      onChanged: (v) => _set((c) => c.drawerDim = v, save: false),
      onEnd: () => _set((_) {}),
    ),
    _SwitchTile(
      icon: Icons.fullscreen_rounded,
      title: 'Esconder a barra de status',
      value: c.hideStatusBar,
      onChanged: (v) => _set((c) => c.hideStatusBar = v),
    ),
    const SizedBox(height: 6),
    const Text(
      'Papel de parede do sistema: escolha uma imagem para cada tela.',
      style: TextStyle(color: AppColors.muted),
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          onPressed: _busy ? null : () => _setWallpaper('home'),
          icon: const Icon(Icons.home_rounded),
          label: const Text('Tela inicial'),
        ),
        FilledButton.tonalIcon(
          onPressed: _busy ? null : () => _setWallpaper('lock'),
          icon: const Icon(Icons.lock_rounded),
          label: const Text('Tela de bloqueio'),
        ),
        FilledButton.tonalIcon(
          onPressed: _busy ? null : () => _setWallpaper('both'),
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('As duas'),
        ),
      ],
    ),
    const SizedBox(height: 6),
    const Text(
      'O relógio e os atalhos da tela de bloqueio são do sistema (MIUI/HyperOS) '
      'e não podem ser trocados por nenhum launcher; o que muda por tela é o '
      'papel de parede.',
      style: TextStyle(color: AppColors.muted, fontSize: 13),
    ),
  ];

  List<Widget> _iconSection(LauncherConfig c) => [
    const _Title('Ícones'),
    _Tile(
      icon: Icons.palette_rounded,
      title: 'Pacote de ícones',
      subtitle: c.iconPack == null
          ? 'Ícones do sistema'
          : _packs
                    .where((p) => p.package == c.iconPack)
                    .map((p) => p.label)
                    .firstOrNull ??
                c.iconPack!,
      onTap: () async {
        final choice = await showModalBottomSheet<String>(
          context: context,
          backgroundColor: AppColors.cream,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  leading: const Icon(Icons.android_rounded),
                  title: const Text('Ícones do sistema'),
                  onTap: () => Navigator.pop(context, ''),
                ),
                for (final pack in _packs)
                  ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: Text(pack.label),
                    onTap: () => Navigator.pop(context, pack.package),
                  ),
                if (_packs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Nenhum pacote instalado. Pacotes de ícones da Play Store '
                      '(compatíveis com Nova/ADW) aparecem aqui.',
                    ),
                  ),
              ],
            ),
          ),
        );
        if (choice == null) return;
        LauncherBridge.clearIcons();
        _set((c) => c.iconPack = choice.isEmpty ? null : choice);
      },
    ),
    _Choice(
      title: 'Formato',
      value: c.iconShape,
      options: const {
        'system': 'Do sistema',
        'circle': 'Círculo',
        'squircle': 'Squircle',
        'rounded': 'Arredondado',
        'square': 'Quadrado',
      },
      onChanged: (v) => _set((c) => c.iconShape = v),
    ),
    _SliderTile(
      title: 'Tamanho dos ícones',
      value: c.iconSize,
      min: 24,
      max: 64,
      onChanged: (v) => _set((c) => c.iconSize = v, save: false),
      onEnd: () => _set((_) {}),
    ),
    _SwitchTile(
      icon: Icons.contrast_rounded,
      title: 'Ícones monocromáticos',
      subtitle:
          'Usa o ícone temático do Android 13+; os outros ficam em cinza.',
      value: c.iconMono,
      onChanged: (v) => _set((c) => c.iconMono = v),
    ),
    if (c.iconMono) ...[
      _ColorRow(
        title: 'Cor do desenho',
        colors: _colors,
        value: c.monoColor,
        onChanged: (v) => _set((c) => c.monoColor = v),
      ),
      _ColorRow(
        title: 'Cor do fundo do ícone',
        colors: _backgrounds,
        value: c.monoBackground,
        onChanged: (v) => _set((c) => c.monoBackground = v),
      ),
    ],
  ];

  List<Widget> _drawerSection(LauncherConfig c) => [
    const _Title('Gaveta de apps'),
    _Choice(
      title: 'Layout',
      value: c.drawerLayout,
      options: const {'list': 'Lista', 'grid': 'Grade'},
      onChanged: (v) => _set((c) => c.drawerLayout = v),
    ),
    if (c.drawerLayout == 'grid')
      _Choice(
        title: 'Colunas',
        value: '${c.gridColumns}',
        options: const {'3': '3', '4': '4', '5': '5', '6': '6'},
        onChanged: (v) => _set((c) => c.gridColumns = int.parse(v)),
      )
    else ...[
      _SwitchTile(
        icon: Icons.apps_rounded,
        title: 'Ícones na lista',
        value: c.drawerIcons,
        onChanged: (v) => _set((c) => c.drawerIcons = v),
      ),
      _SliderTile(
        title: 'Tamanho do texto',
        value: c.drawerFontSize,
        min: 14,
        max: 28,
        onChanged: (v) => _set((c) => c.drawerFontSize = v, save: false),
        onEnd: () => _set((_) {}),
      ),
    ],
    _Choice(
      title: 'Ordem',
      value: c.drawerSort,
      options: const {'az': 'A–Z', 'usage': 'Mais usados'},
      onChanged: (v) => _set((c) => c.drawerSort = v),
    ),
    _SwitchTile(
      icon: Icons.local_fire_department_rounded,
      title: 'Mais usados no topo',
      value: c.showFrequent,
      onChanged: (v) => _set((c) => c.showFrequent = v),
    ),
    _SwitchTile(
      icon: Icons.sort_by_alpha_rounded,
      title: 'Barra de letras A–Z',
      subtitle: 'Toque ou arraste para pular até a letra.',
      value: c.alphabetBar,
      onChanged: (v) => _set((c) => c.alphabetBar = v),
    ),
    if (c.alphabetBar)
      _Choice(
        title: 'Lado da barra',
        value: c.alphabetSide,
        options: const {'left': 'Esquerda', 'right': 'Direita'},
        onChanged: (v) => _set((c) => c.alphabetSide = v),
      ),
    _SwitchTile(
      icon: Icons.keyboard_rounded,
      title: 'Teclado ao deslizar para cima',
      subtitle: 'Abre a lista de apps já com o teclado na busca.',
      value: c.autoKeyboard,
      onChanged: (v) => _set((c) => c.autoKeyboard = v),
    ),
    _SwitchTile(
      icon: Icons.keyboard_return_rounded,
      title: 'Enter abre o primeiro resultado',
      value: c.enterOpensFirst,
      onChanged: (v) => _set((c) => c.enterOpensFirst = v),
    ),
    _SwitchTile(
      icon: Icons.visibility_off_rounded,
      title: 'Apps ocultos aparecem na busca',
      value: c.hiddenInSearch,
      onChanged: (v) => _set((c) => c.hiddenInSearch = v),
    ),
  ];

  List<Widget> _gestureSection(LauncherConfig c) => [
    const _Title('Gestos'),
    const Text(
      'Deslizar para cima sempre abre a gaveta. Segurar o dedo na tela '
      'abre estas configurações.',
      style: TextStyle(color: AppColors.muted),
    ),
    const SizedBox(height: 8),
    _Choice(
      title: 'Deslizar para baixo',
      value: c.swipeDown,
      options: const {
        'notifications': 'Notificações',
        'search': 'Busca',
        'none': 'Nada',
      },
      onChanged: (v) => _set((c) => c.swipeDown = v),
    ),
    _Choice(
      title: 'Toque duplo',
      value: c.doubleTap,
      options: const {
        'none': 'Nada',
        'lock': 'Bloquear tela',
        'app': 'Abrir app',
      },
      onChanged: (v) async {
        if (v == 'app' && c.doubleTapApp == null) {
          final key = await _pickAppKey('App do toque duplo');
          if (key == null) return;
          _set((c) => c.doubleTapApp = key, save: false);
        }
        _set((c) => c.doubleTap = v);
      },
    ),
    if (c.doubleTap == 'app')
      _Tile(
        icon: Icons.touch_app_rounded,
        title: 'App do toque duplo',
        subtitle: _appName(c.doubleTapApp),
        onTap: () async {
          final key = await _pickAppKey('App do toque duplo');
          if (key != null) _set((c) => c.doubleTapApp = key);
        },
      ),
    if (c.doubleTap == 'lock' && !(_status?.lockService ?? false))
      _Tile(
        icon: Icons.accessibility_new_rounded,
        iconColor: AppColors.orange,
        title: 'Ativar o bloqueio por toque duplo',
        subtitle:
            'Em Acessibilidade, ligue "Safereen Launcher: bloquear tela". '
            'Se estiver cinza: Informações do app › ⋮ › Permitir configurações restritas.',
        onTap: LauncherBridge.openAccessibilitySettings,
      ),
    _Tile(
      icon: Icons.swipe_left_rounded,
      title: 'Deslizar para a esquerda',
      subtitle: _appName(c.swipeLeftApp),
      onTap: () => _gestureApp(
        'Deslizar para a esquerda',
        c.swipeLeftApp,
        (c, key) => c.swipeLeftApp = key,
      ),
    ),
    _Tile(
      icon: Icons.swipe_right_rounded,
      title: 'Deslizar para a direita',
      subtitle: _appName(c.swipeRightApp),
      onTap: () => _gestureApp(
        'Deslizar para a direita',
        c.swipeRightApp,
        (c, key) => c.swipeRightApp = key,
      ),
    ),
    _Choice(
      title: 'Tocar no relógio',
      value: c.clockTap,
      options: const {'alarms': 'Alarmes', 'app': 'Abrir app', 'none': 'Nada'},
      onChanged: (v) async {
        if (v == 'app') {
          final key = await _pickAppKey('App do relógio');
          if (key == null) return;
          _set((c) => c.clockApp = key, save: false);
        }
        _set((c) => c.clockTap = v);
      },
    ),
    _Choice(
      title: 'Tocar na data',
      value: c.dateTap,
      options: const {'calendar': 'Agenda', 'none': 'Nada'},
      onChanged: (v) => _set((c) => c.dateTap = v),
    ),
  ];

  Future<void> _gestureApp(
    String title,
    String? current,
    void Function(LauncherConfig c, String? key) assign,
  ) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cream,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.apps_rounded),
              title: const Text('Escolher app'),
              onTap: () => Navigator.pop(context, 'pick'),
            ),
            if (current != null)
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: const Text('Nenhum'),
                onTap: () => Navigator.pop(context, 'none'),
              ),
          ],
        ),
      ),
    );
    if (choice == 'none') _set((c) => assign(c, null));
    if (choice == 'pick') {
      final key = await _pickAppKey(title);
      if (key != null) _set((c) => assign(c, key));
    }
  }

  List<Widget> _appsSection(LauncherConfig c) {
    final hidden = [
      for (final app in _apps)
        if (c.hidden.contains(app.key)) app,
    ];
    return [
      const _Title('Apps ocultos'),
      if (hidden.isEmpty)
        const Text(
          'Nenhum. Segure um app na gaveta › Ocultar da gaveta.',
          style: TextStyle(color: AppColors.muted),
        ),
      for (final app in hidden)
        _Tile(
          leading: AppIconView(app: app, config: c, size: 32),
          title: c.labelFor(app.key, app.label),
          subtitle: 'Toque para mostrar de novo',
          onTap: () => _set((c) => c.hidden.remove(app.key)),
        ),
    ];
  }

  List<Widget> _backupSection(LauncherConfig c) => [
    const _Title('Backup'),
    _Tile(
      icon: Icons.copy_rounded,
      title: 'Copiar configuração',
      subtitle: 'Guarde o texto para usar em outro celular.',
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: c.encode()));
        _snack('Configuração copiada.');
      },
    ),
    _Tile(
      icon: Icons.paste_rounded,
      title: 'Colar configuração',
      onTap: () async {
        final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
        if (text == null || !text.trim().startsWith('{')) {
          _snack('Copie antes uma configuração do launcher.');
          return;
        }
        await _replace(LauncherConfig.decode(text));
        _snack('Configuração aplicada.');
      },
    ),
    _Tile(
      icon: Icons.restart_alt_rounded,
      iconColor: Colors.redAccent,
      title: 'Voltar ao visual padrão',
      subtitle: 'Mantém favoritos, nomes e apps ocultos.',
      onTap: () => _replace(c.resetLook()),
    ),
  ];
}

/// Prévia ao vivo do relógio e dos primeiros favoritos.
class _Preview extends StatelessWidget {
  const _Preview({required this.config, required this.apps});

  final LauncherConfig config;
  final List<AppEntry> apps;

  @override
  Widget build(BuildContext context) {
    final favorites = [
      for (final key in config.favorites.take(3))
        for (final app in apps)
          if (app.key == key) app,
    ];
    final cross = switch (config.align) {
      'center' => CrossAxisAlignment.center,
      'right' => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.start,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 280,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: config.background == 'color'
              ? Color(config.backgroundColor)
              : null,
          gradient: config.background == 'color'
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF8A67A6), Color(0xFFFA7B32)],
                ),
        ),
        foregroundDecoration: config.background == 'color'
            ? null
            : BoxDecoration(color: Colors.black.withValues(alpha: config.dim)),
        child: IgnorePointer(
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: cross,
              children: [
                LauncherClock(
                  config: config,
                  now: DateTime.now(),
                  battery: (level: 76, charging: false),
                ),
                const SizedBox(height: 18),
                for (final app in favorites)
                  Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: config.favSpacing / 2,
                    ),
                    child: AppRow(
                      app: app,
                      config: config,
                      fontSize: config.favFontSize,
                      weight: launcherWeight(config.favWeight),
                      showIcon: config.favIcons,
                      onTap: (_) {},
                      onLongPress: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Favoritos: reordenar arrastando, tirar, renomear e adicionar.
class _FavoritesPage extends StatefulWidget {
  const _FavoritesPage({required this.config, required this.apps});

  final LauncherConfig config;
  final List<AppEntry> apps;

  @override
  State<_FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<_FavoritesPage> {
  LauncherConfig get c => widget.config;

  void _save() {
    setState(() {});
    unawaited(LauncherBridge.saveConfig(c));
  }

  AppEntry? _app(String key) {
    for (final app in widget.apps) {
      if (app.key == key) return app;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Favoritos'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () async {
        final app = await pickApp(
          context,
          widget.apps.where((a) => !c.favorites.contains(a.key)).toList(),
          c,
          title: 'Adicionar aos favoritos',
        );
        if (app == null) return;
        c.favorites.add(app.key);
        _save();
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('Adicionar'),
    ),
    body: c.favorites.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Nenhum favorito ainda.\nToque em Adicionar ou segure um app na gaveta.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 16),
              ),
            ),
          )
        : ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: c.favorites.length,
            onReorderItem: (from, to) {
              final key = c.favorites.removeAt(from);
              c.favorites.insert(to, key);
              _save();
            },
            itemBuilder: (context, index) {
              final key = c.favorites[index];
              final app = _app(key);
              return Padding(
                key: ValueKey(key),
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.softCream,
                  borderRadius: BorderRadius.circular(18),
                  child: ListTile(
                    leading: app == null
                        ? const Icon(Icons.help_outline_rounded)
                        : AppIconView(app: app, config: c, size: 36),
                    title: Text(
                      app == null
                          ? 'App desinstalado'
                          : c.labelFor(key, app.label),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (app != null)
                          IconButton(
                            tooltip: 'Renomear',
                            icon: const Icon(Icons.edit_rounded),
                            onPressed: () async {
                              final name = await askAppName(context, app, c);
                              if (name == null) return;
                              if (name.trim().isEmpty ||
                                  name.trim() == app.label) {
                                c.renamed.remove(key);
                              } else {
                                c.renamed[key] = name.trim();
                              }
                              _save();
                            },
                          ),
                        IconButton(
                          tooltip: 'Tirar dos favoritos',
                          icon: const Icon(
                            Icons.remove_circle_outline_rounded,
                            color: Colors.redAccent,
                          ),
                          onPressed: () {
                            c.favorites.remove(key);
                            _save();
                          },
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
  );
}

// Componentes no estilo das Configurações do app.

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.sand),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.sand),
        ),
        secondary: Icon(icon, color: AppColors.purple),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        value: value,
        onChanged: onChanged,
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.onTap,
    this.icon,
    this.leading,
    this.iconColor = AppColors.purple,
    this.subtitle,
  });

  final IconData? icon;
  final Widget? leading;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.sand),
        ),
        leading: leading ?? Icon(icon, color: iconColor),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in options.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: entry.key == value,
                selectedColor: AppColors.orange.withValues(alpha: .2),
                onSelected: (_) => onChanged(entry.key),
              ),
          ],
        ),
      ],
    ),
  );
}

class _SliderTile extends StatelessWidget {
  const _SliderTile({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onEnd,
    this.percent = false,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final bool percent;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(title, style: const TextStyle(color: AppColors.muted)),
        ),
        Expanded(
          flex: 3,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: (_) => onEnd(),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            percent ? '${(value * 100).round()}%' : value.round().toString(),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    ),
  );
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({
    required this.title,
    required this.colors,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final List<int> colors;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final color in colors)
              Semantics(
                button: true,
                selected: color == value,
                label: 'Cor ${color.toRadixString(16)}',
                child: GestureDetector(
                  onTap: () => onChanged(color),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color(color),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color == value
                            ? AppColors.orange
                            : AppColors.sand,
                        width: color == value ? 3 : 1.5,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _Command extends StatelessWidget {
  const _Command({required this.text, required this.onCopied});

  final String text;
  final VoidCallback onCopied;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.ink,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: text));
        onCopied();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'monospace',
                  fontSize: 13,
                ),
              ),
            ),
            const Icon(Icons.copy_rounded, color: Colors.white70, size: 20),
          ],
        ),
      ),
    ),
  );
}
