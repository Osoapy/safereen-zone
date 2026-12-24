import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../calls/call_filter.dart';
import '../services/account_cache.dart';
import '../services/account_data.dart';
import '../services/alarm_service.dart';
import '../services/data_export.dart';
import '../services/device_lock.dart';
import '../services/home_widgets.dart';
import '../services/local_store.dart';
import '../services/master_account.dart';
import '../services/media_codec.dart';
import '../services/offline_write.dart';
import '../theme/app_colors.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _name = TextEditingController();
  bool _busy = false;
  Uint8List? _avatarBytes;
  User get _user => FirebaseAuth.instance.currentUser!;

  @override
  void initState() {
    super.initState();
    _name.text = _user.displayName ?? '';
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await FirebaseFirestore.instance
        .collection('users')
        .doc(_user.uid)
        .get();
    final bytes = MediaCodec.decode(profile.data()?['avatar']);
    if (mounted) setState(() => _avatarBytes = bytes);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (mounted) showNotice(context, message);
  }

  Future<void> _changePhoto() async {
    final String? encoded;
    try {
      encoded = await MediaCodec.pickImage(ImageSource.gallery);
    } on StateError catch (error) {
      _message(error.message);
      return;
    }
    if (encoded == null) return;
    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(_user.uid).set({
        'avatar': encoded,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).orQueued();
      if (mounted) setState(() => _avatarBytes = MediaCodec.decode(encoded));
    } on FirebaseException catch (error) {
      _message(_firebaseMessage(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveName() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      _message('Informe um nome com pelo menos 2 caracteres.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _user.updateDisplayName(name);
      await _user.reload();
    } on FirebaseException catch (error) {
      _message(_firebaseMessage(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestEmailChange() async {
    final controller = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Alterar e-mail'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enviaremos um link de confirmação para o novo endereço. O e-mail só será alterado após a confirmação.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Novo e-mail'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Enviar confirmação'),
          ),
        ],
      ),
    );
    controller.disposeAfterClose();
    if (email == null || !email.contains('@')) return;
    setState(() => _busy = true);
    try {
      await _user.verifyBeforeUpdateEmail(email);
      _message('Confirmação enviada para $email.');
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login') {
        _message(
          'Por segurança, saia e entre novamente antes de alterar o e-mail.',
        );
      } else {
        _message(_firebaseMessage(error.code));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPassword() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirme sua senha'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Senha atual'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    controller.disposeAfterClose();
    return password;
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir sua conta?'),
        content: const Text(
          'Todos os seus dados serão apagados permanentemente: tarefas, diário, contadores, notas, flashcards, alarmes, timers e perfil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final password = await _askPassword();
    if (password == null || password.isEmpty) return;
    setState(() => _busy = true);
    try {
      final email = _user.email;
      if (email == null) throw FirebaseAuthException(code: 'invalid-email');
      await _user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
      await AccountData.delete(
        _user.uid,
        includeRpg: MasterAccount.isMaster(_user),
      );
      await _user.delete();
      await _forgetDevice();
    } on FirebaseException catch (error) {
      _message(
        error.code == 'wrong-password' || error.code == 'invalid-credential'
            ? 'Senha incorreta.'
            : _firebaseMessage(error.code),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Exportar meus dados'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'json'),
            child: const Text('Tudo (JSON)'),
          ),
          for (final MapEntry(:key, :value) in csvCollections.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, key),
              child: Text('$value (CSV)'),
            ),
        ],
      ),
    );
    if (choice == null) return;
    // O diário bloqueado não sai do app sem desbloquear.
    if (DeviceLock.journalLocked &&
        const {'json', 'journalEntries'}.contains(choice) &&
        !await DeviceLock.authenticate('Exportar o diário')) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final account = FirebaseFirestore.instance
          .collection('users')
          .doc(_user.uid);
      final json = choice == 'json';
      await FilePicker.saveFile(
        fileName: json
            ? 'safereen-dados.json'
            : 'safereen-${csvCollections[choice]!.toLowerCase()}.csv',
        bytes: json
            ? await DataExport.json(account)
            : await DataExport.csv(account, choice),
        mimeType: json ? 'application/json' : 'text/csv',
      );
    } catch (error) {
      _message('Não foi possível exportar: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      if (!await AccountCache.flush()) {
        if (!mounted) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Há alterações não enviadas'),
            content: const Text(
              'Sem internet, o que você mudou por último ainda está só neste '
              'aparelho. Se sair agora, isso se perde.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Sair mesmo assim',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Continuar na conta'),
              ),
            ],
          ),
        );
        if (leave != true) return;
      }
      await FirebaseAuth.instance.signOut();
      await _forgetDevice();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tira da conta tudo o que ficou no aparelho. Os alarmes e lembretes voltam
  /// ao entrar de novo.
  Future<void> _forgetDevice() async {
    if (mounted) Navigator.popUntil(context, (route) => route.isFirst);
    await AlarmService.clearDevice();
    await HomeWidgets.clear();
    await CallFilter.clear();
    await LocalStore.clearAccount();
    await AccountCache.clear();
  }

  String _firebaseMessage(String code) => switch (code) {
    'email-already-in-use' => 'Este e-mail já está sendo utilizado.',
    'invalid-email' => 'Informe um e-mail válido.',
    'unauthorized' || 'permission-denied' =>
      'O Firebase recusou esta operação. Confira as regras do projeto.',
    'object-not-found' => 'Arquivo não encontrado.',
    _ => 'Não foi possível concluir. Tente novamente.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Minha conta'),
        backgroundColor: Colors.transparent,
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
              children: [
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 54,
                        backgroundColor: AppColors.violet,
                        foregroundColor: Colors.white,
                        backgroundImage: _avatarBytes != null
                            ? MemoryImage(_avatarBytes!)
                            : const AssetImage('assets/user.jpg'),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: IconButton.filled(
                          onPressed: _changePhoto,
                          icon: const Icon(Icons.photo_camera_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_busy) ...[
                  const SizedBox(height: 18),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 30),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nome',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saveName,
                  child: const Text('Salvar nome'),
                ),
                const SizedBox(height: 28),
                _AccountAction(
                  icon: Icons.alternate_email_rounded,
                  // Pode redesenhar já sem conta, ao sair ou excluir.
                  title:
                      FirebaseAuth.instance.currentUser?.email ?? 'Sem e-mail',
                  subtitle: 'Solicitar alteração de e-mail',
                  onTap: _requestEmailChange,
                ),
                _AccountAction(
                  icon: Icons.logout_rounded,
                  title: 'Sair da conta',
                  onTap: _signOut,
                ),
                _AccountAction(
                  icon: Icons.download_rounded,
                  title: 'Exportar meus dados',
                  subtitle: 'Tudo em JSON, ou uma lista em CSV',
                  onTap: _export,
                ),
                const Divider(height: 34),
                _AccountAction(
                  icon: Icons.delete_forever_outlined,
                  title: 'Excluir conta',
                  subtitle: 'Esta ação é permanente',
                  color: Colors.redAccent,
                  onTap: _deleteAccount,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountAction extends StatelessWidget {
  const _AccountAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.color,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    leading: Icon(icon, color: color),
    title: Text(title, style: TextStyle(color: color)),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}
