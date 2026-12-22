import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'assistant_karaoke.dart';

part 'local_assistant_stage.dart';
part 'local_assistant_voice.dart';

/// The host reserves a generation synchronously or returns null if busy.
/// Cancellation must apply to this request alone, even if a different feature
/// has already acquired the same runtime.
typedef LocalAssistantRequest = ({
  Future<String> result,
  Future<void> Function() cancel,
});
typedef StartLocalAssistantRequest = LocalAssistantRequest? Function(
  String instructions,
  String prompt,
  ValueChanged<String> onPartialText,
);

typedef LocalAssistantLabels = ({
  String ask,
  String Function(String model) instructions,
  String setup,
  String welcome,
  String busy,
  String error,
  String clear,
  String configure,
  String close,
  String send,
  String stop,
});

/// The host injects its dialogue policy. Only the current request reaches
/// shortcuts; the model prompt may also contain prior confirmed exchanges.
typedef LocalAssistantExchange = ({
  String question,
  String answer,
  String speaker,
});
typedef PrepareLocalAssistantTurn =
    ({
      String request,
      String prompt,
      bool allowsAction,
      bool clearHistory,
      String? reply,
    })
    Function(
      String input,
      List<LocalAssistantExchange> history,
      String assistantName,
      String language,
    );

/// Short, ephemeral chat shared by the voice and keyboard views.
class LocalAssistantPanel extends StatefulWidget {
  const LocalAssistantPanel({
    super.key,
    required this.model,
    required this.labels,
    required this.start,
    required this.prepareTurn,
    required this.close,
    required this.configure,
    this.assistantName,
    this.voice,
    this.startWithCompanion = false,
    this.fullScreen = false,
  });

  final String? model;
  final String? assistantName;
  final LocalAssistantVoice? voice;

  /// Present the guardian on entry. The host also controls microphone startup.
  final bool startWithCompanion;
  final bool fullScreen;
  final LocalAssistantLabels labels;
  final StartLocalAssistantRequest start;
  final PrepareLocalAssistantTurn prepareTurn;
  final VoidCallback close;
  final VoidCallback configure;

  @override
  State<LocalAssistantPanel> createState() => _LocalAssistantPanelState();
}

class _LocalAssistantPanelState extends State<LocalAssistantPanel>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <LocalAssistantExchange>[];
  bool get _startsWithCompanion =>
      widget.startWithCompanion &&
      widget.voice != null &&
      (widget.model != null || widget.voice?.guide != null);
  late bool _companion = _startsWithCompanion;
  bool _muted = false;
  bool _missingVoice = false;
  bool _resolving = false;
  LocalGuideReply? _reply;
  int? _tourStep;
  bool get _ready =>
      widget.model != null ||
      (_companion
          ? widget.voice?.guide != null
          : widget.voice?.guide?.resolveText != null);
  _LocalDictation? _capture;
  Object? _conversation;
  Timer? _restart;
  int _recognizerRetries = 0;
  bool _resumeOnReturn = false;
  Future<void>? _silencing;
  bool get _ongoing => _conversation != null;
  ({String id, LocalAssistantVoice voice})? _playback;
  bool get _busy =>
      _capture != null ||
      _resolving ||
      _request != null ||
      _playback != null ||
      _restart != null;

  LocalVoicePhase get _phase {
    if (_capture?.ready == true) return LocalVoicePhase.listening;
    if (_companion && (_resolving || _request != null)) {
      return LocalVoicePhase.thinking;
    }
    if (_playback != null) return LocalVoicePhase.speaking;
    if (_companion && _missingVoice) return LocalVoicePhase.unavailable;
    return LocalVoicePhase.idle;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_startsWithCompanion) _listenOnEntry();
  }

  void _listenOnEntry() {
    // Run once after the user opens the phone stage. A rebuild, rotation,
    // keyboard change or return from background must not undo a manual mute.
    if (widget.fullScreen &&
        _companion &&
        widget.voice!.continuous &&
        widget.voice!.listenOnStageEntry) {
      final revision = _revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _revision != revision ||
            !_companion ||
            !widget.fullScreen ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
          return;
        }
        unawaited(_listen());
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_companion || !mounted) return;
    if ((state == AppLifecycleState.inactive && _ongoing && _capture == null) ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      setState(_stop);
    }
  }

  @override
  void didUpdateWidget(LocalAssistantPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedAssistant =
        widget.assistantName != oldWidget.assistantName ||
        widget.voice?.name != oldWidget.voice?.name;
    if (changedAssistant) {
      _history.clear();
      _input.clear();
    }
    if (changedAssistant ||
        widget.model != oldWidget.model ||
        widget.voice?.language != oldWidget.voice?.language ||
        widget.voice?.continuous != oldWidget.voice?.continuous) {
      _stop();
      _reply = null;
      _tourStep = null;
      _missingVoice = false;
      _companion = _startsWithCompanion;
    }
  }

  void _endConversation() {
    _recognizerRetries = 0;
    _restart?.cancel();
    _restart = null;
    _conversation = null;
  }

  void _resumeAfter(Object session, Duration delay) {
    if (!mounted || session != _conversation) return;
    // Keep capture off during synthesis and playback. Allow the last sound
    // from the speaker to decay before starting the next foreground turn.
    _restart = Timer(delay, () {
      if (!mounted || session != _conversation) return;
      _restart = null;
      if (!_companion ||
          !_ready ||
          _busy ||
          _input.text.isNotEmpty ||
          widget.voice?.audioAvailable() != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        setState(_endConversation);
        return;
      }
      unawaited(_listen(followUp: true));
    });
  }

  VoidCallback? _micAction(String text) {
    if (_ongoing) {
      // The separate stop button can cancel a reply. Muting the microphone
      // alone should let the current answer finish, without rearming capture.
      if (widget.fullScreen &&
          (_playback != null || _request != null || _resolving)) {
        return () => setState(_endConversation);
      }
      return () => setState(_stop);
    }
    return _busy || text.trim().isNotEmpty ? null : () => _listen();
  }

  Future<void> _listen({bool followUp = false}) async {
    final voice = widget.voice;
    if (_busy || voice == null || !_ready || _input.text.trim().isNotEmpty) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final revision = ++_revision;
    final capture = _LocalDictation(voice);
    if (!followUp && voice.continuous) _conversation = Object();
    final session = _conversation;
    setState(() {
      _companion = true;
      _capture = capture;
      if (!followUp) _reply = null;
      _error = null;
      _missingVoice = false;
    });
    String? transcript;
    try {
      transcript = await capture.run(
        () {
          if (mounted && revision == _revision) setState(_stop);
        },
        followUp: followUp,
        onReady: () {
          if (mounted && revision == _revision) setState(() {});
        },
      );
      _recognizerRetries = 0;
    } catch (error) {
      if (!mounted || revision != _revision) return;
      final code = error is PlatformException
          ? error.code
          : error is TimeoutException
          ? 'timeout'
          : null;
      if (session != null &&
          capture.started &&
          (code == 'no_speech' || code == 'timeout')) {
        _recognizerRetries = 0;
        _resumeAfter(session, const Duration(milliseconds: 550));
        return;
      }
      // A newly released Android recognizer may still be shutting down.
      // Never retry ownership conflicts, denied permissions or an SOS.
      if (session != null &&
          capture.started &&
          _recognizerRetries < 2 &&
          (code == 'recognizer_busy' || code == 'rate_limited')) {
        final wait =
            (code == 'rate_limited' ? 2400 : 400) << _recognizerRetries++;
        _resumeAfter(session, Duration(milliseconds: wait));
        return;
      }
      _endConversation();
      _error = switch (code) {
        'permission' => voice.labels.permission,
        'cancelled' => null,
        'no_speech' || 'timeout' || 'failure' => voice.labels.retry,
        'busy' || 'recognizer_busy' || 'rate_limited' => widget.labels.busy,
        _ => voice.labels.unavailable,
      };
      _missingVoice = _error == voice.labels.unavailable;
      return;
    } finally {
      capture.release();
      if (mounted && revision == _revision) setState(() => _capture = null);
    }
    if (!mounted || revision != _revision) return;
    if (transcript == null ||
        voice.endsConversation?.call(transcript) == true) {
      setState(_endConversation);
      return;
    }
    if (transcript.isEmpty ||
        transcript.length > 800 ||
        utf8.encode(transcript).length > 1350) {
      setState(() {
        _endConversation();
        _error = voice.labels.retry;
      });
      return;
    }
    _input.text = transcript;
    await _sendAndResume(session);
  }

  // A button is another way to submit the same local command. Preserve an
  // active listening session, never enable one or replace the user's draft.
  Future<void> _tourCommand(String command) async {
    if (_input.text.isNotEmpty ||
        _playback != null ||
        _resolving ||
        _request != null) {
      return;
    }
    final resume = _ongoing;
    setState(() {
      _stop();
      if (resume) _conversation = Object();
      _input.text = command;
    });
    await _sendAndResume(_conversation);
  }

  Future<void> _sendAndResume(Object? session) async {
    await _send();
    if (!mounted || session == null || session != _conversation) return;
    if (_error != null || widget.voice?.audioAvailable() != true) {
      setState(_endConversation);
      return;
    }
    setState(() => _resumeAfter(session, const Duration(milliseconds: 220)));
  }

  Future<void> _read(LocalAssistantVoice voice, String answer) async {
    final revision = ++_revision;
    final id = 'local-panel-${identityHashCode(this)}-$revision';
    setState(() => _playback = (id: id, voice: voice));
    var spoken = false;
    final interruptions = voice.interruptions().listen((_) {
      if (mounted && revision == _revision) setState(_stop);
    });
    try {
      spoken = await voice
          .speak(answer, id)
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      unawaited(voice.stopSpeaking(id));
    } finally {
      unawaited(interruptions.cancel());
      // Speaker mute stops only this reply. Wait for the device to release
      // playback before the listening loop can start another capture.
      if (mounted && revision == _revision && _silencing != null) {
        await _silencing;
        spoken = true;
      }
      if (mounted && revision == _revision) {
        setState(() {
          _silencing = null;
          _playback = null;
          if (!spoken) _error = voice.labels.silent;
        });
      }
    }
  }

  LocalAssistantRequest? _request;
  int _revision = 0;
  String _partial = '';
  String? _error;

  Future<void> _send() async {
    final question = _input.text.trim();
    if (_busy || question.isEmpty || !_ready) return;
    final revision = ++_revision;
    final labels = widget.labels;
    if (utf8.encode(question).length > 1350) {
      setState(() => _error = labels.error);
      return;
    }
    try {
      final voice = _companion ? widget.voice : null;
      final speaker = widget.assistantName ?? voice?.name ?? 'Itzli';
      final turn = widget.prepareTurn(
        question,
        List.unmodifiable(_history),
        speaker,
        widget.voice?.language ?? Localizations.localeOf(context).languageCode,
      );
      _reply = null;
      if (turn.clearHistory) _history.clear();
      final resolve = _companion
          ? voice?.guide?.resolve
          : widget.voice?.guide?.resolveText;
      // A continuation such as "next" can advance an active tour even
      // when it is ineligible for actions. An unrelated turn exits the tour.
      final guided = turn.reply == null
          ? widget.voice?.guide?.tour?.respond(
              turn.request,
              turn.clearHistory ? null : _tourStep,
            )
          : null;
      _tourStep = guided?.step;
      final answerText = turn.reply ?? guided?.text;
      LocalGuideReply? local = answerText == null
          ? null
          : LocalGuideReply(answerText);
      if (local == null && turn.allowsAction && resolve != null) {
        if (_companion) FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _resolving = true;
          _error = null;
        });
        local = await resolve(turn.request, widget.model != null);
        if (!mounted || revision != _revision) return;
        _resolving = false;
      }
      if (local == null && widget.model == null) {
        setState(() => _error = labels.setup);
        return;
      }
      final request = local == null
          ? (voice?.start ?? widget.start)(
              voice?.labels.instructions ?? labels.instructions(widget.model!),
              turn.prompt,
              (text) {
                if (!mounted || revision != _revision) return;
                setState(() => _partial = text);
              },
            )
          : null;
      if (request == null && local == null) {
        setState(() => _error = labels.busy);
        return;
      }
      setState(() {
        _error = null;
        _request = request;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      final answer =
          local?.answer.trim() ??
          (await request!.result.timeout(
            Duration(seconds: voice == null ? 60 : 95),
            onTimeout: () {
              unawaited(_cancel(request));
              throw TimeoutException('Local response timed out');
            },
          )).trim();
      if (!mounted || revision != _revision) return;
      if (answer.isEmpty) throw const FormatException('Empty local answer');
      _reply = local;
      _history.add((question: turn.request, answer: answer, speaker: speaker));
      if (_history.length > 6) _history.removeAt(0);
      _input.clear();
      if (voice != null && !_muted && voice.audioAvailable()) {
        _request = null;
        _partial = '';
        await _read(voice, answer);
      }
    } catch (_) {
      if (mounted && revision == _revision) _error = labels.error;
    } finally {
      if (mounted && revision == _revision) {
        setState(() {
          _revision++;
          _resolving = false;
          _request = null;
          _partial = '';
        });
      }
    }
  }

  static Future<void> _cancel(LocalAssistantRequest request) async {
    try {
      await request.cancel();
    } catch (_) {
      // The runtime may already have finished. Never cancel a second request.
    }
  }

  void _stop() {
    _endConversation();
    _revision++;
    _resolving = false;
    _capture?.release();
    _capture = null;
    final playback = _playback;
    _playback = null;
    _silencing = null;
    if (playback != null) unawaited(playback.voice.stopSpeaking(playback.id));
    final request = _request;
    _request = null;
    _partial = '';
    _error = null;
    if (request != null) unawaited(_cancel(request));
  }

  void _toggleCompanion() => setState(() {
    if (_companion) _resumeOnReturn = _ongoing;
    _stop();
    _reply = null;
    _missingVoice = false;
    _companion = !_companion;
    if (_companion && _resumeOnReturn && _input.text.isEmpty) {
      _resumeOnReturn = false;
      _listenOnEntry();
    }
    if (!_ready && !_companion && !widget.fullScreen) {
      _tourStep = null;
      _history.clear();
      _input.clear();
    }
  });

  void _openAction(LocalGuideReply reply) {
    if (!mounted || reply.action == null || !identical(reply, _reply)) return;
    _reply = null;
    _stop();
    widget.close();
    reply.action?.open();
  }

  void _configure() {
    setState(_stop);
    widget.configure();
  }

  void _mute() => setState(() {
    final playback = _playback;
    if (playback != null && !_muted) {
      if (_ongoing) {
        _silencing ??= playback.voice
            .stopSpeaking(playback.id)
            .catchError((_) {});
      } else {
        _stop();
      }
    }
    _muted = !_muted;
  });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _history.clear();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    final colors = Theme.of(context).colorScheme;
    final ready = _ready;
    final voice = widget.voice;
    final guide = voice?.guide;
    final reply = _reply;
    final generating = _request != null || _resolving;
    final tour = guide?.tour;
    final tourCommand = ready && tour != null && !generating
        ? _tourStep != null
              ? tour.next
              : _history.isEmpty
              ? tour.start
              : null
        : null;
    final shortcut = reply?.action;
    final actionLabel = shortcut?.label ?? tourCommand;
    final VoidCallback? onAction = shortcut != null
        ? () => _openAction(reply!)
        : tourCommand != null && _playback == null
        ? () => _tourCommand(tourCommand)
        : null;
    if (widget.fullScreen && _companion && voice != null && guide != null) {
      final last = _history.lastOrNull;
      return _CompanionStage(
        voice: voice,
        labels: labels,
        phase: _phase,
        reply: reply,
        question: generating ? _input.text.trim() : last?.question,
        text: generating
            ? (_partial.isEmpty ? _input.text.trim() : _partial)
            : last?.answer ?? guide.welcome,
        error: _error,
        progress: _playback?.voice.playbackProgress?.call(),
        input: _input,
        muted: _muted,
        ongoing: _ongoing,
        busy: _busy,
        micAction: _micAction,
        onSubmit: _busy ? () => setState(_stop) : _send,
        onMute: _mute,
        onToggle: _toggleCompanion,
        onConfigure: _configure,
        onClose: widget.close,
        actionLabel: actionLabel,
        onAction: onAction,
      );
    }
    return Material(
      key: const ValueKey('local-assistant-panel'),
      color: colors.surface,
      elevation: 12,
      shape: widget.fullScreen
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.primary.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(20),
            ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        left: widget.fullScreen,
        right: widget.fullScreen,
        top: widget.fullScreen,
        bottom: widget.fullScreen,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Keep close and submit reachable on short landscape keyboards.
            final compact = constraints.maxHeight < 180;
            final inlineClose = ready && compact;
            final showStrip =
                voice != null &&
                ready &&
                constraints.maxHeight >= 260 &&
                MediaQuery.textScalerOf(context).scale(14) <= 29;
            final spacious =
                constraints.maxHeight >= 360 &&
                constraints.maxWidth >= 270 &&
                MediaQuery.textScalerOf(context).scale(14) <= 21;
            final sceneHeight = spacious
                ? (constraints.maxHeight * .37).clamp(140.0, 216.0)
                : 0.0;
            final close = IconButton(
              tooltip: labels.close,
              onPressed: widget.close,
              icon: const Icon(Icons.close),
            );
            final header = Row(
              children: [
                const SizedBox(width: 12),
                if (voice != null && !ready && (guide == null || !spacious))
                  voice.avatar(LocalVoicePhase.idle, 46)
                else if (_companion && widget.startWithCompanion)
                  Icon(
                    Icons.bubble_chart_rounded,
                    size: 20,
                    color: colors.primary,
                  )
                else
                  Icon(Icons.auto_awesome, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.assistantName ??
                        widget.model ??
                        (_companion ? voice?.name : null) ??
                        'Itzli',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (voice != null && ready && !showStrip && !inlineClose)
                  IconButton(
                    tooltip: _companion
                        ? voice.labels.leave
                        : voice.labels.enter,
                    icon: _companion && guide != null
                        ? guide.scene(_phase, reply?.expression, 32)
                        : voice.avatar(_phase, 32),
                    onPressed: _toggleCompanion,
                  ),
                if (ready && !compact)
                  IconButton(
                    tooltip: labels.clear,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() {
                      _stop();
                      _history.clear();
                      _tourStep = null;
                      _reply = null;
                      _input.clear();
                    }),
                  ),
                if (ready)
                  IconButton(
                    key: const ValueKey('local-assistant-configure'),
                    tooltip: labels.configure,
                    onPressed: _configure,
                    icon: const Icon(Icons.tune),
                  ),
                close,
              ],
            );
            final body = ListView(
              padding: const EdgeInsets.all(14),
              controller: _scroll,
              reverse: true,
              children: [
                if (_error != null &&
                    (!_missingVoice ||
                        _error != voice?.labels.unavailable ||
                        !showStrip))
                  Text(_error!, style: TextStyle(color: colors.error)),
                if (generating) ...[
                  const LinearProgressIndicator(),
                  if (_partial.isNotEmpty) _message(_partial, false),
                  _message(_input.text.trim(), true),
                ],
                if (actionLabel != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      key: ValueKey(
                        shortcut == null
                            ? 'local-assistant-tour'
                            : 'local-assistant-open-action',
                      ),
                      onPressed: onAction,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(actionLabel),
                    ),
                  ),
                for (final turn in _history.reversed) ...[
                  _message(turn.answer, false),
                  _message(turn.question, true),
                ],
                if (!ready)
                  FilledButton.icon(
                    key: const ValueKey('local-assistant-configure'),
                    onPressed: widget.configure,
                    icon: const Icon(Icons.tune),
                    label: Text(labels.configure),
                  ),
                if (!ready && guide != null)
                  FilledButton.tonalIcon(
                    key: const ValueKey('local-assistant-open-guide'),
                    onPressed: _toggleCompanion,
                    icon: const Icon(Icons.bubble_chart_rounded),
                    label: Text(guide.enter),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _companion && guide != null
                        ? guide.welcome
                        : ready
                        ? labels.welcome
                        : labels.setup,
                  ),
                ),
                if (!ready && guide != null && spacious)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: sceneHeight,
                        child: guide.scene(LocalVoicePhase.idle, null, null),
                      ),
                    ),
                  ),
              ],
            );
            return Column(
              children: [
                if (!inlineClose) ...[header, const Divider(height: 1)],
                if (showStrip)
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _input,
                    builder: (_, value, child) => _VoiceStrip(
                      voice: voice,
                      nameInHeader: widget.assistantName == voice.name,
                      selected: _companion,
                      phase: _phase,
                      expression: reply?.expression,
                      sceneHeight: sceneHeight,
                      muted: _muted,
                      toggle: _toggleCompanion,
                      onMute: _mute,
                      stopLabel: _ongoing ? labels.stop : null,
                      onListen: _micAction(value.text),
                    ),
                  ),
                Expanded(child: body),
                if (ready)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
                    child: Row(
                      children: [
                        if (inlineClose) close,
                        if (voice != null && !showStrip)
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _input,
                            builder: (_, value, child) => IconButton(
                              tooltip: _ongoing
                                  ? labels.stop
                                  : voice.labels.listen,
                              icon: Icon(
                                _ongoing
                                    ? Icons.stop_rounded
                                    : Icons.mic_rounded,
                              ),
                              onPressed: _micAction(value.text),
                            ),
                          ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('local-assistant-input'),
                            controller: _input,
                            readOnly: _busy,
                            enableSuggestions: false,
                            autocorrect: false,
                            enableIMEPersonalizedLearning: false,
                            minLines: 1,
                            maxLines: compact ? 1 : 3,
                            maxLength: 800,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              hintText: _capture != null
                                  ? voice?.labels.listening
                                  : _companion && widget.assistantName == null
                                  ? voice?.name
                                  : labels.ask,
                              counterText: '',
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton.filled(
                          key: const ValueKey('local-assistant-submit'),
                          style: IconButton.styleFrom(
                            foregroundColor: colors.onPrimary,
                          ),
                          tooltip: _busy ? labels.stop : labels.send,
                          onPressed: _busy ? () => setState(_stop) : _send,
                          icon: Icon(_busy ? Icons.stop : Icons.arrow_upward),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _message(String text, bool fromUser) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: fromUser
              ? colors.primaryContainer
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(
          text,
          style: TextStyle(
            color: fromUser ? colors.onPrimaryContainer : colors.onSurface,
          ),
        ),
      ),
    );
  }
}
