import 'package:flutter/material.dart';

/// The shared assistant tab. Its host positions it at the chosen screen edge
/// and persists the position on [onDockChanged] when a drag ends.
class AssistantEdgeHandle extends StatefulWidget {
  const AssistantEdgeHandle({
    super.key,
    required this.dockLeft,
    required this.tucked,
    required this.verticalRatio,
    required this.onVerticalRatioChanged,
    required this.onDockChanged,
    required this.onTap,
    required this.onDoubleTap,
    required this.accentColor,
    required this.surfaceColor,
    required this.semanticLabel,
    this.assetPath,
    this.bubble,
    this.unread = 0,
    this.animate = true,
  });

  final bool dockLeft;
  final bool tucked;

  /// Normalized distance from the bottom of the usable viewport.
  final double verticalRatio;
  final ValueChanged<double> onVerticalRatioChanged;
  final void Function({required bool onLeft, required double verticalRatio})
  onDockChanged;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final Color accentColor;
  final Color surfaceColor;
  final String semanticLabel;
  final String? assetPath;

  /// An independently animated companion replaces both tab and pill artwork.
  /// The shared handle still owns hit testing, docking and accessibility.
  final Widget? bubble;
  final int unread;
  final bool animate;

  @override
  State<AssistantEdgeHandle> createState() => _AssistantEdgeHandleState();
}

class _AssistantEdgeHandleState extends State<AssistantEdgeHandle>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulse;
  bool _isDragging = false;
  double _lastGlobalDx = 0;
  double _dragStartDx = 0;
  double _dragRatio = 0;

  @override
  void initState() {
    super.initState();
    if (widget.animate) _startPulse();
  }

  void _startPulse() {
    _pulse ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _pulse!.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(AssistantEdgeHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate == widget.animate) return;
    if (widget.animate) {
      _startPulse();
    } else {
      _pulse?.stop();
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final usableHeight = (viewport.height - 160.0).clamp(
      120.0,
      double.infinity,
    );
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        onPanStart: (details) {
          _dragStartDx = _lastGlobalDx = details.globalPosition.dx;
          _dragRatio = widget.verticalRatio;
          setState(() => _isDragging = true);
        },
        onPanUpdate: (details) {
          _lastGlobalDx = details.globalPosition.dx;
          _dragRatio = (_dragRatio - details.delta.dy / usableHeight).clamp(
            0.08,
            0.88,
          );
          widget.onVerticalRatioChanged(_dragRatio);
        },
        onPanEnd: (_) {
          widget.onDockChanged(
            onLeft: _lastGlobalDx < viewport.width / 2,
            verticalRatio: _dragRatio,
          );
          setState(() => _isDragging = false);
        },
        onPanCancel: () => setState(() => _isDragging = false),
        child: widget.bubble != null
            ? Transform.translate(
                offset: Offset(
                  _isDragging ? _lastGlobalDx - _dragStartDx : 0,
                  0,
                ),
                child: ExcludeSemantics(child: widget.bubble!),
              )
            : widget.animate
            ? AnimatedScale(
                scale: _isDragging ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 120),
                child: AnimatedBuilder(
                  animation: _pulse!,
                  builder: (_, _) =>
                      _handle(Curves.easeInOut.transform(_pulse!.value)),
                ),
              )
            : _handle(0),
      ),
    );
  }

  Widget _handle(double glow) => widget.tucked
      ? _buildTuckedTab(
          accentFg: widget.accentColor,
          dockLeft: widget.dockLeft,
          glow: glow,
          unread: widget.unread,
        )
      : _buildCompactPill(
          accentFg: widget.accentColor,
          glow: glow,
          unread: widget.unread,
        );

  Widget _icon(double glow, {required bool tucked}) {
    final fallback = Icon(
      Icons.auto_awesome,
      size: tucked ? 16 : 20,
      color: widget.accentColor,
    );
    final path = widget.assetPath;
    if (path == null || path.isEmpty) return fallback;
    return Image.asset(
      path,
      width: tucked ? 19 : null,
      height: tucked ? 19 : null,
      fit: BoxFit.contain,
      color: Colors.white.withValues(
        alpha: tucked ? 0.88 + 0.12 * glow : 0.9 + 0.1 * glow,
      ),
      colorBlendMode: BlendMode.modulate,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  /// 30×58 edge tab flush against the left or right viewport edge.
  Widget _buildTuckedTab({
    required Color accentFg,
    required bool dockLeft,
    required double glow,
    required int unread,
  }) {
    final radius = dockLeft
        ? const BorderRadius.only(
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
          )
        : const BorderRadius.only(
            topLeft: Radius.circular(16),
            bottomLeft: Radius.circular(16),
          );

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 30,
          height: 58,
          decoration: BoxDecoration(
            color: widget.surfaceColor.withValues(
              alpha: _isDragging ? 0.96 : 0.88,
            ),
            borderRadius: radius,
            border: Border.all(
              color: accentFg.withValues(alpha: 0.45 + 0.3 * glow),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 8 + 3 * glow,
                offset: Offset(dockLeft ? 2 : -2, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 12,
                height: 2,
                margin: const EdgeInsets.only(bottom: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              _icon(glow, tucked: true),
              const SizedBox(height: 4),
              Icon(
                dockLeft ? Icons.chevron_right : Icons.chevron_left,
                size: 12,
                color: accentFg.withValues(alpha: 0.9),
              ),
            ],
          ),
        ),
        if (unread > 0)
          Positioned(
            top: -3,
            left: dockLeft ? null : -3,
            right: dockLeft ? -3 : null,
            child: _buildUnreadDot(unread),
          ),
      ],
    );
  }

  /// Compact 48×48 circular pill (accessible via double-tap on edge tab).
  Widget _buildCompactPill({
    required Color accentFg,
    required double glow,
    required int unread,
  }) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.surfaceColor.withValues(alpha: 0.92),
            border: Border.all(
              color: accentFg.withValues(alpha: 0.45 + 0.3 * glow),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 10 + 4 * glow,
                spreadRadius: 1,
              ),
            ],
          ),
          padding: const EdgeInsets.all(7),
          child: _icon(glow, tucked: false),
        ),
        if (unread > 0)
          Positioned(top: 0, right: 0, child: _buildUnreadDot(unread)),
      ],
    );
  }

  Widget _buildUnreadDot(int unread) {
    return Container(
      width: 16,
      height: 16,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.redAccent,
      ),
      alignment: Alignment.center,
      child: Text(
        unread > 9 ? '9+' : '$unread',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
