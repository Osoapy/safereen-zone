import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Compartilhar texto e abrir links pelo sistema.
abstract final class SystemBridge {
  static const _channel = MethodChannel('safereen/system');

  /// Abre o menu de compartilhar. Fora do Android, copia o texto e devolve
  /// false.
  static Future<bool> share(String text, {String? title}) async {
    if (!kIsWeb && Platform.isAndroid) {
      await _channel.invokeMethod('share', {'text': text, 'title': title});
      return true;
    }
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }

  /// Abre uma página no navegador. Só http e https.
  static Future<void> openLink(String link) async {
    final uri = Uri.tryParse(link.startsWith('www.') ? 'https://$link' : link);
    if (uri == null || !const {'http', 'https'}.contains(uri.scheme)) return;
    if (!kIsWeb && Platform.isAndroid) {
      await _channel.invokeMethod('openLink', {'url': '$uri'});
    } else if (!kIsWeb && Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', '$uri']);
    } else {
      await Clipboard.setData(ClipboardData(text: '$uri'));
    }
  }
}

/// Por onde o app foi aberto: widget ou "compartilhar" de outro app.
typedef Launch = ({String target, String? id, String? text});

abstract final class LaunchBridge {
  static const _channel = MethodChannel('safereen/system');

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  /// [onLaunch] recebe a abertura pendente e as próximas, com o app já aberto.
  static Future<void> listen(void Function(Launch launch) onLaunch) async {
    if (!_supported) return;
    Future<void> take() async {
      final data = await _channel.invokeMapMethod<String, dynamic>(
        'takeLaunch',
      );
      final target = data?['target'] as String?;
      if (target == null) return;
      onLaunch((
        target: target,
        id: data?['id'] as String?,
        text: data?['text'] as String?,
      ));
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launch') await take();
    });
    await take();
  }

  static void stop() {
    if (_supported) _channel.setMethodCallHandler(null);
  }
}
