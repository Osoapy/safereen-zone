import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Uma versão publicada no GitHub Releases.
class AppRelease {
  const AppRelease({
    required this.tag,
    required this.versionName,
    required this.versionCode,
    required this.notes,
    required this.apkUrl,
    required this.apkSize,
  });

  final String tag;
  final String versionName;
  final int versionCode;
  final String notes;
  final String apkUrl;
  final int apkSize;
}

/// Verifica, baixa e instala novas versões publicadas no GitHub Releases.
///
/// O repositório consultado precisa ser **público** (a API não aceita
/// repositórios privados sem token, e um token dentro do APK vazaria).
/// Dá para trocar com `--dart-define=UPDATE_REPO=usuario/repo`.
abstract final class UpdateService {
  static const repository = String.fromEnvironment(
    'UPDATE_REPO',
    defaultValue: 'Osoapy/safereen-zone',
  );
  static const _channel = MethodChannel('safereen/updater');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Mesma fórmula usada no workflow: v1.2.3 -> 1002003.
  static int? versionCodeFor(String tag) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(tag.trim());
    if (match == null) return null;
    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);
    final patch = int.parse(match.group(3)!);
    if (minor > 999 || patch > 999) return null;
    return major * 1000000 + minor * 1000 + patch;
  }

  static Future<({String name, int code})> installedVersion() async {
    final info = await _channel.invokeMapMethod<String, Object?>(
      'getAppVersion',
    );
    return (
      name: info?['versionName'] as String? ?? '?',
      code: (info?['versionCode'] as num?)?.toInt() ?? 0,
    );
  }

  /// Busca a última versão.
  ///
  /// Primeiro lê o `latest.json` publicado junto do APK pelo link de download
  /// normal do GitHub (não conta no limite de 60 consultas/hora da API). Se
  /// a release for antiga e não tiver o arquivo, cai para a API.
  static Future<AppRelease?> fetchLatest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final manifest = await _get(
        client,
        Uri.https(
          'github.com',
          '/$repository/releases/latest/download/latest.json',
        ),
      );
      if (manifest.status == 200) {
        return parseManifest(jsonDecode(manifest.body) as Map<String, dynamic>);
      }
      final api = await _get(
        client,
        Uri.https('api.github.com', '/repos/$repository/releases/latest'),
        accept: 'application/vnd.github+json',
      );
      if (api.status == 404) return null;
      if (api.status == 403 || api.status == 429) {
        throw const HttpException(
          'o GitHub está limitando consultas agora, tente daqui a pouco',
        );
      }
      if (api.status != 200) {
        throw HttpException('GitHub respondeu ${api.status}');
      }
      return parseRelease(jsonDecode(api.body) as Map<String, dynamic>);
    } finally {
      client.close();
    }
  }

  static Future<({int status, String body})> _get(
    HttpClient client,
    Uri uri, {
    String? accept,
  }) async {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, 'safereen-zone-updater');
    if (accept != null) request.headers.set(HttpHeaders.acceptHeader, accept);
    final response = await request.close().timeout(const Duration(seconds: 15));
    final body = await response.transform(utf8.decoder).join();
    return (status: response.statusCode, body: body);
  }

  /// Formato do latest.json gerado pelo workflow.
  @visibleForTesting
  static AppRelease? parseManifest(Map<String, dynamic> json) {
    final tag = json['tag'] as String? ?? '';
    final code = versionCodeFor(tag);
    final apk = json['apk'] as Map<String, dynamic>?;
    if (code == null || apk == null) return null;
    return AppRelease(
      tag: tag,
      versionName: tag.replaceFirst(RegExp('^v'), ''),
      versionCode: code,
      notes: (json['notes'] as String? ?? '').trim(),
      apkUrl: apk['url'] as String,
      apkSize: (apk['size'] as num?)?.toInt() ?? 0,
    );
  }

  @visibleForTesting
  static AppRelease? parseRelease(Map<String, dynamic> json) {
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final tag = json['tag_name'] as String? ?? '';
    final code = versionCodeFor(tag);
    if (code == null) return null;
    final assets = (json['assets'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final apk = assets.where(
      (asset) => (asset['name'] as String? ?? '').endsWith('.apk'),
    );
    if (apk.isEmpty) return null;
    return AppRelease(
      tag: tag,
      versionName: tag.replaceFirst(RegExp('^v'), ''),
      versionCode: code,
      notes: (json['body'] as String? ?? '').trim(),
      apkUrl: apk.first['browser_download_url'] as String,
      apkSize: (apk.first['size'] as num?)?.toInt() ?? 0,
    );
  }

  /// Retorna a release se ela for mais nova que a instalada.
  static Future<AppRelease?> checkForUpdate() async {
    if (!isSupported) return null;
    final release = await fetchLatest();
    if (release == null) return null;
    final installed = await installedVersion();
    return release.versionCode > installed.code ? release : null;
  }

  static Future<File> download(
    AppRelease release, {
    required void Function(double progress) onProgress,
  }) async {
    final dirPath = await _channel.invokeMethod<String>('getDownloadDir');
    final dir = Directory(dirPath!);
    // Remove APKs antigos para não acumular espaço.
    for (final old in dir.listSync().whereType<File>()) {
      old.deleteSync();
    }
    final file = File('${dir.path}/safereen-zone-${release.versionName}.apk');
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(release.apkUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'safereen-zone-updater');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('Download falhou (${response.statusCode})');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : release.apkSize;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0, 1));
      }
      await sink.close();
      if (release.apkSize > 0 && await file.length() != release.apkSize) {
        await file.delete();
        throw const FileSystemException('Download incompleto, tente de novo.');
      }
      return file;
    } finally {
      client.close();
    }
  }

  static Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstallPackages') ?? false;

  static Future<void> openInstallPermissionSettings() =>
      _channel.invokeMethod('openInstallPermissionSettings');

  /// Abre o instalador do Android. O usuário confirma com um toque —
  /// o Android não permite instalar sem confirmação fora da Play Store.
  static Future<void> install(File apk) =>
      _channel.invokeMethod('installApk', {'path': apk.path});
}
