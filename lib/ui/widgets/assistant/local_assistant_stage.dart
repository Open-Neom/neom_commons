part of 'local_assistant_panel.dart';

/// The phone view keeps the same conversation, microphone owner and pending
/// actions as the transcript. Only the subtitle listens to the playback clock.
class _CompanionStage extends StatelessWidget {
  const _CompanionStage({
    required this.voice,
    required this.labels,
    required this.phase,
    required this.reply,
    required this.question,
    required this.text,
    required this.error,
    required this.progress,
    required this.input,
    required this.muted,
    required this.ongoing,
    required this.busy,
    required this.micAction,
    required this.onSubmit,
    required this.onMute,
    required this.onToggle,
    required this.onConfigure,
    required this.onClose,
    required this.actionLabel,
    required this.onAction,
  });

  final LocalAssistantVoice voice;
  final LocalAssistantLabels labels;
  final LocalVoicePhase phase;
  final LocalGuideReply? reply;
  final String? question, error;
  final String text;
  final ValueListenable<double>? progress;
  final TextEditingController input;
  final bool muted, ongoing, busy;
  final VoidCallback? Function(String) micAction;
  final VoidCallback onSubmit, onMute, onToggle, onConfigure, onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  static const _ink = Color(0xFF041E29);
  static const _accent = Color(0xFF68F3E5);
  static const _glass = Color(0xDC031822);

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('local-assistant-panel'),
      color: _ink,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: voice.guide!.scene(phase, reply?.expression, null),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x9E001B2E),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xA8000F19),
                  ],
                  stops: [0, .21, .55, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            minimum: const EdgeInsets.symmetric(horizontal: 12),
            child: LayoutBuilder(
              builder: (context, box) {
                final tiny = box.maxHeight < 164;
                final side =
                    box.maxWidth > 460 && box.maxWidth > box.maxHeight * 1.45;
                final short = box.maxHeight < 380;
                final available = box.maxHeight - (tiny ? 0 : 56) - 68;
                final captionHeight = side
                    ? available
                    : (box.maxHeight * .31).clamp(96.0, 244.0);
                return Column(
                  children: [
                    if (!tiny)
                      SizedBox(height: 56, child: _toolbar(box.maxWidth)),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: SizedBox(
                          width: side ? box.maxWidth * .60 : box.maxWidth,
                          height: captionHeight,
                          child: available < 64 || tiny ? null : _captions(),
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 4 : 10),
                    SizedBox(height: 52, child: _editor(tiny)),
                    SizedBox(height: short ? 2 : 6),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(
    IconData icon,
    String tooltip,
    VoidCallback? tap, {
    String? id,
    bool active = false,
  }) {
    return IconButton.filled(
      key: id == null ? null : ValueKey('local-assistant-$id'),
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: active ? _accent : const Color(0xB8083040),
        foregroundColor: active ? _ink : Colors.white,
        disabledBackgroundColor: const Color(0x86083040),
        disabledForegroundColor: Colors.white54,
        side: BorderSide(color: active ? _accent : Colors.white24),
      ),
      icon: Icon(icon, size: 22),
      onPressed: tap,
    );
  }

  Widget _toolbar(double width) => Row(
    children: [
      _circle(Icons.arrow_back_rounded, labels.close, onClose),
      Expanded(
        child: width < 302
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  voice.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
      ),
      _circle(
        Icons.chat_bubble_outline_rounded,
        voice.labels.leave,
        onToggle,
        id: 'companion',
      ),
      if (width >= 240)
        _circle(
          muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          muted ? voice.labels.unmute : voice.labels.mute,
          onMute,
          id: 'mute',
        ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: input,
        builder: (_, value, child) => _circle(
          ongoing ? Icons.mic_rounded : Icons.mic_off_rounded,
          ongoing ? labels.stop : voice.labels.listen,
          micAction(value.text),
          id: 'mic',
          active: ongoing,
        ),
      ),
      _circle(
        Icons.settings_outlined,
        labels.configure,
        onConfigure,
        id: 'configure',
      ),
    ],
  );

  Widget _captions() {
    final l = voice.labels;
    final status = switch (phase) {
      LocalVoicePhase.listening => l.listening,
      LocalVoicePhase.thinking => l.thinking,
      LocalVoicePhase.speaking => l.speaking,
      LocalVoicePhase.unavailable => l.unavailable,
      LocalVoicePhase.idle =>
        ongoing ? voice.preparingLabel ?? l.listening : l.ready,
    };
    final failure = error != null;
    final label = actionLabel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _accent.withValues(alpha: .55)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final tall = box.maxHeight >= 170;
          final showAction = label != null && box.maxHeight >= 100;
          final showQuestion =
              tall &&
              !showAction &&
              question != null &&
              question != text &&
              !failure;
          return Padding(
            padding: EdgeInsets.fromLTRB(14, tall ? 14 : 4, 14, tall ? 10 : 4),
            child: Column(
              children: [
                if (tall || (box.maxHeight >= 100 && !showAction))
                  SizedBox(
                    height: tall ? 36 : 20,
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: failure ? Colors.amber : _accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            failure ? voice.name : status,
                            maxLines: tall ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (showQuestion)
                  SizedBox(
                    height: 22,
                    child: Text(
                      '«$question»',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ),
                Expanded(child: _subtitle()),
                if (showAction)
                  SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      key: ValueKey(
                        reply?.action == null
                            ? 'local-assistant-tour'
                            : 'local-assistant-open-action',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _ink,
                      ),
                      onPressed: onAction,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _subtitle() {
    Widget build(double value) => AssistantKaraoke(
      key: const ValueKey('local-assistant-karaoke'),
      text: error == null
          ? text
          : error == voice.labels.silent
          ? '$text\n$error'
          : error!,
      speaking: phase == LocalVoicePhase.speaking,
      progress: value,
      accent: _accent,
    );
    // Keep the subtitle viewport alive when playback ends, so it stays on
    // the last phrase while the next listening turn opens.
    return ValueListenableBuilder<double>(
      valueListenable: progress ?? const AlwaysStoppedAnimation<double>(0),
      builder: (_, value, child) => build(value),
    );
  }

  Widget _editor(bool inlineClose) {
    final listening =
        ongoing &&
        (phase == LocalVoicePhase.listening || phase == LocalVoicePhase.idle);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          if (inlineClose)
            _circle(Icons.close, labels.close, onClose)
          else
            const SizedBox(width: 18),
          Expanded(
            child: TextField(
              key: const ValueKey('local-assistant-input'),
              controller: input,
              readOnly: busy && !listening,
              onTap: listening ? onSubmit : null,
              enableSuggestions: false,
              autocorrect: false,
              enableIMEPersonalizedLearning: false,
              maxLength: 800,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textInputAction: TextInputAction.send,
              onSubmitted: busy ? null : (_) => onSubmit(),
              decoration: InputDecoration(
                hintText: labels.ask,
                hintStyle: const TextStyle(color: Colors.white70),
                counterText: '',
                border: InputBorder.none,
                isDense: true,
                filled: false,
              ),
            ),
          ),
          if (!listening || inlineClose)
            _circle(
              busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              busy ? labels.stop : labels.send,
              onSubmit,
              id: 'submit',
              active: true,
            )
          else
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Icon(Icons.graphic_eq_rounded, color: _accent),
            ),
        ],
      ),
    );
  }
}
