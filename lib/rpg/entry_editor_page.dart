import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/media_codec.dart';
import '../theme/app_colors.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';

/// Criar/editar ficha. Ao salvar, devolve o id da ficha.
class EntryEditorPage extends StatefulWidget {
  const EntryEditorPage({
    super.key,
    required this.campaignId,
    required this.categories,
    this.entry,
    this.image,
    this.initialCategoryId,
  });

  final String campaignId;
  final List<RpgCategory> categories;
  final RpgEntry? entry;

  /// Imagem atual da ficha, para a prévia.
  final Uint8List? image;
  final String? initialCategoryId;

  @override
  State<EntryEditorPage> createState() => _EntryEditorPageState();
}

class _EntryEditorPageState extends State<EntryEditorPage> {
  final _repo = RpgRepository();
  late final _name = TextEditingController(text: widget.entry?.name);
  late final _age = TextEditingController(text: widget.entry?.age);
  late final _description = TextEditingController(
    text: widget.entry?.description,
  );
  late String? _categoryId =
      widget.entry?.categoryId ?? widget.initialCategoryId;
  late Uint8List? _preview = widget.image;

  /// null = não mudou; '' = remover; base64 = nova imagem.
  String? _newImage;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _description.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: AppColors.softCream,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Tirar foto'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            if (_preview != null)
              ListTile(
                leading: const Icon(
                  Icons.hide_image_rounded,
                  color: Colors.redAccent,
                ),
                title: const Text('Remover imagem'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (source == null) return;
    if (source == 'remove') {
      setState(() {
        _preview = null;
        _newImage = '';
      });
      return;
    }
    try {
      final encoded = await MediaCodec.pickImage(source as ImageSource);
      if (encoded == null) return;
      setState(() {
        _newImage = encoded;
        _preview = MediaCodec.decode(encoded);
      });
    } catch (error) {
      _message('Não foi possível usar a imagem: $error');
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _message('Dê um nome à ficha.');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await _repo.saveEntry(
        widget.campaignId,
        id: widget.entry?.id,
        name: name,
        age: _age.text.trim(),
        description: _description.text.trim(),
        categoryId: _categoryId,
        image: _newImage,
      );
      if (mounted) Navigator.pop(context, id);
    } catch (error) {
      _message('Não foi possível salvar: $error');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.entry == null ? 'Nova ficha' : 'Editar ficha'),
      backgroundColor: Colors.transparent,
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          children: [
            Center(
              child: Material(
                color: AppColors.purple.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _pickImage,
                  child: SizedBox(
                    width: 170,
                    height: 210,
                    child: _preview == null
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_rounded,
                                size: 42,
                                color: AppColors.purple,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Adicionar imagem',
                                style: TextStyle(color: AppColors.purple),
                              ),
                            ],
                          )
                        : Image.memory(_preview!, fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _name,
              autofocus: widget.entry == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _age,
              decoration: const InputDecoration(labelText: 'Idade'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Categoria'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sem categoria'),
                ),
                for (final c in widget.categories)
                  DropdownMenuItem<String?>(
                    value: c.id,
                    child: Row(
                      children: [
                        Icon(c.iconData, size: 18, color: AppColors.purple),
                        const SizedBox(width: 8),
                        Text(c.name),
                      ],
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _categoryId = value),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              minLines: 4,
              maxLines: 12,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Descrição',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_saving ? 'Salvando…' : 'Salvar'),
            ),
            if (widget.entry == null) ...[
              const SizedBox(height: 10),
              const Text(
                'Depois de salvar você pode gravar a voz.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
