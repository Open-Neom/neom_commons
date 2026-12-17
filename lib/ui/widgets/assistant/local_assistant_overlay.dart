import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:neom_core/utils/assistant_overlay_registry.dart';

import 'assistant_edge_handle.dart';
import 'local_assistant_panel.dart';

export 'local_assistant_panel.dart'
    show
        LocalAssistantLabels,
        LocalAssistantRequest,
        StartLocalAssistantRequest;

/// Observe the actual top route, including unnamed Flutter dialogs and sheets.
class AssistantRouteObserver extends NavigatorObserver {
  final _page = ValueNotifier<PageRoute<dynamic>?>(null);

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (topRoute.isCurrent) {
        _page.value = topRoute is PageRoute ? topRoute : null;
      }
    });
  }
}

/// Lightweight sibling of the full SAIA overlay for local-only hosts. Place
/// above the navigator in a Stack, outside any application gesture listeners.
/// Only the handle or the visible panel participates in hit testing.
class LocalAssistantOverlay extends StatefulWidget {
  const LocalAssistantOverlay({
    super.key,
    required this.routes,
    required this.labels,
    required this.activeModel,
    required this.start,
    required this.configure,
    this.excludedRoutes = const {},
    this.assetPath,
  });

  final AssistantRouteObserver routes;
  final LocalAssistantLabels labels;
  final ValueGetter<String?> activeModel;
  final StartLocalAssistantRequest start;
  final VoidCallback configure;
  final Set<String> excludedRoutes;
  final String? assetPath;

  @override
  State<LocalAssistantOverlay> createState() => _LocalAssistantOverlayState();
}

class _LocalAssistantOverlayState extends State<LocalAssistantOverlay> {
  bool _left = false;
  bool _tucked = true;
  double _ratio = 0.68;
  ChildBackButtonDispatcher? _back;
  bool _visible = false;
  String? _model;

  @override
  void initState() {
    super.initState();
    widget.routes._page.addListener(_close);
  }

  @override
  void didUpdateWidget(LocalAssistantOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routes != widget.routes) {
      oldWidget.routes._page.removeListener(_close);
      widget.routes._page.addListener(_close);
      _close();
    }
  }

  void _open(PageRoute<dynamic> route) {
    if (!route.isCurrent || _visible) return;
    _model = widget.activeModel();
    // SINT owns a declarative page stack. Handle Back before the page's
    // PopScope or tab selection without mutating that stack.
    _back =
        Router.maybeOf(route.navigator!.context)?.backButtonDispatcher
            ?.createChildBackButtonDispatcher()
          ?..addCallback(_handleBack)
          ..takePriority();
    setState(() => _visible = true);
    AssistantOverlayRegistry.setOpen(true);
  }

  Future<bool> _handleBack() async {
    if (!_visible || widget.routes._page.value?.isCurrent != true) return false;
    _close();
    return true;
  }

  void _detach() {
    _back?.removeCallback(_handleBack);
    _back = null;
    _visible = false;
    AssistantOverlayRegistry.setOpen(false);
  }

  void _close() {
    if (_visible) setState(_detach);
  }

  @override
  void dispose() {
    widget.routes._page.removeListener(_close);
    if (_visible) _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.routes._page,
      builder: (context, page, _) {
        final path = page?.settings.name?.split('?').first ?? '';
        if (page == null ||
            widget.excludedRoutes.any(
              (prefix) => path == prefix || path.startsWith('$prefix/'),
            )) {
          return const SizedBox.shrink();
        }
        final mq = MediaQuery.of(context);
        final wide = mq.size.width > 600;
        final colors = Theme.of(context).colorScheme;
        if (!_visible) {
          if (mq.viewInsets.bottom > 0) return const SizedBox.shrink();
          final height = _tucked ? 58.0 : 48.0;
          final bottom = mq.padding.bottom + (wide ? 32 : 92);
          final range = mq.size.height - mq.padding.top - 68 - bottom - height;
          if (range < 0) return const SizedBox.shrink();
          final edge = _tucked ? 0.0 : 8.0;
          return Positioned(
            left: _left ? mq.padding.left + edge : null,
            right: _left ? null : mq.padding.right + edge,
            bottom: bottom + _ratio * range,
            width: _tucked ? 30 : 48,
            height: height,
            child: AssistantEdgeHandle(
              semanticLabel: widget.labels.ask,
              assetPath: widget.assetPath,
              accentColor: colors.primary,
              surfaceColor: colors.surface,
              animate: false,
              dockLeft: _left,
              tucked: _tucked,
              verticalRatio: _ratio,
              onTap: () => _open(page),
              onDoubleTap: () => setState(() => _tucked = !_tucked),
              onVerticalRatioChanged: (value) => setState(() => _ratio = value),
              onDockChanged: ({required onLeft, required verticalRatio}) {
                setState(() {
                  _left = onLeft;
                  _ratio = verticalRatio;
                });
              },
            ),
          );
        }
        final bottom = math.max(mq.viewInsets.bottom, mq.padding.bottom) + 10;
        final width = math.min(
          388.0,
          mq.size.width - mq.padding.horizontal - 20,
        );
        final desiredHeight = wide ? 560.0 : mq.size.height * 0.72;
        final height = math.min(
          _model == null ? math.min(280.0, desiredHeight) : desiredHeight,
          mq.size.height - mq.padding.top - bottom - 10,
        );
        final inset = wide
            ? 16.0
            : (mq.size.width - mq.padding.horizontal - width) / 2;
        return Positioned(
          left: _left ? mq.padding.left + inset : null,
          right: _left ? null : mq.padding.right + inset,
          bottom: bottom,
          width: math.max(0, width),
          height: math.max(0, height),
          child: Overlay.wrap(
            child: LocalAssistantPanel(
              model: _model,
              labels: widget.labels,
              start: widget.start,
              close: _close,
              configure: () {
                _close();
                widget.configure();
              },
            ),
          ),
        );
      },
    );
  }
}
