import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_theme.dart';
import 'rpg_widgets.dart';

/// Criar/editar ficha. Ao salvar, devolve o id da ficha.
class EntryEditorPage extends StatefulWidget {
  const EntryEditorPage({
    super.key,
    required this.campaignId,
    required this.categories,
    this.entry,
    this.initialCategoryId,
  });

  final String campaignId;
  final List<RpgCategory> categories;
  final RpgEntry? entry;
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
  late Uint8List? _image = widget.entry?.image;
  bool _imageChanged = false;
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
    final source = await showModalBottomSheet<ImageSource?>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Retrato',
                style: RpgText.title(size: 19, color: RpgColors.gold),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: RpgColors.gold,
                ),
                title: Text('Escolher da galeria', style: RpgText.body()),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_rounded,
                  color: RpgColors.gold,
                ),
                title: Text('Tirar foto', style: RpgText.body()),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              if (_image != null)
                ListTile(
                  leading: const Icon(
                    Icons.hide_image_rounded,
                    color: RpgColors.blood,
                  ),
                  title: Text('Remover imagem', style: RpgText.body()),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      _image = null;
                      _imageChanged = true;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1440,
        imageQuality: 74,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > RpgRepository.maxBlobBytes) {
        _message('Imagem grande demais (máx. 900 KB). Tente outra.');
        return;
      }
      setState(() {
        _image = bytes;
        _imageChanged = true;
      });
    } catch (error) {
      _message('Não foi possível abrir a imagem: $error');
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
        image: _imageChanged ? (_image ?? Uint8List(0)) : null,
      );
      if (mounted) Navigator.pop(context, id);
    } catch (error) {
      _message('Não foi possível salvar: $error');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.categories
        .where((c) => c.id == _categoryId)
        .firstOrNull;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Nova ficha' : 'Editar ficha'),
      ),
      body: RpgBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
            children: [
              Center(
                child: SizedBox(
                  width: 200,
                  height: 260,
                  child: RpgFrame(
                    onTap: _pickImage,
                    radius: 26,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Hero(
                          tag: 'entry-image-${widget.entry?.id ?? 'new'}',
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            child: _image == null
                                ? DecoratedBox(
                                    key: const ValueKey('empty'),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          RpgColors.royal,
                                          RpgColors.abyss,
                                        ],
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          category?.iconData ??
                                              Icons.add_a_photo_rounded,
                                          size: 56,
                                          color: RpgColors.gold.withValues(
                                            alpha: .8,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Adicionar retrato',
                                          style: RpgText.title(
                                            size: 14,
                                            color: RpgColors.parchmentDim,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Image.memory(
                                    _image!,
                                    key: ValueKey(_image.hashCode),
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RpgColors.goldGradient,
                            ),
                            child: const Icon(
                              Icons.photo_camera_rounded,
                              size: 20,
                              color: RpgColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              TextField(
                controller: _name,
                autofocus: widget.entry == null,
                textCapitalization: TextCapitalization.words,
                style: RpgText.title(size: 18),
                decoration: const InputDecoration(
                  labelText: 'Nome',
                  prefixIcon: Icon(Icons.badge_rounded),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _age,
                style: RpgText.body(),
                decoration: const InputDecoration(
                  labelText: 'Idade (ex.: 34 anos, milenar)',
                  prefixIcon: Icon(Icons.hourglass_bottom_rounded),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                dropdownColor: RpgColors.abyss,
                style: RpgText.body(),
                decoration: const InputDecoration(
                  labelText: 'Categoria',
                  prefixIcon: Icon(Icons.category_rounded),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sem categoria', style: RpgText.body()),
                  ),
                  for (final c in widget.categories)
                    DropdownMenuItem<String?>(
                      value: c.id,
                      child: Row(
                        children: [
                          Icon(c.iconData, size: 18, color: RpgColors.gold),
                          const SizedBox(width: 8),
                          Text(c.name, style: RpgText.body()),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _description,
                minLines: 5,
                maxLines: 12,
                textCapitalization: TextCapitalization.sentences,
                style: RpgText.body(),
                decoration: const InputDecoration(
                  labelText: 'Descrição, segredos, ganchos…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: RpgColors.ink,
                        ),
                      )
                    : const Icon(Icons.history_edu_rounded),
                label: Text(_saving ? 'Escrevendo…' : 'Salvar ficha'),
              ),
              if (widget.entry == null) ...[
                const SizedBox(height: 12),
                Text(
                  'Depois de salvar você poderá gravar a voz do personagem.',
                  textAlign: TextAlign.center,
                  style: RpgText.body(
                    size: 14,
                    color: RpgColors.parchmentDim,
                    style: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
