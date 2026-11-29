import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'rpg_theme.dart';

/// Grava, toca, regrava e apaga a voz de um NPC.
///
/// O áudio é AAC mono a 32 kbps (≈ 4 KB/s), limitado a 3 minutos para caber
/// num documento do Firestore.
class VoiceRecorderCard extends StatefulWidget {
  const VoiceRecorderCard({
    super.key,
    required this.load,
    required this.onSave,
    required this.onDelete,
  });

  /// Carrega o áudio existente (ou null).
  final Future<Uint8List?> Function() load;
  final Future<void> Function(Uint8List audio, int durationMs) onSave;
  final Future<void> Function() onDelete;

  @override
  State<VoiceRecorderCard> createState() => _VoiceRecorderCardState();
}

enum _Mode { loading, empty, recording, ready, busy }

class _VoiceRecorderCardState extends State<VoiceRecorderCard>
    with SingleTickerProviderStateMixin {
  static const _maxDuration = Duration(minutes: 3);

  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  _Mode _mode = _Mode.loading;
  Uint8List? _audio;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _playing = false;
  final _stopwatch = Stopwatch();
  Timer? _ticker;
  StreamSubscription<Amplitude>? _amplitude;
  final _levels = List<double>.filled(32, .05, growable: true);

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(
        _player.onPositionChanged.listen(
          (value) => mounted ? setState(() => _position = value) : null,
        ),
      )
      ..add(
        _player.onDurationChanged.listen((value) {
          if (mounted && value > Duration.zero) {
            setState(() => _duration = value);
          }
        }),
      )
      ..add(
        _player.onPlayerStateChanged.listen(
          (state) => mounted
              ? setState(() => _playing = state == PlayerState.playing)
              : null,
        ),
      )
      ..add(
        _player.onPlayerComplete.listen(
          (_) => mounted ? setState(() => _position = Duration.zero) : null,
        ),
      );
    _loadExisting();
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _ticker?.cancel();
    _amplitude?.cancel();
    _pulse.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    try {
      final audio = await widget.load();
      if (!mounted) return;
      if (audio == null || audio.isEmpty) {
        setState(() => _mode = _Mode.empty);
      } else {
        await _prepare(audio);
      }
    } catch (_) {
      if (mounted) setState(() => _mode = _Mode.empty);
    }
  }

  Future<void> _prepare(Uint8List audio) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/rpg_voice_${DateTime.now().microsecondsSinceEpoch}.m4a',
    );
    await file.writeAsBytes(audio, flush: true);
    await _player.setSource(DeviceFileSource(file.path, mimeType: 'audio/mp4'));
    final duration = await _player.getDuration();
    if (!mounted) return;
    setState(() {
      _audio = audio;
      _duration = duration ?? Duration.zero;
      _position = Duration.zero;
      _mode = _Mode.ready;
    });
  }

  Future<void> _startRecording() async {
    if (!await _recorder.hasPermission()) {
      _message('Permita o uso do microfone para gravar a voz.');
      return;
    }
    await _player.stop();
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/rpg_rec_${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 32000,
        sampleRate: 22050,
        numChannels: 1,
      ),
      path: path,
    );
    await _amplitude?.cancel();
    _amplitude = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 110))
        .listen((amp) {
          final level = ((amp.current + 50) / 50).clamp(.05, 1.0);
          if (!mounted) return;
          setState(() {
            _levels
              ..removeAt(0)
              ..add(level);
          });
        });
    _stopwatch
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_stopwatch.elapsed >= _maxDuration) {
        _stopRecording();
      } else if (mounted) {
        setState(() {});
      }
    });
    _pulse.repeat(reverse: true);
    setState(() => _mode = _Mode.recording);
  }

  Future<void> _stopRecording() async {
    if (_mode != _Mode.recording) return;
    _ticker?.cancel();
    _amplitude?.cancel();
    _stopwatch.stop();
    _pulse.stop();
    setState(() => _mode = _Mode.busy);
    try {
      final path = await _recorder.stop();
      if (path == null) throw StateError('Gravação vazia');
      final file = File(path);
      final bytes = await file.readAsBytes();
      await file.delete().catchError((_) => file);
      if (bytes.length > 900 * 1024) {
        throw StateError('Áudio grande demais, grave um trecho menor.');
      }
      await widget.onSave(bytes, _stopwatch.elapsedMilliseconds);
      await _prepare(bytes);
    } catch (error) {
      _message('Não foi possível salvar a voz: $error');
      if (mounted) {
        setState(() => _mode = _audio == null ? _Mode.empty : _Mode.ready);
      }
    }
  }

  Future<void> _cancelRecording() async {
    _ticker?.cancel();
    _amplitude?.cancel();
    _stopwatch.stop();
    _pulse.stop();
    await _recorder.cancel();
    if (mounted) {
      setState(() => _mode = _audio == null ? _Mode.empty : _Mode.ready);
    }
  }

  Future<void> _delete() async {
    setState(() => _mode = _Mode.busy);
    try {
      await _player.stop();
      await widget.onDelete();
      if (mounted) {
        setState(() {
          _audio = null;
          _mode = _Mode.empty;
        });
      }
    } catch (error) {
      _message('Não foi possível apagar: $error');
      if (mounted) setState(() => _mode = _Mode.ready);
    }
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _player.pause();
    } else {
      await _player.resume();
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static String _format(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      color: RpgColors.plum.withValues(alpha: .45),
      border: Border.all(color: RpgColors.gold.withValues(alpha: .3)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.record_voice_over_rounded, color: RpgColors.gold),
            const SizedBox(width: 10),
            Text('Voz do personagem', style: RpgText.title(size: 16)),
          ],
        ),
        const SizedBox(height: 14),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: KeyedSubtree(key: ValueKey(_mode), child: _content()),
          ),
        ),
      ],
    ),
  );

  Widget _content() => switch (_mode) {
    _Mode.loading || _Mode.busy => const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(child: CircularProgressIndicator(color: RpgColors.gold)),
    ),
    _Mode.empty => Column(
      children: [
        Text(
          'Grave você imitando a voz do NPC para lembrar na hora da sessão.',
          textAlign: TextAlign.center,
          style: RpgText.body(
            size: 15,
            color: RpgColors.parchmentDim,
            style: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _startRecording,
          icon: const Icon(Icons.mic_rounded),
          label: const Text('Gravar voz'),
        ),
      ],
    ),
    _Mode.recording => Column(
      children: [
        SizedBox(
          height: 46,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (final level in _levels)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 110),
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    height: 6 + 40 * level,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: const LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [RpgColors.amethyst, RpgColors.gold],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${_format(_stopwatch.elapsed)} / ${_format(_maxDuration)}',
          style: RpgText.title(size: 15, color: RpgColors.parchment),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: _cancelRecording,
              child: const Text('Cancelar'),
            ),
            const SizedBox(width: 14),
            ScaleTransition(
              scale: Tween(begin: 1.0, end: 1.12).animate(_pulse),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: RpgColors.blood,
                  foregroundColor: RpgColors.parchment,
                ),
                onPressed: _stopRecording,
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Parar e salvar'),
              ),
            ),
          ],
        ),
      ],
    ),
    _Mode.ready => Column(
      children: [
        Row(
          children: [
            Material(
              color: RpgColors.gold,
              shape: const CircleBorder(),
              child: IconButton(
                iconSize: 30,
                color: RpgColors.ink,
                tooltip: _playing ? 'Pausar' : 'Ouvir',
                onPressed: _togglePlay,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    key: ValueKey(_playing),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: _duration.inMilliseconds == 0
                    ? 0
                    : (_position.inMilliseconds / _duration.inMilliseconds)
                          .clamp(0.0, 1.0),
                onChanged: _duration == Duration.zero
                    ? null
                    : (value) => _player.seek(
                        Duration(
                          milliseconds: (_duration.inMilliseconds * value)
                              .round(),
                        ),
                      ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 52),
              Text(
                '${_format(_position)} / ${_format(_duration)}',
                style: RpgText.body(size: 14, color: RpgColors.parchmentDim),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _startRecording,
                icon: const Icon(Icons.mic_rounded),
                label: const Text('Regravar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: RpgColors.blood,
                  side: BorderSide(
                    color: RpgColors.blood.withValues(alpha: .6),
                  ),
                ),
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Apagar'),
              ),
            ),
          ],
        ),
      ],
    ),
  };
}
