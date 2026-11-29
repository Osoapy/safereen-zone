import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/alarm_ringing_page.dart';

/// Abre a tela do alarme quando o serviço nativo começa a tocar e a fecha
/// quando ele para (dispensado pela notificação, por exemplo).
abstract final class AlarmRinging {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static const _channel = MethodChannel('safereen/alarm');
  static bool _showing = false;
  static final _stopped = ValueNotifier<int>(0);

  static void initialize() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'ringing':
          final args = Map<String, Object?>.from(call.arguments as Map);
          _show(args['title'] as String? ?? 'Alarme');
        case 'stopped':
          _stopped.value++;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ringing = await _channel.invokeMapMethod<String, Object?>(
        'getRinging',
      );
      if (ringing != null) _show(ringing['title'] as String? ?? 'Alarme');
    });
  }

  static void _show(String title) {
    final navigator = navigatorKey.currentState;
    if (_showing || navigator == null) return;
    _showing = true;
    navigator
        .push(
          PageRouteBuilder<void>(
            opaque: true,
            transitionDuration: const Duration(milliseconds: 450),
            pageBuilder: (_, _, _) =>
                AlarmRingingPage(title: title, stopped: _stopped),
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: 1.08, end: 1.0).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOut),
                ),
                child: child,
              ),
            ),
          ),
        )
        .whenComplete(() => _showing = false);
  }

  static Future<void> dismiss() => _channel.invokeMethod('dismiss');

  static Future<void> snooze(int minutes) =>
      _channel.invokeMethod('snooze', {'minutes': minutes});
}
