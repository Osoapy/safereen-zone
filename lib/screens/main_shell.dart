import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
import '../rpg/rpg_home_page.dart';
import '../rpg/rpg_models.dart';
import '../services/alarm_service.dart';
import '../services/media_codec.dart';
import '../services/task_reminders.dart';
import '../services/user_preferences.dart';
import 'account_page.dart';
import 'counter_page.dart';
import 'expenses_page.dart';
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

  @override
  void initState() {
    super.initState();
    _loadAvatar();
    _syncAlarms();
    if (kReleaseMode) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => UpdatePrompt.checkOnLaunch(context),
      );
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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

  /// Garante que os alarmes da conta estão agendados neste aparelho.
  Future<void> _syncAlarms() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    if (uid == null || kIsWeb) return;
    try {
      await AlarmService.setMasterSound(RpgAccess.isMaster(user));
      // Antes de reagendar: registra os alarmes pulados pela notificação.
      await AlarmUpcoming.reconcile();
      final alarms = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('alarms')
          .get();
      await AlarmService.syncAll(
        alarms.docs.map(
          (doc) => {
            ...doc.data(),
            'scheduledAt': (doc.data()['scheduledAt'] as Timestamp?)?.toDate(),
            'skipUntil': (doc.data()['skipUntil'] as Timestamp?)?.toDate(),
          },
        ),
      );
    } catch (_) {
      // Sem rede: os alarmes já agendados continuam valendo.
    }
    try {
      final tasks = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .where('reminderId', isNull: false)
          .get();
      await TaskReminders.syncAll(
        tasks.docs.map(
          (doc) => {
            ...doc.data(),
            'reminderAt': (doc.data()['reminderAt'] as Timestamp?)?.toDate(),
          },
        ),
      );
    } catch (_) {}
    await FlashcardReminder.refresh();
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
                                backgroundColor: AppColors.purple,
                                foregroundColor: Colors.white,
                                backgroundImage: _avatarBytes != null
                                    ? MemoryImage(_avatarBytes!)
                                    : const AssetImage('assets/user.png'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _search,
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                        decoration: InputDecoration(
                          hintText: 'Pesquisar apps',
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
                          const SizedBox(height: 6),
                          const Text(
                            'O que você quer abrir hoje?',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 30),
                          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                            stream: UserPreferences.stream,
                            builder: (context, preferences) => LayoutBuilder(
                              builder: (context, constraints) {
                                final wide = constraints.maxWidth >= 620;
                                final settings = preferences.data?.data();
                                final cards = <({String key, _AppCard card})>[
                                  if (UserPreferences.value(
                                    settings,
                                    'showCounters',
                                  ))
                                    (
                                      key: 'contadores contador',
                                      card: _AppCard(
                                        title: 'Contadores',
                                        description:
                                            'Crie e acompanhe tudo que importa para você.',
                                        icon: Icons.add_chart_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const CounterPage(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (UserPreferences.value(
                                    settings,
                                    'showTasks',
                                  ))
                                    (
                                      key: 'lista de tarefas tarefas ordenar',
                                      card: _AppCard(
                                        title: 'Lista de tarefas',
                                        description:
                                            'Organize e reordene tarefas com números automáticos.',
                                        icon:
                                            Icons.format_list_numbered_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const TasksPage(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (UserPreferences.value(
                                    settings,
                                    'showJournal',
                                  ))
                                    (
                                      key: 'meu diário journal notas',
                                      card: _AppCard(
                                        title: 'Meu diário',
                                        description:
                                            'Registre seus dias, pensamentos e moods.',
                                        icon: Icons.auto_stories_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const JournalPage(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (UserPreferences.value(
                                    settings,
                                    'showSudoku',
                                  ))
                                    (
                                      key: 'sudoku números jogo quebra cabeça',
                                      card: _AppCard(
                                        title: 'Sudoku',
                                        description:
                                            'Gere desafios novos em três níveis de dificuldade.',
                                        icon: Icons.grid_on_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const SudokuPage(),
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
                                        description:
                                            'Agende alarmes com sua música personalizada.',
                                        icon: Icons.alarm_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const AlarmsPage(),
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
                                        description:
                                            'Timers salvos que tocam o alarme no zero.',
                                        icon: Icons.hourglass_bottom_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const TimersPage(),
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
                                        description:
                                            'Timer Pomodoro com pausas e sessões do dia.',
                                        icon: Icons.timer_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const FocusPage(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (UserPreferences.value(
                                    settings,
                                    'showExpenses',
                                  ))
                                    (
                                      key: 'gastos dinheiro despesas finanças',
                                      card: _AppCard(
                                        title: 'Gastos',
                                        description:
                                            'Anote despesas e veja o total do mês.',
                                        icon: Icons
                                            .account_balance_wallet_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const ExpensesPage(),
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
                                  // Só existe para a conta mestre (regra
                                  // repetida no Firestore).
                                  if (RpgAccess.isMaster(user) &&
                                      UserPreferences.value(
                                        settings,
                                        'showRpg',
                                      ))
                                    (
                                      key: 'grimório rpg campanhas npcs',
                                      card: _AppCard(
                                        title: 'Grimório',
                                        description:
                                            'Campanhas, NPCs, locais e vozes.',
                                        icon: Icons.auto_stories_rounded,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const RpgHomePage(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  (
                                    key: 'configurações ajustes preferências',
                                    card: _AppCard(
                                      title: 'Configurações',
                                      description:
                                          'Personalize os apps e suas preferências.',
                                      icon: Icons.tune_rounded,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const SettingsPage(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ].where((item) => item.key.contains(_query)).toList();
                                if (cards.isEmpty) {
                                  return const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 48),
                                    child: Center(
                                      child: Text(
                                        'Nenhum app encontrado.',
                                        style: TextStyle(
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                return GridView.count(
                                  crossAxisCount: 2,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  mainAxisSpacing: 18,
                                  crossAxisSpacing: 18,
                                  childAspectRatio: wide ? 1.15 : .82,
                                  children: cards.indexed
                                      .map(
                                        (item) => TweenAnimationBuilder<double>(
                                          duration: Duration(
                                            milliseconds: 360 + item.$1 * 120,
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
                                                child: item.$2.card.atPosition(
                                                  item.$1,
                                                ),
                                              ),
                                        ),
                                      )
                                      .toList(),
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
    this.position = 0,
  });
  static const _palette = [
    AppColors.orange,
    AppColors.green,
    AppColors.purple,
    AppColors.ink,
  ];
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;
  final int position;

  _AppCard atPosition(int index) => _AppCard(
    title: title,
    description: description,
    icon: icon,
    onTap: onTap,
    position: index,
  );

  @override
  Widget build(BuildContext context) => Material(
    color: _palette[position % _palette.length],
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
