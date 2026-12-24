import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Minutos por dia nos últimos 7 dias. Tocar numa barra mostra o valor dela.
class WeekBars extends StatefulWidget {
  const WeekBars({super.key, required this.days, required this.minutes});

  /// Do mais antigo para hoje.
  final List<DateTime> days;
  final List<int> minutes;

  @override
  State<WeekBars> createState() => _WeekBarsState();
}

class _WeekBarsState extends State<WeekBars> {
  static const _names = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  static const _height = 110.0;
  int? _selected;

  static String format(int minutes) => minutes < 60
      ? '$minutes min'
      : '${minutes ~/ 60}h${(minutes % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final selected = _selected ?? widget.days.length - 1;
    final top = widget.minutes.fold(1, (a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (index, day) in widget.days.indexed)
          Expanded(
            child: Semantics(
              button: true,
              label:
                  '${_names[day.weekday - 1]}: ${format(widget.minutes[index])}',
              excludeSemantics: true,
              child: MouseRegion(
                onEnter: (_) => setState(() => _selected = index),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selected = index),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 20,
                        child: index == selected
                            ? FittedBox(
                                child: Text(
                                  format(widget.minutes[index]),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      SizedBox(
                        height: _height,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 22,
                            height: _height * widget.minutes[index] / top,
                            decoration: BoxDecoration(
                              color: AppColors.orange.withValues(
                                alpha: index == selected ? 1 : .55,
                              ),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Container(height: 1, color: AppColors.sand),
                      const SizedBox(height: 6),
                      Text(
                        index == widget.days.length - 1
                            ? 'Hoje'
                            : _names[day.weekday - 1],
                        style: TextStyle(
                          fontSize: 12,
                          color: index == selected
                              ? AppColors.ink
                              : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
