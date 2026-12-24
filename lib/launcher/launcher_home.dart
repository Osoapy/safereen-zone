import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/local_store.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'launcher_bridge.dart';
import 'launcher_clock_picker.dart';
import 'launcher_favorites.dart';
import 'launcher_config.dart';
import 'launcher_drawer.dart';
import 'launcher_settings_page.dart';
import 'launcher_widgets.dart';
import '../widgets/notice.dart';

/// App do launcher (ponto de entrada `launcherMain`, sem Firebase).
class LauncherApp extends StatelessWidget {
  const LauncherApp({super.key});

  @override
  Widget build(BuildContext context) => ThemedApp(
    builder: (context, theme) => MaterialApp(
      title: 'Safereen Launcher',
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: theme,
      home: const LauncherHome(),
    ),
  );
}

class LauncherHome extends StatefulWidget {
  const LauncherHome({super.key});

  @override
  State<LauncherHome> createState() => _LauncherHomeState();
}

class _LauncherHomeState extends State<LauncherHome>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  LauncherConfig _config = LauncherConfig();
  List<AppEntry> _apps = const [];
  late final AnimationController _drawer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  StreamSubscription<String>? _events;
  Timer? _tick;
  DateTime _now = DateTime.now();
  ({int level, bool charging})? _battery;

  double _dragDy = 0;
  bool _dragFromEdge = false;
  DateTime? _downAt;
  Offset? _downPos;
  DateTime? _lastTapAt;
  Offset? _lastTapPos;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _drawer.addStatusListener(_onDrawerStatus);
    _events = LauncherBridge.events.listen(_onEvent);
    _loadConfig();
    _loadApps();
    _refreshInfo();
    _scheduleTick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    _tick?.cancel();
    _drawer.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _now = DateTime.now();
      _scheduleTick();
      _refreshInfo();
      // A opção pode ter mudado no app, que roda separado do launcher.
      LocalStore.load().then((_) => AppMotion.load());
      setState(() {});
    } else if (state == AppLifecycleState.paused) {
      _tick?.cancel();
    }
  }

  void _onEvent(String event) {
    switch (event) {
      case 'configChanged':
        _loadConfig();
      case 'appsChanged':
        _loadApps();
      case 'home':
        // Botão de início: fecha tudo e volta à tela inicial.
        Navigator.of(context).popUntil((route) => route.isFirst);
        _closeDrawer(animate: _drawer.value > 0);
    }
  }

  Future<void> _loadConfig() async {
    try {
      final config = await LauncherBridge.loadConfig();
      if (!mounted) return;
      if (config.iconKey != _config.iconKey) LauncherBridge.clearIcons();
      setState(() => _config = config);
      _applySystemUi();
      _scheduleTick();
    } catch (_) {
      // Mantém a configuração atual.
    }
  }

  Future<void> _loadApps() async {
    try {
      final apps = await LauncherBridge.apps();
      if (mounted) setState(() => _apps = apps);
    } catch (_) {
      // Tenta de novo no próximo aviso de mudança.
    }
  }

  Future<void> _refreshInfo() async {
    try {
      final battery = await LauncherBridge.battery();
      if (mounted) setState(() => _battery = battery);
    } catch (_) {
      // Informação extra: sem ela o relógio continua.
    }
  }

  void _scheduleTick() {
    _tick?.cancel();
    final perSecond = _config.clockSeconds && _config.clockStyle != 'none';
    final now = DateTime.now();
    final wait = perSecond
        ? Duration(milliseconds: 1000 - now.millisecond)
        : Duration(seconds: 60 - now.second, milliseconds: -now.millisecond);
    _tick = Timer(wait, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      if (_now.second == 0 || !perSecond) _refreshInfo();
      _scheduleTick();
    });
  }

  void _applySystemUi() {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: _config.hideStatusBar
          ? const [SystemUiOverlay.bottom]
          : SystemUiOverlay.values,
    );
  }

  Future<void> _update(void Function(LauncherConfig config) change) async {
    setState(() => change(_config));
    await LauncherBridge.saveConfig(_config);
  }

  // Gaveta

  void _onDrawerStatus(AnimationStatus status) {
    // animateTo termina sempre em "completed", inclusive ao fechar (valor 0).
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    if (_drawer.value >= 1) {
      if (_config.autoKeyboard && !_searchFocus.hasFocus) {
        _searchFocus.requestFocus();
      }
    } else if (_drawer.value <= 0) {
      _search.clear();
      _searchFocus.unfocus();
    }
  }

  void _openDrawer({bool focus = false}) {
    if (focus) _searchFocus.requestFocus();
    _drawer.animateTo(1, curve: Curves.easeOutCubic);
  }

  void _closeDrawer({bool animate = true}) {
    _searchFocus.unfocus();
    if (animate) {
      _drawer.animateTo(0, curve: Curves.easeOutCubic);
    } else {
      _drawer.value = 0;
    }
  }

  Future<void> _launch(AppEntry app, Rect from) async {
    HapticFeedback.lightImpact();
    final ok = await LauncherBridge.launch(
      app,
      from: from == Rect.zero ? null : from,
    );
    if (!ok) {
      _notice('Não foi possível abrir ${app.label}.');
      return;
    }
    _config.usage[app.key] = (_config.usage[app.key] ?? 0) + 1;
    unawaited(LauncherBridge.saveConfig(_config));
    // Ao voltar para a tela inicial, a gaveta já está fechada.
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _closeDrawer(animate: false);
    });
  }

  AppEntry? _appByKey(String? key) {
    if (key == null) return null;
    for (final app in _apps) {
      if (app.key == key) return app;
    }
    return null;
  }

  Future<void> _openKey(String? key) async {
    final app = _appByKey(key);
    if (app != null) await _launch(app, Rect.zero);
  }

  void _notice(String text) {
    if (mounted) showNotice(context, text);
  }

  Future<void> _openSettings() async {
    HapticFeedback.mediumImpact();
    _closeDrawer(animate: false);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LauncherSettingsPage(insideLauncher: true),
      ),
    );
    _applySystemUi();
  }

  // Gestos da tela inicial

  void _onSwipeDown() {
    switch (_config.swipeDown) {
      case 'notifications':
        LauncherBridge.expandNotifications();
      case 'search':
        _openDrawer(focus: true);
    }
  }

  Future<void> _onDoubleTap() async {
    switch (_config.doubleTap) {
      case 'lock':
        if (!await LauncherBridge.lockScreen()) {
          _notice(
            'Para bloquear com toque duplo, ative "Safereen Launcher: bloquear tela" em Acessibilidade.',
          );
        }
      case 'app':
        await _openKey(_config.doubleTapApp);
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _downAt = DateTime.now();
    _downPos = event.position;
  }

  void _onPointerUp(PointerUpEvent event) {
    if (_config.doubleTap == 'none' || _downAt == null || _downPos == null) {
      return;
    }
    final now = DateTime.now();
    final isTap =
        now.difference(_downAt!) < const Duration(milliseconds: 250) &&
        (event.position - _downPos!).distance < 20;
    if (!isTap) return;
    if (_lastTapAt != null &&
        now.difference(_lastTapAt!) < const Duration(milliseconds: 320) &&
        (event.position - _lastTapPos!).distance < 60) {
      _lastTapAt = null;
      _onDoubleTap();
    } else {
      _lastTapAt = now;
      _lastTapPos = event.position;
    }
  }

  Future<void> _pickClock() async {
    final variant = await showClockPicker(
      context,
      config: _config,
      now: _now,
      onMore: _openSettings,
    );
    if (variant == null || !mounted) return;
    await _update(variant.apply);
    _now = DateTime.now();
    _scheduleTick();
  }

  Future<void> _onClockTap() async {
    switch (_config.clockTap) {
      case 'alarms':
        if (!await LauncherBridge.openAlarms()) {
          _notice('Nenhum app de alarme.');
        }
      case 'app':
        await _openKey(_config.clockApp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final lightText = Color(_config.textColor).computeLuminance() > .5;
    final overlay = lightText
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    // Montadas aqui, e não a cada quadro da gaveta: a animação só move e
    // esmaece o que já está desenhado.
    final home = RepaintBoundary(child: _home(height));
    final drawer = RepaintBoundary(
      child: LauncherDrawer(
        config: _config,
        apps: _apps,
        search: _search,
        searchFocus: _searchFocus,
        onClose: _closeDrawer,
        onLaunch: _launch,
        onAppMenu: (app) =>
            showAppActions(context, app: app, config: _config, update: _update),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (_drawer.value == 0) return;
          // Voltar: primeiro limpa a busca, depois fecha a gaveta.
          if (_search.text.isNotEmpty) {
            _search.clear();
          } else {
            _closeDrawer();
          }
        },
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: AnimatedBuilder(
            animation: _drawer,
            builder: (context, _) {
              final t = _drawer.value;
              return Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: _config.background == 'color'
                        ? Color(_config.backgroundColor)
                        : Colors.black.withValues(alpha: _config.dim),
                  ),
                  ColoredBox(
                    color: Colors.black.withValues(
                      alpha: t * _config.drawerDim,
                    ),
                  ),
                  Offstage(
                    offstage: t >= 1,
                    child: Opacity(
                      opacity: (1 - t * 1.6).clamp(0, 1),
                      child: Transform.translate(
                        offset: Offset(0, -t * 60),
                        child: home,
                      ),
                    ),
                  ),
                  // Sempre na árvore: o teclado pode abrir junto com a animação.
                  IgnorePointer(
                    ignoring: t < .98,
                    child: Opacity(
                      opacity: t.clamp(0, 1),
                      child: Transform.translate(
                        offset: Offset(0, (1 - t) * height * .2),
                        child: drawer,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _home(double height) {
    final favorites = [for (final key in _config.favorites) ?_appByKey(key)];
    final cross = switch (_config.align) {
      'center' => CrossAxisAlignment.center,
      'right' => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.start,
    };
    final favoritesColumn = favorites.isEmpty
        ? Text(
            _apps.isEmpty
                ? ''
                : 'Deslize para cima para ver os apps.\nToque e segure um app para favoritar.',
            textAlign: switch (_config.align) {
              'center' => TextAlign.center,
              'right' => TextAlign.right,
              _ => TextAlign.left,
            },
            style: launcherText(_config, size: 16, opacity: .75),
          )
        : FavoritesColumn(
            apps: favorites,
            spacing: _config.favSpacing,
            crossAxisAlignment: cross,
            itemBuilder: (app) => AppRow(
              app: app,
              config: _config,
              fontSize: _config.favFontSize,
              weight: launcherWeight(_config.favWeight),
              showIcon: _config.favIcons,
              onTap: (rect) => _launch(app, rect),
            ),
            onReorder: (keys) => _update((c) {
              // Mantém no fim os favoritos de apps que não estão instalados.
              final missing = [
                for (final k in c.favorites)
                  if (!keys.contains(k)) k,
              ];
              c.favorites = [...keys, ...missing];
            }),
            onActions: (app) => showAppActions(
              context,
              app: app,
              config: _config,
              update: _update,
            ),
          );
    final favoritesArea = Expanded(
      child: Align(
        alignment: Alignment(
          switch (_config.align) {
            'center' => 0,
            'right' => 1,
            _ => -1,
          },
          switch (_config.favPosition) {
            'top' => -1,
            'bottom' => 1,
            _ => 0,
          },
        ),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: favoritesColumn,
        ),
      ),
    );

    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: _openSettings,
        onVerticalDragStart: (details) {
          _dragDy = 0;
          final media = MediaQuery.of(context);
          final edge = media.systemGestureInsets.bottom.clamp(24.0, 64.0) + 16;
          _dragFromEdge = details.globalPosition.dy > media.size.height - edge;
        },
        onVerticalDragUpdate: (details) {
          // Começou na borda de baixo: é o gesto do sistema (início/recentes).
          if (_dragFromEdge) return;
          _dragDy += details.delta.dy;
          if (_dragDy < 0 || _drawer.value > 0) {
            _drawer.value = (-_dragDy / (height * .45)).clamp(0, 1);
          }
        },
        onVerticalDragEnd: (details) {
          if (_dragFromEdge) return;
          final velocity = details.primaryVelocity ?? 0;
          if (_drawer.value > 0) {
            if (velocity < -350 || _drawer.value > .3) {
              _openDrawer();
            } else {
              _closeDrawer();
            }
          } else if (_dragDy > 50 || velocity > 500) {
            _onSwipeDown();
          }
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -500) _openKey(_config.swipeLeftApp);
          if (velocity > 500) _openKey(_config.swipeRightApp);
        },
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
            child: Column(
              crossAxisAlignment: cross,
              children: [
                LauncherClock(
                  config: _config,
                  now: _now,
                  battery: _battery,
                  onClockTap: _config.clockTap == 'none' ? null : _onClockTap,
                  onClockLongPress: _pickClock,
                  onDateTap: _config.dateTap == 'calendar'
                      ? LauncherBridge.openCalendar
                      : null,
                ),
                SizedBox(height: _config.favPosition == 'top' ? 36 : 12),
                favoritesArea,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
