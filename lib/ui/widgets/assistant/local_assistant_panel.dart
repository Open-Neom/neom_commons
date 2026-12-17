import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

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

/// Short, ephemeral text chat. Only explicit user input and at most one
/// previous exchange are sent to the host's local runtime.
class LocalAssistantPanel extends StatefulWidget {
  const LocalAssistantPanel({
    super.key,
    required this.model,
    required this.labels,
    required this.start,
    required this.close,
    required this.configure,
  });

  final String? model;
  final LocalAssistantLabels labels;
  final StartLocalAssistantRequest start;
  final VoidCallback close;
  final VoidCallback configure;

  @override
  State<LocalAssistantPanel> createState() => _LocalAssistantPanelState();
}

class _LocalAssistantPanelState extends State<LocalAssistantPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <({String question, String answer})>[];
  LocalAssistantRequest? _request;
  int _revision = 0;
  String _partial = '';
  String? _error;

  String _prompt(String question) {
    final previous = _history.lastOrNull;
    final contextText = previous == null
        ? ''
        : 'User: ${previous.question}\nItzli: ${previous.answer}\n';
    // Keep small 2K-context models within budget even with multi-byte input.
    final includePrevious = utf8.encode(contextText + question).length <= 1350;
    return includePrevious && previous != null
        ? '${contextText}User: $question'
        : question;
  }

  Future<void> _send() async {
    final question = _input.text.trim();
    if (_request != null || question.isEmpty || widget.model == null) return;
    final revision = ++_revision;
    final labels = widget.labels;
    if (utf8.encode(question).length > 1350) {
      setState(() => _error = labels.error);
      return;
    }
    try {
      final request = widget.start(
        labels.instructions(widget.model!),
        _prompt(question),
        (text) {
          if (!mounted || revision != _revision) return;
          setState(() => _partial = text);
        },
      );
      if (request == null) {
        setState(() => _error = labels.busy);
        return;
      }
      setState(() {
        _error = null;
        _request = request;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      final answer = (await request.result.timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          unawaited(_cancel(request));
          throw TimeoutException('Local response timed out');
        },
      )).trim();
      if (!mounted || revision != _revision) return;
      if (answer.isEmpty) throw const FormatException('Empty local answer');
      _history.add((question: question, answer: answer));
      if (_history.length > 6) _history.removeAt(0);
      _input.clear();
    } catch (_) {
      if (mounted && revision == _revision) _error = labels.error;
    } finally {
      if (mounted && revision == _revision) {
        setState(() {
          _revision++;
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
    _revision++;
    final request = _request;
    _request = null;
    _partial = '';
    _error = null;
    if (request != null) unawaited(_cancel(request));
  }

  @override
  void dispose() {
    _stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    final colors = Theme.of(context).colorScheme;
    final ready = widget.model != null;
    final generating = _request != null;
    return Material(
      key: const ValueKey('local-assistant-panel'),
      color: colors.surface,
      elevation: 12,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.primary.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep close and submit reachable on short landscape keyboards.
          final compact = constraints.maxHeight < 180;
          final inlineClose = ready && compact;
          final close = IconButton(
            tooltip: labels.close,
            onPressed: widget.close,
            icon: const Icon(Icons.close),
          );
          final header = Row(
            children: [
              const SizedBox(width: 12),
              Icon(Icons.auto_awesome, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.model ?? 'Itzli',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (ready && !compact)
                IconButton(
                  tooltip: labels.clear,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _stop();
                    _history.clear();
                    _input.clear();
                  }),
                ),
              if (ready)
                IconButton(
                  tooltip: labels.configure,
                  onPressed: widget.configure,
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
              if (_error != null)
                Text(_error!, style: TextStyle(color: colors.error)),
              if (generating) ...[
                const LinearProgressIndicator(),
                if (_partial.isNotEmpty) _message(_partial, false),
                _message(_input.text.trim(), true),
              ],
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
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(ready ? labels.welcome : labels.setup),
              ),
            ],
          );
          return Column(
            children: [
              if (!inlineClose) ...[header, const Divider(height: 1)],
              Expanded(child: body),
              if (ready)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
                  child: Row(
                    children: [
                      if (inlineClose) close,
                      Expanded(
                        child: TextField(
                          key: const ValueKey('local-assistant-input'),
                          controller: _input,
                          readOnly: generating,
                          enableSuggestions: false,
                          autocorrect: false,
                          enableIMEPersonalizedLearning: false,
                          minLines: 1,
                          maxLines: compact ? 1 : 3,
                          maxLength: 800,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: labels.ask,
                            counterText: '',
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton.filled(
                        key: const ValueKey('local-assistant-submit'),
                        tooltip: generating ? labels.stop : labels.send,
                        onPressed: generating ? () => setState(_stop) : _send,
                        icon: Icon(
                          generating ? Icons.stop : Icons.arrow_upward,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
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
