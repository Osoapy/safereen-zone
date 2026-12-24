import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

// Com as animações desligadas (ver AppMotion), o próprio Flutter encurta todas
// as daqui; só o confete precisa ser desligado à mão.

abstract final class Motion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 320);
}

/// Troca o conteúdo com um fade quando [state] muda. Com o mesmo [state], o
/// conteúdo só é atualizado no lugar.
class FadeSwitch extends StatelessWidget {
  const FadeSwitch({
    super.key,
    required this.state,
    required this.child,
    this.expand = true,
  });

  final Object? state;
  final Widget child;

  /// Ocupa todo o espaço (corpo de tela). Use false dentro de listas.
  final bool expand;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.medium,
    // Some depressa: o indicador de carregamento não fica por cima da lista.
    reverseDuration: const Duration(milliseconds: 90),
    layoutBuilder: (current, previous) => Stack(
      fit: expand ? StackFit.expand : StackFit.passthrough,
      children: [
        for (final child in previous) IgnorePointer(child: child),
        ?current,
      ],
    ),
    child: KeyedSubtree(key: ValueKey(state), child: child),
  );
}

/// [StreamBuilder] que passa do carregamento para o conteúdo com um fade.
class FadeStreamBuilder<T> extends StatelessWidget {
  const FadeStreamBuilder({
    super.key,
    required this.stream,
    required this.builder,
    this.stateOf,
  });

  final Stream<T>? stream;
  final AsyncWidgetBuilder<T> builder;

  /// Separa outros estados, como lista vazia e lista com itens.
  final Object? Function(T data)? stateOf;

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: stream,
    builder: (context, snapshot) => FadeSwitch(
      state: snapshot.hasError
          ? 'error'
          : snapshot.hasData
          ? ('data', stateOf?.call(snapshot.requireData))
          : 'loading',
      child: builder(context, snapshot),
    ),
  );
}

/// Abre e fecha na vertical. Fechado, o conteúdo sai da árvore.
class Collapsible extends StatefulWidget {
  const Collapsible({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  State<Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<Collapsible>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium,
    value: widget.open ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  /// Enquanto fecha, mostra o que havia antes.
  late Widget _last = widget.child;

  @override
  void didUpdateWidget(Collapsible old) {
    super.didUpdateWidget(old);
    if (widget.open) _last = widget.child;
    if (widget.open != old.open) {
      widget.open ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _controller.isDismissed && !widget.open
      ? const SizedBox(width: double.infinity)
      : IgnorePointer(
          ignoring: !widget.open,
          child: SizeTransition(
            sizeFactor: _curve,
            child: FadeTransition(opacity: _curve, child: _last),
          ),
        );
}

/// Entra com um fade, subindo um pouco, assim que aparece.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Motion.medium,
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - value)),
        child: child,
      ),
    ),
    child: child,
  );
}

/// Barra de progresso que anda até o novo valor em vez de pular.
class SmoothProgress extends StatelessWidget {
  const SmoothProgress({super.key, required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1).toDouble()),
      duration: Motion.slow,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => LinearProgressIndicator(
        value: value,
        minHeight: 8,
        color: color,
        backgroundColor: AppColors.sand,
      ),
    ),
  );
}

/// Ícone que troca com um giro de escala (play/pause, feito/a fazer).
class SwapIcon extends StatelessWidget {
  const SwapIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.fast,
    transitionBuilder: (child, animation) => ScaleTransition(
      scale: animation,
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: Icon(
      icon,
      key: ValueKey(icon),
      size: size,
      color: color,
      semanticLabel: semanticLabel,
    ),
  );
}

/// Número que rola para cima quando aumenta e para baixo quando diminui.
class RollingNumber extends StatefulWidget {
  const RollingNumber(this.value, {super.key, required this.style});

  final int value;
  final TextStyle style;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  bool _up = true;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) _up = widget.value > old.value;
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 180),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) {
      final entering = child.key == ValueKey(widget.value);
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: Offset(0, entering == _up ? .45 : -.45),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );
    },
    child: Text(
      '${widget.value}',
      key: ValueKey(widget.value),
      textAlign: TextAlign.center,
      style: widget.style,
    ),
  );
}

/// Item de uma [Presence]: na lista, entrando ou saindo.
class PresentItem<T> {
  PresentItem._(this.id, this.item);

  final String id;
  T item;

  /// Já saiu dos dados; só está terminando a animação.
  bool leaving = false;
  AnimationController? _controller;
  CurvedAnimation? _curve;

  Widget wrap(Widget child) {
    final Animation<double> animation = _curve ?? kAlwaysCompleteAnimation;
    return IgnorePointer(
      ignoring: leaving,
      child: SizeTransition(
        sizeFactor: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _dispose() {
    _curve?.dispose();
    _controller?.dispose();
    _curve = null;
    _controller = null;
  }
}

/// Anima o que entra e o que sai de uma lista, sem mudar o tipo dela: quem
/// sai continua em [builder] até terminar de encolher.
class Presence<T> extends StatefulWidget {
  const Presence({
    super.key,
    required this.items,
    required this.id,
    required this.builder,
    this.hold = false,
  });

  final List<T> items;
  final String Function(T item) id;
  final Widget Function(BuildContext context, List<PresentItem<T>> items)
  builder;

  /// Espera um instante antes de encolher, para dar tempo de ver o que mudou.
  final bool hold;

  /// Mudanças maiores que isto (filtro, próxima página) não são animadas.
  static const _maxChanges = 6;

  @override
  State<Presence<T>> createState() => _PresenceState<T>();
}

class _PresenceState<T> extends State<Presence<T>>
    with TickerProviderStateMixin {
  late List<PresentItem<T>> _shown = [
    for (final item in widget.items) PresentItem._(widget.id(item), item),
  ];

  @override
  void didUpdateWidget(Presence<T> old) {
    super.didUpdateWidget(old);
    final before = _shown;
    final byId = {for (final entry in before) entry.id: entry};
    final next = <PresentItem<T>>[];
    final added = <PresentItem<T>>[];
    for (final item in widget.items) {
      final id = widget.id(item);
      final known = byId.remove(id);
      if (known == null) {
        final entry = PresentItem._(id, item);
        added.add(entry);
        next.add(entry);
      } else {
        known.item = item;
        if (known.leaving) {
          known.leaving = false;
          known._controller?.forward();
        }
        next.add(known);
      }
    }
    final removed = byId.values.where((entry) => !entry.leaving).length;
    if (added.length + removed > Presence._maxChanges) {
      byId.values.forEach(_release);
      _shown = next;
      return;
    }
    for (final entry in added) {
      _animate(entry, 0).forward();
    }
    // Quem sai fica logo depois do vizinho que tinha.
    for (final (index, entry) in before.indexed) {
      if (!byId.containsKey(entry.id)) continue;
      next.insert(index == 0 ? 0 : next.indexOf(before[index - 1]) + 1, entry);
      if (entry.leaving) continue;
      entry.leaving = true;
      if (entry._controller?.value == 0) {
        // Entrou e saiu antes de aparecer.
        next.remove(entry);
        _release(entry);
        continue;
      }
      (entry._controller ?? _animate(entry, 1)).reverse();
    }
    _shown = next;
  }

  /// Solta a animação depois do quadro em que a lista deixa de usá-la.
  void _release(PresentItem<T> entry) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => entry._dispose());

  AnimationController _animate(PresentItem<T> entry, double from) {
    final controller = AnimationController(
      vsync: this,
      duration: Motion.medium,
      reverseDuration: widget.hold
          ? const Duration(milliseconds: 420)
          : Motion.medium,
      value: from,
    );
    entry
      .._controller = controller
      .._curve = CurvedAnimation(
        parent: controller,
        curve: Curves.easeOutCubic,
        reverseCurve: widget.hold
            ? const Interval(0, .55, curve: Curves.easeInOutCubic)
            : Curves.easeInOutCubic,
      );
    controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && entry.leaving) {
        setState(() => _shown = [..._shown]..remove(entry));
        _release(entry);
      }
    });
    return controller;
  }

  @override
  void dispose() {
    for (final entry in _shown) {
      entry._dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}

/// Traduz um arraste numa lista que ainda mostra itens saindo para as posições
/// entre os que ficaram.
({int from, int to}) presentMove<T>(
  List<PresentItem<T>> shown,
  int from,
  int to,
) {
  int staying(Iterable<PresentItem<T>> items) =>
      items.where((entry) => !entry.leaving).length;
  final rest = [...shown]..removeAt(from);
  return (from: staying(shown.take(from)), to: staying(rest.take(to)));
}

/// Confete por cima de [child] quando [trigger] muda (ou ao aparecer, com
/// [atStart]).
class Celebration extends StatefulWidget {
  const Celebration({
    super.key,
    required this.child,
    this.trigger = 0,
    this.atStart = false,
  });

  final Widget child;
  final int trigger;
  final bool atStart;

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    if (widget.atStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _play();
      });
    }
  }

  @override
  void didUpdateWidget(Celebration old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger) _play();
  }

  void _play() {
    if (AppMotion.off) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _Confetti(_controller),
    child: widget.child,
  );
}

class _Confetti extends CustomPainter {
  _Confetti(this.time) : super(repaint: time);

  final Animation<double> time;

  static const _colors = [
    AppColors.orange,
    AppColors.green,
    AppColors.violet,
    AppColors.yellow,
    AppColors.pink,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    if (t == 0 || t == 1) return;
    // Semente fixa: cada pedaço segue o mesmo caminho em todos os quadros.
    final random = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 46; i++) {
      final angle = -math.pi / 2 + (random.nextDouble() - .5) * 2.4;
      final speed = size.shortestSide * (.7 + random.nextDouble() * .8);
      final spin = (random.nextDouble() - .5) * 18;
      final width = 6 + random.nextDouble() * 5;
      paint.color = _colors[i % _colors.length].withValues(
        alpha: (1 - t) < .35 ? (1 - t) / .35 : 1,
      );
      canvas
        ..save()
        ..translate(
          size.width / 2 + math.cos(angle) * speed * t,
          size.height * .55 +
              math.sin(angle) * speed * t +
              size.shortestSide * 1.3 * t * t,
        )
        ..rotate(spin * t)
        ..drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: width,
            height: width * .6,
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.time != time;
}

/// Lugar de um widget na tela, para [openFrom].
Rect? rectOf(BuildContext context) {
  final box = context.findRenderObject();
  final screen = Navigator.of(context).context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero, ancestor: screen) & box.size;
}

/// Abre uma página que cresce a partir de [from] (o cartão tocado).
Route<T> openFrom<T>({
  required BuildContext context,
  required Rect? from,
  required Color color,
  required WidgetBuilder builder,
}) {
  final platform = Theme.of(context).platform;
  // No iOS e no macOS vale o gesto de voltar da plataforma.
  if (from == null ||
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.macOS) {
    return MaterialPageRoute<T>(builder: builder);
  }
  return PageRouteBuilder<T>(
    transitionDuration: Motion.slow,
    reverseTransitionDuration: Motion.medium,
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, _, child) => LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final t = Curves.easeInOutCubic.transform(animation.value);
          final size = constraints.biggest;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.lerp(from, Offset.zero & size, t)!,
                child: ClipRRect(
                  clipBehavior: t == 1 ? Clip.none : Clip.antiAlias,
                  borderRadius: BorderRadius.circular(18 * (1 - t)),
                  child: ColoredBox(
                    color: color,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: size.width,
                      maxWidth: size.width,
                      minHeight: size.height,
                      maxHeight: size.height,
                      child: Opacity(
                        opacity: const Interval(.15, .7).transform(t),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
