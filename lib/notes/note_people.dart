import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/notice.dart';
import 'note.dart';
import 'note_repository.dart';
import 'shared_notes.dart';

/// Colaboradores de uma nota. Devolve true se a pessoa saiu dela.
Future<bool> showNotePeople(
  BuildContext context, {
  required NoteRepository repo,
  required Note note,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.softCream,
      builder: (_) => _PeopleSheet(repo: repo, note: note),
    ) ??
    false;

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({required this.repo, required this.note});

  final NoteRepository repo;
  final Note note;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  final _email = TextEditingController();
  late Stream<NoteShare?>? _stream = _watch();
  bool _busy = false;
  String? _error;

  String get _id => widget.note.id;
  SharedNotes get _shared => widget.repo.shared;

  Stream<NoteShare?>? _watch() =>
      widget.repo.isShared(_id) ? _shared.watchShare(_id) : null;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = NoteShareError.describe(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite(NoteShare? share) => _run(() async {
    try {
      await widget.repo.invite(_id, _email.text, share: share);
      if (mounted) _email.clear();
    } finally {
      if (mounted) _stream ??= _watch();
    }
  });

  Future<void> _stop() async {
    final ok = await _confirm(
      'Parar de compartilhar?',
      'A nota continua com você e some para as outras pessoas.',
      'Parar',
    );
    if (ok && await _run(() => widget.repo.stopSharing(_id)) && mounted) {
      Navigator.pop(context, false);
    }
  }

  Future<void> _leave() async {
    final ok = await _confirm(
      'Sair desta nota?',
      'Ela some das suas notas. Para voltar, só com outro convite.',
      'Sair',
    );
    if (ok && await _run(() => widget.repo.leave(widget.note)) && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => StreamBuilder<NoteShare?>(
    stream: _stream,
    builder: (context, snapshot) {
      final share = snapshot.data;
      final isOwner = _stream == null || share?.owner == _shared.uid;
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            22,
            0,
            22,
            22 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Colaboradores',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Quem participa vê e edita a nota, as imagens e o áudio. Cor, '
                'marcadores e lembretes são de cada um.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              if (snapshot.hasError)
                Text(NoteShareError.describe(snapshot.error!)),
              if (_stream != null && share == null && !snapshot.hasError)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              for (final person in share?.people ?? const <NotePerson>[])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppColors.violet,
                    foregroundColor: Colors.white,
                    child: Text(person.name.characters.first.toUpperCase()),
                  ),
                  title: Text(
                    person.uid == _shared.uid
                        ? '${person.name} (você)'
                        : person.name,
                  ),
                  subtitle: Text(
                    person.uid == share!.owner
                        ? '${person.email} · dona da nota'
                        : person.email,
                  ),
                  trailing: isOwner && person.uid != _shared.uid
                      ? IconButton(
                          tooltip: 'Tirar da nota',
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => _shared.removePerson(_id, person.uid),
                                ),
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              for (final email in share?.invites ?? const <String>[])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    child: Icon(Icons.schedule_rounded),
                  ),
                  title: Text(email),
                  subtitle: const Text('Convite enviado'),
                  trailing: isOwner
                      ? IconButton(
                          tooltip: 'Cancelar convite',
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => _shared.cancelInvite(_id, email),
                                ),
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              if (isOwner) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _invite(share),
                  decoration: InputDecoration(
                    labelText: 'E-mail da conta Safereen Zone',
                    errorText: _error,
                    errorMaxLines: 4,
                    suffixIcon: IconButton(
                      tooltip: 'Convidar',
                      onPressed: _busy ? null : () => _invite(share),
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.person_add_alt_1_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'O convite aparece para a pessoa em Notas, quando ela entrar '
                  'com este e-mail (confirmado).',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ] else if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.coral)),
              if (share != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : (isOwner ? _stop : _leave),
                    icon: Icon(
                      isOwner
                          ? Icons.person_off_outlined
                          : Icons.logout_rounded,
                    ),
                    label: Text(
                      isOwner ? 'Parar de compartilhar' : 'Sair desta nota',
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Convites que esperam resposta, no topo da lista de notas.
class NoteInvites extends StatefulWidget {
  const NoteInvites({super.key, required this.repo});

  final NoteRepository repo;

  @override
  State<NoteInvites> createState() => _NoteInvitesState();
}

class _NoteInvitesState extends State<NoteInvites> {
  late final _stream = widget.repo.shared.watchInvites();
  final _busy = <String>{};

  Future<void> _answer(
    String id,
    Future<void> Function(String id) action,
  ) async {
    setState(() => _busy.add(id));
    try {
      await action(id);
    } catch (error) {
      if (mounted) await showNotice(context, NoteShareError.describe(error));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<NoteInvite>>(
    stream: _stream,
    // Com erro (regras antigas no Firebase), as notas seguem normalmente.
    builder: (context, snapshot) => Column(
      children: [
        for (final invite in snapshot.data ?? const <NoteInvite>[])
          Card(
            color: AppColors.softCream,
            margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${invite.from} quer dividir '
                    '${invite.title.isEmpty ? 'uma nota' : '"${invite.title}"'} '
                    'com você',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _busy.contains(invite.id)
                            ? null
                            : () => _answer(
                                invite.id,
                                widget.repo.shared.decline,
                              ),
                        child: const Text('Recusar'),
                      ),
                      TextButton(
                        onPressed: _busy.contains(invite.id)
                            ? null
                            : () =>
                                  _answer(invite.id, widget.repo.shared.accept),
                        child: const Text('Aceitar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Confirma o e-mail da conta, exigido para receber convites. Devolve true
/// quando já está confirmado.
Future<bool> confirmNoteEmail(BuildContext context) async {
  try {
    final user = FirebaseAuth.instance.currentUser!;
    await user.reload();
    final fresh = FirebaseAuth.instance.currentUser!;
    if (fresh.emailVerified) {
      // As regras do Firestore leem isto do token.
      await fresh.getIdToken(true);
      return true;
    }
    await fresh.sendEmailVerification();
    if (context.mounted) {
      await showNotice(
        context,
        'Enviamos um link para ${fresh.email}. Abra-o e toque aqui de novo '
        'para começar a receber notas.',
      );
    }
  } catch (error) {
    if (context.mounted) {
      await showNotice(context, 'Não foi possível confirmar o e-mail: $error');
    }
  }
  return false;
}
