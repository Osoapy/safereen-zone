import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/motion.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';
import '../widgets/undo.dart';
import '../services/list_order.dart';

/// "1:05:00", "25:00", "0:30".
String formatTimer(Duration value) {
  final total = value.inSeconds < 0 ? 0 : value.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '$minutes:${two(seconds)}';
}

/// Timers salvos. Ao iniciar, agenda um alarme de verdade para o fim, então
/// toca (com a tela de alarme) mesmo com o app fechado.
class TimersPage extends StatefulWidget {
  const TimersPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<TimersPage> createState() => _TimersPageState();
}

class _TimersPageState extends State<TimersPage> {
  late final _timers =
      (widget.account ??
              FirebaseFirestore.instance
                  .collection('users')
                  .doc(FirebaseAuth.instance.currentUser!.uid))
          .collection('timers');
  late final _stream = _timers.orderBy('createdAt').snapshots();

  /// Ordem recém-arrastada, enquanto ela é gravada.
  List<String>? _order;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) showNotice(context, text);
  }

  Future<void> _edit([QueryDocumentSnapshot<Map<String, dynamic>>? doc]) async {
    final data = doc?.data();
    final name = TextEditingController(
      text: data?['name'] as String? ?? 'Timer',
    );
    var duration = Duration(
      seconds: (data?['seconds'] as num?)?.toInt() ?? 5 * 60,
    );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          22,
          22,
          MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                doc == null ? 'Novo timer' : 'Editar timer',
                style: Theme.of(sheetContext).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome (ex.: Macarrão, Lavar roupa)',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 200,
                child: CupertinoTimerPicker(
                  mode: CupertinoTimerPickerMode.hms,
                  initialTimerDuration: duration,
                  onTimerDurationChanged: (value) => duration = value,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.violet,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () {
                  if (duration.inSeconds < 1) return;
                  Navigator.pop(sheetContext, true);
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
    final title = name.text.trim().isEmpty ? 'Timer' : name.text.trim();
    name.disposeAfterClose();
    if (ok != true) return;
    try {
      if (doc == null) {
        await _timers.add({
          'name': title,
          'seconds': duration.inSeconds,
          'alarmId': Random.secure().nextInt(0x7ffffff6) + 1,
          'createdAt': FieldValue.serverTimestamp(),
        }).orQueued();
      } else {
        await _reset(doc, quiet: true);
        await doc.reference.update({
          'name': title,
          'seconds': duration.inSeconds,
        }).orQueued();
      }
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _reorder(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    int from,
    int to,
  ) async {
    final moved = [...docs];
    moved.insert(to, moved.removeAt(from));
    final order = [for (final doc in moved) doc.id];
    setState(() => _order = order);
    try {
      await saveOrder([for (final doc in moved) doc.reference]);
    } catch (error) {
      _message('Não foi possível salvar a ordem: $error');
    }
    // Se arrastou de novo nesse meio tempo, vale a ordem mais nova.
    if (mounted && identical(_order, order)) setState(() => _order = null);
  }

  Duration _left(Map<String, dynamic> data) {
    final endsAt = (data['endsAt'] as Timestamp?)?.toDate();
    if (endsAt != null) return endsAt.difference(DateTime.now());
    final paused = (data['leftMs'] as num?)?.toInt();
    if (paused != null) return Duration(milliseconds: paused);
    return Duration(seconds: (data['seconds'] as num?)?.toInt() ?? 0);
  }

  final _clearing = <String>{};

  /// Limpa o estado de um timer que já chegou a zero (sem cancelar o
  /// alarme, para não perder um "adiar" que você tenha escolhido).
  void _clearEnded(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    if (!_clearing.add(doc.id)) return;
    doc.reference
        .update({'endsAt': FieldValue.delete(), 'leftMs': FieldValue.delete()})
        .whenComplete(() => _clearing.remove(doc.id))
        .ignore();
  }

  Future<void> _start(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data();
    if (!kIsWeb && !await AlarmService.requestPermissions()) {
      _message('Permita notificações e alarmes exatos para o timer tocar.');
      return;
    }
    final left = _left(data);
    final endsAt = DateTime.now().add(
      left.inMilliseconds > 0
          ? left
          : Duration(seconds: (data['seconds'] as num).toInt()),
    );
    try {
      await AlarmService.schedule(
        id: (data['alarmId'] as num).toInt(),
        title: 'Timer: ${data['name'] ?? 'Timer'}',
        dateTime: endsAt,
      );
      await doc.reference.update({
        'endsAt': Timestamp.fromDate(endsAt),
        'leftMs': FieldValue.delete(),
      }).orQueued();
    } catch (error) {
      _message('Não foi possível iniciar: $error');
    }
  }

  Future<void> _pause(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data();
    try {
      await AlarmService.cancel((data['alarmId'] as num).toInt());
      await doc.reference.update({
        'leftMs': _left(data).inMilliseconds,
        'endsAt': FieldValue.delete(),
      }).orQueued();
    } catch (error) {
      _message('Não foi possível pausar: $error');
    }
  }

  Future<void> _reset(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    bool quiet = false,
  }) async {
    try {
      await AlarmService.cancel((doc.data()['alarmId'] as num).toInt());
      await doc.reference.update({
        'endsAt': FieldValue.delete(),
        'leftMs': FieldValue.delete(),
      }).orQueued();
    } catch (error) {
      if (!quiet) _message('Não foi possível zerar: $error');
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'timer')) return;
      await AlarmService.cancel((doc.data()['alarmId'] as num).toInt());
      if (!mounted) return;
      await deleteWithUndo(context, [doc], 'Timer excluído');
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Timer'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(),
      backgroundColor: AppColors.violet,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Novo timer'),
    ),
    body: FadeStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      stateOf: (data) => data.docs.isEmpty,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Erro: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = applyOrder(
          snapshot.data!.docs,
          id: (doc) => doc.id,
          position: (doc) => doc.data()['position'] as num?,
          override: _order,
        );
        if (docs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Nenhum timer salvo. Crie um com a minutagem que você usa sempre.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Presence<QueryDocumentSnapshot<Map<String, dynamic>>>(
              items: docs,
              id: (doc) => doc.id,
              builder: (context, items) => ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                itemCount: items.length,
                onReorderItem: (from, to) {
                  if (items[from].leaving) return;
                  final move = presentMove(items, from, to);
                  _reorder(docs, move.from, move.to);
                },
                proxyDecorator: (child, _, _) =>
                    Material(type: MaterialType.transparency, child: child),
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ValueKey(items[index].id),
                  child: items[index].wrap(
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _card(
                        items[index].item,
                        index,
                        leaving: items[index].leaving,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _card(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    int index, {
    bool leaving = false,
  }) {
    final data = doc.data();
    final total = Duration(seconds: (data['seconds'] as num?)?.toInt() ?? 0);
    // Chegou a zero: o alarme já tocou; o timer volta a ser um timer normal,
    // com a duração cheia e editável.
    final ended = data['endsAt'] != null && _left(data) <= Duration.zero;
    if (ended && !leaving) _clearEnded(doc);
    final running = data['endsAt'] != null && !ended;
    final paused = data['leftMs'] != null;
    var left = _left(data);
    if (left.isNegative) left = Duration.zero;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : 1 - left.inMilliseconds / total.inMilliseconds;
    final color = running ? AppColors.purple : AppColors.muted;
    return AnimatedContainer(
      duration: Motion.medium,
      padding: const EdgeInsets.fromLTRB(6, 14, 10, 14),
      decoration: BoxDecoration(
        color: AppColors.softCream,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: running
              ? AppColors.purple.withValues(alpha: .5)
              : AppColors.sand,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Tooltip(
                  message: 'Arraste para mudar a ordem',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 16,
                    ),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: running ? null : () => _edit(doc),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['name'] as String? ?? 'Timer',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        running || paused
                            ? formatTimer(left)
                            : formatTimer(total),
                        style: TextStyle(
                          fontSize: 38,
                          fontWeight: FontWeight.w700,
                          color: running || paused ? color : AppColors.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: running
                    ? 'Pausar'
                    : paused
                    ? 'Continuar'
                    : 'Iniciar',
                style: IconButton.styleFrom(
                  backgroundColor: running ? AppColors.violet : AppColors.green,
                ),
                iconSize: 30,
                onPressed: () => running ? _pause(doc) : _start(doc),
                icon: SwapIcon(
                  running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
              ),
              if (running || paused)
                IconButton(
                  tooltip: 'Zerar',
                  onPressed: () => _reset(doc),
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
              if (!running && !paused)
                IconButton(
                  tooltip: 'Excluir timer',
                  color: Colors.redAccent,
                  onPressed: () => _delete(doc),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          Collapsible(
            open: running || paused,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SmoothProgress(value: progress, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
