import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../bismuto/bismuto.dart';
import '../bismuto/bismuto_page.dart';
import '../calls/call_filter.dart';
import '../calls/call_filter_page.dart';
import '../theme/app_colors.dart';
import '../widgets/brand_mark.dart';
import '../widgets/update_dialog.dart';
import '../widgets/upcoming_alarm_banner.dart';
import '../services/alarm_upcoming.dart';
import '../launcher/launcher_bridge.dart';
import '../launcher/launcher_settings_page.dart';
import '../keyboard/keyboard_settings_page.dart';
import '../widgets/bank_mode_tile.dart';
import '../flashcards/flashcard_repository.dart';
import '../flashcards/flashcards_page.dart';
import '../services/account_sync.dart';
import '../services/alarm_service.dart';
import '../services/focus_timer.dart';
import '../services/home_widgets.dart';
import '../services/system_bridge.dart';
import '../services/text_fold.dart';
import '../notes/note_editor.dart';
import '../notes/note_repository.dart';
import '../notes/notes_page.dart';
import '../widgets/global_search.dart';
import '../widgets/motion.dart';
import '../widgets/today_card.dart';
import '../services/master_account.dart';
import '../services/media_codec.dart';
import '../services/task_reminders.dart';
import '../services/user_preferences.dart';
import 'account_page.dart';
import 'counter_page.dart';
import 'focus_page.dart';
import 'journal_page.dart';
import 'tasks_page.dart';
import 'timers_page.dart';
import 'settings_page.dart';
import 'sudoku_page.dart';
import 'alarms_page.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  Uint8List? _avatarBytes;
  final _search = TextEditingController();
  String _query = '';
  late final AppLifecycleListener _lifecycle;
  DateTime _lastSync = DateTime.now();
  bool _syncing = false;

  /// Traz o que os colaboradores mudam nas notas.
  late final StreamSubscription<void> _sharedNotes;
  late final _preferences = UserPreferences.stream;

  /// Muda quando o resumo de hoje precisa ser conferido.
  int _todayTick = 0;

  DocumentReference<Map<String, dynamic>> get _account => FirebaseFirestore
      .instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid);

  @override
  void initState() {
    super.initState();
    _loadAvatar();
    _syncAlarms().whenComplete(FlashcardReminder.refresh);
    _settleFocus();
    HomeWidgets.sync(_account);
    _sharedNotes = NoteRepository(_account).shared.mirror();
    CallFilter.restore(_account).catchError(
      (Object error) => debugPrint('Falha ao restaurar o filtro: $error'),
    );
    LaunchBridge.listen(_onLaunch);
    Bismuto.listen(() {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const BismutoPage()),
      );
    });
    _lifecycle = AppLifecycleListener(
      onResume: _onResume,
      // Saiu do app: os widgets mostram o que acabou de mudar.
      onHide: () => _syncWidgets(),
    );
    if (kReleaseMode) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => UpdatePrompt.checkOnLaunch(context),
      );
    }
  }

  @override
  void dispose() {
    _sharedNotes.cancel();
    _lifecycle.dispose();
    LaunchBridge.stop();
    Bismuto.stop();
    _search.dispose();
    super.dispose();
  }

  void _syncWidgets() {
    if (FirebaseAuth.instance.currentUser == null) return;
    HomeWidgets.sync(_account, fromCache: true);
  }

  void _onResume() {
    if (FirebaseAuth.instance.currentUser == null) return;
    _settleFocus();
    _syncWidgets();
    _syncOnResume();
    setState(() => _todayTick++);
  }

  /// Conta a sessão de foco que terminou com o app fechado.
  Future<void> _settleFocus() async {
    try {
      await FocusTimer.settle(_account);
    } catch (error) {
      debugPrint('Falha ao contar a sessão de foco: $error');
    }
  }

  /// Aberto por um widget ou pelo "compartilhar" de outro app.
  Future<void> _onLaunch(Launch launch) async {
    if (!mounted) return;
    final repo = NoteRepository(_account);
    final Widget page;
    switch (launch.target) {
      case 'tasks':
        page = const TasksPage();
      case 'counters':
        page = const CounterPage();
      case 'new_note':
        page = NoteEditor(repo: repo, initialText: launch.text ?? '');
      case 'note':
        final note = launch.id == null ? null : await repo.read(launch.id!);
        page = note == null
            ? const NotesPage()
            : NoteEditor(repo: repo, note: note);
      default:
        page = const NotesPage();
    }
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  Future<void> _loadAvatar() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final profile = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final bytes = MediaCodec.decode(profile.data()?['avatar']);
    if (mounted) setState(() => _avatarBytes = bytes);
  }

  /// Deixa os alarmes, timers e lembretes deste aparelho iguais aos da conta.
  Future<void> _syncAlarms() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || kIsWeb || _syncing) return;
    _syncing = true;
    _lastSync = DateTime.now();
    final account = AccountSync(
      FirebaseFirestore.instance.collection('users').doc(user.uid),
    );
    try {
      await AlarmService.setMasterSound(MasterAccount.isMaster(user));
      // Antes de reagendar: registra os alarmes pulados pela notificação.
      await AlarmUpcoming.reconcile();
      // Lido antes da conta: um alarme criado durante a sincronização não
      // pode parecer sobra e ser cancelado.
      final scheduled = await AlarmService.scheduledIds();
      final alarms = await account.alarms(DateTime.now());
      final expected = alarms.expected;
      if (expected != null) {
        await AlarmService.cancelStale(
          scheduled: scheduled,
          expected: expected,
        );
      }
      if (!_sameUser(user)) return;
      if (alarms.data.any((alarm) => alarm['enabled'] == true)) {
        await AlarmService.ensureNotifications();
      }
      await AlarmService.syncAll(alarms.data);
    } catch (error) {
      // Sem rede: os alarmes já agendados continuam valendo.
      debugPrint('Falha ao sincronizar os alarmes: $error');
    } finally {
      _syncing = false;
    }
    try {
      final scheduled = await TaskReminders.scheduledIds();
      final reminders = await account.reminders();
      final expected = reminders.expected;
      if (expected != null) {
        await TaskReminders.cancelStale(
          scheduled: scheduled,
          expected: expected,
        );
      }
      if (!_sameUser(user)) return;
      await TaskReminders.syncAll(reminders.data);
    } catch (error) {
      debugPrint('Falha ao sincronizar os lembretes: $error');
    }
  }

  /// Saiu da conta no meio da sincronização? Então não agenda mais nada.
  bool _sameUser(User user) =>
      FirebaseAuth.instance.currentUser?.uid == user.uid;

  /// Voltou ao app: pega o que mudou em outro celular.
  void _syncOnResume() {
    if (DateTime.now().difference(_lastSync) < const Duration(minutes: 5)) {
      return;
    }
    _syncAlarms();
  }

  Future<void> _openAccount() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AccountPage()),
    );
    await FirebaseAuth.instance.currentUser?.reload();
    await _loadAvatar();
    if (mounted) setState(() {});
  }

  Widget _drawer() {
    void open(Widget page) {
      Navigator.pop(context);
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    }

    return Drawer(
      backgroundColor: AppColors.cream,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: BrandMark(compact: true),
            ),
            if (LauncherBridge.isSupported) ...[
              const BankModeTile(),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.home_rounded),
                title: const Text('Launcher'),
                onTap: () => open(const LauncherSettingsPage()),
              ),
              ListTile(
                leading: const Icon(Icons.keyboard_rounded),
                title: const Text('Teclado'),
                onTap: () => open(const KeyboardSettingsPage()),
              ),
              ListTile(
                leading: const Icon(Icons.phone_disabled_rounded),
                title: const Text('Chamadas'),
                onTap: () => open(const CallFilterPage()),
              ),
            ],
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: const Text('Minha conta'),
              onTap: () {
                Navigator.pop(context);
                _openAccount();
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Configurações'),
              onTap: () => open(const SettingsPage()),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim() ?? '';
    final email = user?.email?.trim() ?? '';
    final greetingName = displayName.isNotEmpty
        ? displayName.split(RegExp(r'\s+')).first
        : 'bem-vindo';
    return PopScope(
      canPop: _query.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _search.clear();
        FocusScope.of(context).unfocus();
        setState(() => _query = '');
      },
      child: Scaffold(
        drawer: _drawer(),
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Builder(
                            builder: (context) => IconButton(
                              tooltip: 'Menu',
                              onPressed: Scaffold.of(context).openDrawer,
                              icon: const Icon(Icons.menu_rounded),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Expanded(child: BrandMark(compact: true)),
                          const SizedBox(width: 12),
                          Tooltip(
                            message: email.isNotEmpty ? email : 'Minha conta',
                            child: InkWell(
                              onTap: _openAccount,
                              borderRadius: BorderRadius.circular(99),
                              child: CircleAvatar(
                                backgroundColor: AppColors.violet,
                                foregroundColor: Colors.white,
                                backgroundImage: _avatarBytes != null
                                    ? MemoryImage(_avatarBytes!)
                                    : const AssetImage('assets/user.jpg'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _search,
                        onChanged: (value) =>
                            setState(() => _query = value.trim()),
                        decoration: InputDecoration(
                          hintText: 'Pesquisar em tudo',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Limpar pesquisa',
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                ),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 850),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UpcomingAlarmBanner(
                            padding: const EdgeInsets.only(bottom: 16),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AlarmsPage(),
                              ),
                            ),
                          ),
                          Text(
                            'Olá, $greetingName!',
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 18),
                          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                            stream: _preferences,
                            builder: (context, preferences) => LayoutBuilder(
                              builder: (context, constraints) {
                                final wide = constraints.maxWidth >= 620;
                                final settings = preferences.data?.data();
                                final cards =
                                    <({String key, _AppCard card})>[
                                          if (UserPreferences.value(
                                            settings,
                                            'showCounters',
                                          ))
                                            (
                                              key: 'contadores contador',
                                              card: _AppCard(
                                                title: 'Contadores',
                                                color: AppColors.orange,
                                                description:
                                                    'Crie e acompanhe tudo que importa para você.',
                                                icon: Icons.add_chart_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const CounterPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showTasks',
                                          ))
                                            (
                                              key:
                                                  'lista de tarefas tarefas ordenar',
                                              card: _AppCard(
                                                title: 'Lista de tarefas',
                                                color: AppColors.green,
                                                description:
                                                    'Organize e reordene tarefas com números automáticos.',
                                                icon: Icons
                                                    .format_list_numbered_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const TasksPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showJournal',
                                          ))
                                            (
                                              key: 'meu diário journal humor',
                                              card: _AppCard(
                                                title: 'Meu diário',
                                                color: AppColors.violet,
                                                description:
                                                    'Registre seus dias, pensamentos e moods.',
                                                icon:
                                                    Icons.auto_stories_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const JournalPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showSudoku',
                                          ))
                                            (
                                              key:
                                                  'sudoku números jogo quebra cabeça',
                                              card: _AppCard(
                                                title: 'Sudoku',
                                                color: AppColors.blue,
                                                description:
                                                    'Gere desafios novos em três níveis de dificuldade.',
                                                icon: Icons.grid_on_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const SudokuPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showAlarms',
                                          ))
                                            (
                                              key: 'alarmes despertador música',
                                              card: _AppCard(
                                                title: 'Alarmes',
                                                color: AppColors.coral,
                                                description:
                                                    'Agende alarmes com sua música personalizada.',
                                                icon: Icons.alarm_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const AlarmsPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showTimers',
                                          ))
                                            (
                                              key:
                                                  'timer cronômetro contagem regressiva',
                                              card: _AppCard(
                                                title: 'Timer',
                                                color: AppColors.teal,
                                                description:
                                                    'Timers salvos que tocam o alarme no zero.',
                                                icon: Icons
                                                    .hourglass_bottom_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const TimersPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showFlashcards',
                                          ))
                                            (
                                              key:
                                                  'flashcards cartas estudo morse capitais decks',
                                              card: _AppCard(
                                                title: 'Flashcards',
                                                color: AppColors.pink,
                                                description:
                                                    'Decks com repetição espaçada. Morse já vem pronto.',
                                                icon: Icons.style_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const FlashcardsPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showFocus',
                                          ))
                                            (
                                              key: 'foco pomodoro timer estudo',
                                              card: _AppCard(
                                                title: 'Foco',
                                                color: AppColors.ochre,
                                                description:
                                                    'Timer Pomodoro com pausas e sessões do dia.',
                                                icon: Icons.timer_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const FocusPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (LauncherBridge.isSupported &&
                                              UserPreferences.value(
                                                settings,
                                                'showLauncher',
                                              ))
                                            (
                                              key:
                                                  'launcher tela inicial home relógio papel de parede ícones',
                                              card: _AppCard(
                                                title: 'Launcher',
                                                color: AppColors.indigo,
                                                description:
                                                    'Tela inicial com relógio, favoritos e busca.',
                                                icon: Icons.home_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const LauncherSettingsPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (LauncherBridge.isSupported &&
                                              UserPreferences.value(
                                                settings,
                                                'showKeyboard',
                                              ))
                                            (
                                              key:
                                                  'teclado digitar emoji gif idioma vibração',
                                              card: _AppCard(
                                                title: 'Teclado',
                                                color: AppColors.terracotta,
                                                description:
                                                    'Seu teclado com emojis, GIFs e três idiomas.',
                                                icon: Icons.keyboard_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const KeyboardSettingsPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (CallFilter.isSupported &&
                                              UserPreferences.value(
                                                settings,
                                                'showCalls',
                                              ))
                                            (
                                              key:
                                                  'chamadas ligação telefone golpe spam bloquear',
                                              card: _AppCard(
                                                title: 'Chamadas',
                                                color: AppColors.coral,
                                                description:
                                                    'Desliga golpes e telemarketing antes de tocar.',
                                                icon: Icons
                                                    .phone_disabled_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const CallFilterPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (UserPreferences.value(
                                            settings,
                                            'showNotes',
                                          ))
                                            (
                                              key:
                                                  'notas keep lembretes listas desenho anotações',
                                              card: _AppCard(
                                                title: 'Notas',
                                                color: AppColors.olive,
                                                description:
                                                    'Textos, listas, fotos, desenhos e lembretes.',
                                                icon: Icons
                                                    .lightbulb_outline_rounded,
                                                onTap: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const NotesPage(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (Bismuto.isSupported &&
                                              UserPreferences.value(
                                                settings,
                                                'showBismuto',
                                                fallback: false,
                                              ))
                                            (
                                              key:
                                                  'bismuto brasilianite rede social conversas chamadas feed',
                                              card: _AppCard(
                                                title: 'Bismuto',
                                                color: AppColors.moss,
                                                description:
                                                    'Publicações, conversas cifradas e chamadas.',
                                                icon: Icons.forum_rounded,
                                                onTap: () =>
                                                    openBismuto(context),
                                              ),
                                            ),
                                          (
                                            key:
                                                'configurações ajustes preferências',
                                            card: _AppCard(
                                              title: 'Configurações',
                                              color: AppColors.inkSurface,
                                              description:
                                                  'Personalize os apps e suas preferências.',
                                              icon: Icons.tune_rounded,
                                              onTap: () => Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const SettingsPage(),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ]
                                        .where(
                                          (item) => foldText(
                                            item.key,
                                          ).contains(foldText(_query)),
                                        )
                                        .toList();
                                final grid = GridView.count(
                                  crossAxisCount: 2,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  mainAxisSpacing: 18,
                                  crossAxisSpacing: 18,
                                  childAspectRatio: wide ? 1.15 : .82,
                                  children: cards.indexed
                                      .map(
                                        (item) => TweenAnimationBuilder<double>(
                                          key: ValueKey(item.$2.key),
                                          duration: Duration(
                                            milliseconds: 320 + item.$1 * 60,
                                          ),
                                          curve: Curves.easeOutBack,
                                          tween: Tween(begin: 0, end: 1),
                                          builder: (context, value, child) =>
                                              Opacity(
                                                opacity: value.clamp(0, 1),
                                                child: Transform.scale(
                                                  scale: .88 + (.12 * value),
                                                  child: child,
                                                ),
                                              ),
                                          child:
                                              MediaQuery.withClampedTextScaling(
                                                minScaleFactor: 1,
                                                maxScaleFactor: 1.2,
                                                child: item.$2.card,
                                              ),
                                        ),
                                      )
                                      .toList(),
                                );
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Collapsible(
                                      open: _query.isEmpty,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 22,
                                        ),
                                        child: TodayCard(
                                          account: _account,
                                          settings: settings,
                                          refresh: _todayTick,
                                        ),
                                      ),
                                    ),
                                    AnimatedSize(
                                      duration: Motion.medium,
                                      curve: Curves.easeOutCubic,
                                      alignment: Alignment.topCenter,
                                      clipBehavior: Clip.none,
                                      child: cards.isEmpty
                                          ? const SizedBox(
                                              width: double.infinity,
                                            )
                                          : grid,
                                    ),
                                    if (_query.isNotEmpty) ...[
                                      const SizedBox(height: 18),
                                      GlobalSearch(
                                        account: _account,
                                        query: _query,
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
    required this.color,
  });
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;

  /// Fixa por app: não muda quando outros são escondidos ou na busca.
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(30),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      hoverColor: Colors.white.withValues(alpha: .13),
      focusColor: Colors.white.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(30),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.white, size: 36),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .86),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
