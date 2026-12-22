part of 'local_assistant_panel.dart';

enum LocalVoicePhase { idle, listening, thinking, speaking, unavailable }

/// A host-owned answer. An action can only be supplied by the app, never by
/// parsing model output. The panel exposes it for the current turn only.
class LocalGuideReply {
  const LocalGuideReply(this.answer, {this.action, this.expression});
  final String answer;
  final ({String label, VoidCallback open})? action;
  final Enum? expression;
}

/// The app supplies the localized content and a pure step resolver. A tour
/// can answer a question, but cannot return a navigation or device action.
typedef LocalAssistantTour = ({
  String start,
  String next,
  ({int? step, String text})? Function(String question, int? step) respond,
});

/// Optional app help that can also run without a generative model. Only
/// the current user utterance is eligible to propose a shortcut.
class LocalAssistantGuide {
  const LocalAssistantGuide({
    required this.enter,
    required this.welcome,
    required this.resolve,
    this.resolveText,
    this.tour,
    required this.scene,
  });
  final String enter, welcome;
  final LocalAssistantTour? tour;
  final Future<LocalGuideReply?> Function(String question, bool modelReady)
  resolve;

  /// Optional app-owned answers in text chat. Receives only the new question,
  /// without previous messages or voice playback. As in voice mode, a
  /// proposed shortcut requires an explicit tap, even without a model.
  final Future<LocalGuideReply?> Function(String question, bool modelReady)?
  resolveText;

  /// Null size selects the full scene. A bounded square is used with a keyboard.
  final Widget Function(
    LocalVoicePhase phase,
    Enum? expression,
    double? avatarSize,
  )
  scene;
}

/// Optional host capability. Listening is explicit and mutually exclusive with
/// generation / narration. The channel MUST implement device-only recognition.
class LocalAssistantVoice {
  const LocalAssistantVoice({
    required this.name,
    required this.language,
    this.requiredModel,
    this.guide,
    this.continuous = false,
    this.listenOnStageEntry = false,
    this.preparingLabel,
    this.reportsMicReady = false,
    this.playbackProgress,
    this.normalizeDictation,
    this.endsConversation,
    required this.channel,
    required this.avatar,
    required this.requestMicrophone,
    required this.audioAvailable,
    required this.interruptions,
    required this.speak,
    required this.stopSpeaking,
    required this.start,
    required this.labels,
  });

  final String name, language;
  final String? requiredModel;
  final LocalAssistantGuide? guide;

  /// Hosts opt in to continuous turns and to listening on phone stage entry
  /// separately. The floating bubble and the text chat never start capture.
  final bool continuous;
  final bool listenOnStageEntry;
  final String? preparingLabel;

  /// Opt-in contract: the recognizer echoes the current readyId in a
  /// 'ready' method call once the device can actually hear speech.
  final bool reportsMicReady;

  /// Resolve lazily so opening the assistant does not initialize TTS.
  final ValueListenable<double>? Function()? playbackProgress;

  /// Host vocabulary for final speech results only, before local commands.
  final String Function(String)? normalizeDictation;
  final bool Function(String transcript)? endsConversation;
  final MethodChannel channel;
  final Widget Function(LocalVoicePhase phase, double size) avatar;
  final Future<bool> Function() requestMicrophone;
  final bool Function() audioAvailable;
  final Stream<void> Function() interruptions;
  final Future<bool> Function(String answer, String id) speak;
  final Future<void> Function(String id) stopSpeaking;
  final StartLocalAssistantRequest start;
  final ({
    String instructions,
    String enter,
    String leave,
    String ready,
    String listen,
    String listening,
    String thinking,
    String speaking,
    String unavailable,
    String permission,
    String retry,
    String silent,
    String mute,
    String unmute,
  })
  labels;
}

/// One reservation per turn. Checking ownership after each asynchronous boundary
/// prevents a late permission result or recognition from restarting a closed chat.
class _LocalDictation {
  _LocalDictation(this.voice);
  final LocalAssistantVoice voice;
  bool _released = false;
  bool _listening = false;
  bool started = false;
  bool ready = false;
  static int _nextId = 0;
  static final _owners = <MethodChannel, int>{};
  int? _readyId;
  StreamSubscription<void>? _interruption;

  Future<String?> run(
    VoidCallback onInterrupted, {
    required bool followUp,
    required VoidCallback onReady,
  }) async {
    if (!voice.audioAvailable()) throw PlatformException(code: 'busy');
    final args = <String, Object>{'language': voice.language};
    final supported = await voice.channel
        .invokeMethod<bool>('available', args)
        .timeout(const Duration(seconds: 4));
    if (_released) return null;
    if (supported != true) throw PlatformException(code: 'unavailable');
    // A revoked permission must end an ongoing session, never reopen the
    // system prompt without a new tap. Native capture rechecks permission.
    final allowed = followUp || await voice.requestMicrophone();
    if (_released) return null;
    if (!allowed) throw PlatformException(code: 'permission');
    if (!voice.audioAvailable()) throw PlatformException(code: 'busy');
    // On Android the permission reply may arrive just before the Activity
    // is resumed. Never open the recorder while the permission sheet is up.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive) {
      final resumed = Completer<void>();
      final lifecycle = AppLifecycleListener(
        onResume: () {
          if (!resumed.isCompleted) resumed.complete();
        },
      );
      try {
        await resumed.future.timeout(const Duration(seconds: 3));
      } finally {
        lifecycle.dispose();
      }
    }
    if (_released ||
        !voice.audioAvailable() ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return null;
    }
    _interruption = voice.interruptions().listen((_) {
      if (!_released) onInterrupted();
    });
    if (_released) return null;
    _listening = true;
    started = true;
    if (voice.reportsMicReady) {
      final id = _nextId = (_nextId + 1) & 0x7fffffff;
      _readyId = _owners[voice.channel] = id;
      args['readyId'] = id;
      voice.channel.setMethodCallHandler((call) async {
        if (!_released &&
            _listening &&
            !ready &&
            call.method == 'ready' &&
            call.arguments == id) {
          ready = true;
          onReady();
        }
        return null;
      });
    } else {
      ready = true;
      onReady();
    }
    String? result;
    try {
      result = await voice.channel
          .invokeMethod<String>('listen', args)
          .timeout(const Duration(seconds: 35));
    } on PlatformException {
      // The native session has already ended, or another owner was busy.
      _listening = false;
      rethrow;
    }
    _listening = false;
    if (_released || !voice.audioAvailable()) return null;
    final text = result?.trim();
    if (text == null) return null;
    return voice.normalizeDictation?.call(text) ?? text;
  }

  void release() {
    if (_released) return;
    _released = true;
    if (_readyId != null && _owners[voice.channel] == _readyId) {
      _owners.remove(voice.channel);
      voice.channel.setMethodCallHandler(null);
    }
    unawaited(_interruption?.cancel());
    if (_listening) unawaited(_stopNative());
  }

  Future<void> _stopNative() async {
    try {
      await voice.channel.invokeMethod<void>('stop');
    } catch (_) {
      // The activity may have already released its recognizer.
    }
  }
}

class _VoiceStrip extends StatelessWidget {
  const _VoiceStrip({
    required this.voice,
    required this.nameInHeader,
    required this.phase,
    required this.selected,
    required this.muted,
    required this.toggle,
    required this.onMute,
    required this.onListen,
    required this.stopLabel,
    required this.sceneHeight,
    required this.expression,
  });
  final LocalAssistantVoice voice;
  final LocalVoicePhase phase;
  final bool nameInHeader;
  final bool selected, muted;
  final VoidCallback toggle, onMute;
  final VoidCallback? onListen;
  final String? stopLabel;
  final double sceneHeight;
  final Enum? expression;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = voice.labels;
    final label = switch (phase) {
      LocalVoicePhase.listening => l.listening,
      LocalVoicePhase.speaking => l.speaking,
      LocalVoicePhase.thinking => l.thinking,
      LocalVoicePhase.unavailable => l.unavailable,
      LocalVoicePhase.idle =>
        stopLabel != null
            ? voice.preparingLabel ?? l.listening
            : selected
            ? l.ready
            : l.enter,
    };
    final guide = voice.guide;
    if (selected && guide != null && sceneHeight > 0) {
      return SizedBox(
        height: sceneHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(child: guide.scene(phase, expression, null)),
            // Keep the character and the water interactive between controls.
            Align(
              alignment: Alignment.topLeft,
              child: TextButton.icon(
                key: const ValueKey('local-assistant-companion'),
                onPressed: toggle,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: const Color(0x99072C40),
                ),
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: Text(
                  nameInHeader ? l.leave : voice.name,
                  semanticsLabel: l.leave,
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xCC051D30)],
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    IconButton.filled(
                      key: const ValueKey('local-assistant-mute'),
                      tooltip: muted ? l.unmute : l.mute,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xB3184051),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: onMute,
                      icon: Icon(
                        muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton.filled(
                      key: const ValueKey('local-assistant-mic'),
                      style: IconButton.styleFrom(
                        backgroundColor: stopLabel == null
                            ? null
                            : colors.errorContainer,
                        foregroundColor: stopLabel == null
                            ? colors.onPrimary
                            : colors.onErrorContainer,
                      ),
                      tooltip: stopLabel ?? l.listen,
                      icon: Icon(
                        stopLabel != null
                            ? Icons.stop_rounded
                            : phase == LocalVoicePhase.unavailable
                            ? Icons.mic_off_rounded
                            : Icons.mic_rounded,
                      ),
                      onPressed: onListen,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Material(
      color: selected
          ? colors.primary.withValues(alpha: .09)
          : colors.surfaceContainerLow,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              hint: selected ? l.leave : l.enter,
              child: InkWell(
                key: const ValueKey('local-assistant-companion'),
                onTap: toggle,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 2, 4),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: selected && guide != null
                            ? guide.scene(phase, expression, 54)
                            : voice.avatar(phase, 54),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!nameInHeader)
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      voice.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                  if (selected) ...[
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.check_circle,
                                      size: 14,
                                      color: colors.primary,
                                    ),
                                  ],
                                ],
                              ),
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (selected)
            IconButton(
              key: const ValueKey('local-assistant-mute'),
              tooltip: muted ? l.unmute : l.mute,
              onPressed: onMute,
              icon: Icon(
                muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              ),
            ),
          IconButton.filledTonal(
            key: const ValueKey('local-assistant-mic'),
            style: IconButton.styleFrom(
              foregroundColor: colors.onSecondaryContainer,
            ),
            tooltip: stopLabel ?? l.listen,
            icon: Icon(
              stopLabel == null ? Icons.mic_rounded : Icons.stop_rounded,
            ),
            onPressed: onListen,
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}
