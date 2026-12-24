import 'dart:async';

import 'package:flutter/material.dart';

import '../services/alarm_upcoming.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import 'notice.dart';

/// Faixa "Alarme em 23 min" com o botão Desativar. Só aparece nas 2 horas
/// antes do próximo alarme.
class UpcomingAlarmBanner extends StatefulWidget {
  const UpcomingAlarmBanner({super.key, this.onTap, this.padding});

  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  State<UpcomingAlarmBanner> createState() => _UpcomingAlarmBannerState();
}

class _UpcomingAlarmBannerState extends State<UpcomingAlarmBanner>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  UpcomingAlarm? _alarm;
  Timer? _timer;
  StreamSubscription<void>? _changes;
  bool _busy = false;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// O pulso não para sozinho com as animações desligadas.
  void _updatePulse() {
    if (AppMotion.off) {
      _pulse.value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppMotion.enabled.addListener(_updatePulse);
    _updatePulse();
    _changes = AlarmUpcoming.changes.listen((_) => _refresh());
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
    AlarmUpcoming.reconcile().catchError((_) {}).whenComplete(_refresh);
  }

  @override
  void didChangeAccessibilityFeatures() => _updatePulse();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AlarmUpcoming.reconcile().catchError((_) {}).whenComplete(_refresh);
    }
  }

  Future<void> _refresh() async {
    final alarm = await AlarmUpcoming.next();
    if (mounted) setState(() => _alarm = alarm);
  }

  Future<void> _skip(UpcomingAlarm alarm) async {
    setState(() => _busy = true);
    try {
      await AlarmUpcoming.skip(alarm);
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível desativar: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppMotion.enabled.removeListener(_updatePulse);
    _timer?.cancel();
    _changes?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alarm = _alarm;
    final visible = alarm != null && alarm.isSoon;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: !visible
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: widget.padding ?? EdgeInsets.zero,
              child: Material(
                color: AppColors.orange.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: widget.onTap,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.orange.withValues(alpha: .45),
                      ),
                    ),
                    child: Row(
                      children: [
                        ScaleTransition(
                          scale: Tween(begin: .88, end: 1.08).animate(
                            CurvedAnimation(
                              parent: _pulse,
                              curve: Curves.easeInOut,
                            ),
                          ),
                          child: const Icon(
                            Icons.alarm_rounded,
                            color: AppColors.orange,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Alarme em ${AlarmUpcoming.formatRemaining(alarm.remaining)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppColors.ink,
                                ),
                              ),
                              Text(
                                '${alarm.title} · ${TimeOfDay.fromDateTime(alarm.at).format(context)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _skip(alarm),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.orange,
                          ),
                          child: const Text('Desativar'),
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
