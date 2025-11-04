import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

typedef AsyncOrSyncVoidCallback = FutureOr<void> Function();
typedef DotButtonKey = GlobalKey<DotButtonState>;

class DotButton extends StatefulWidget {
  final double size;
  final AsyncOrSyncVoidCallback? onPressed;
  final AsyncOrSyncVoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final WidgetStatesController? statesController;
  final Widget? child;
  final IconData icon;
  final bool showLoading;
  final bool fade;
  final bool flat;
  final Color? color;
  final Color? backgroundColor;
  final BorderSide? border;
  final String? badge;
  final double radius;
  final double? iconSize;
  final String? tooltip;

  const DotButton({
    super.key,
    this.size = 30,
    this.radius = 5,
    this.onPressed,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.statesController,
    this.child,
    this.border,
    this.iconSize,
    this.backgroundColor,
    this.badge,
    required this.icon,
    this.showLoading = true,
    this.fade = true,
    this.flat = false,
    this.color,
    this.tooltip,
  });

  @override
  DotButtonState createState() => DotButtonState();
}

class DotButtonState extends State<DotButton> {
  bool _loading = false;
  String? _badgeOverride;

  /// Public getters for outside code
  bool get isLoading => _loading;

  String? get currentBadge => _badgeOverride ?? widget.badge;

  /// Start/stop loading from outside
  void startLoading() {
    if (!_loading && mounted) setState(() => _loading = true);
  }

  void stopLoading() {
    if (_loading && mounted) setState(() => _loading = false);
  }

  /// Update badge from outside (pass null to clear override and fall back to widget.badge)
  void setBadge(String? value) {
    if (mounted) setState(() => _badgeOverride = value);
  }

  /// Run an action and show loading while it runs.
  /// If no action is provided, it will use the widget.onPressed.
  Future<void> trigger({AsyncOrSyncVoidCallback? action}) async {
    final cb = action ?? widget.onPressed;
    if (cb == null) return;

    final result = cb();
    if (result is Future) {
      if (_loading) return;
      startLoading();
      try {
        await result;
      } finally {
        stopLoading();
      }
    }
  }

  Future<void> _handleTap() => trigger();

  Future<void> _handleLongPress() async {
    final cb = widget.onLongPress;
    if (cb == null) return;
    final result = cb();
    if (result is Future) {
      if (_loading) return;
      startLoading();
      try {
        await result;
      } finally {
        stopLoading();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final isDisabled = widget.onPressed == null && widget.onLongPress == null;
    final Color basePrimary = widget.color ?? cs.primary;

    final Color bg =
        widget.backgroundColor ??
            (widget.flat
                ? Colors.transparent
                : widget.fade
                ? basePrimary.withOpacity(0.12)
                : basePrimary);

    final Color fg = widget.fade ? (widget.color ?? cs.primary) : (widget.color ?? cs.onPrimary);
    final double iconSize = widget.iconSize ?? (widget.size * 0.6);

    final baseShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.radius), side: widget.border ?? BorderSide.none);

    final ButtonStyle baseStyle = ButtonStyle(
      shape: WidgetStatePropertyAll(baseShape),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (isDisabled) return theme.disabledColor.withOpacity(widget.flat ? 0 : 0.12);
        final pressed = states.contains(WidgetState.pressed);
        final hovered = states.contains(WidgetState.hovered);
        final factor = pressed ? 0.08 : (hovered ? 0.04 : 0);
        return Color.alphaBlend(cs.onSurface.withOpacity(factor.toDouble()), bg);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (isDisabled) return theme.disabledColor;
        return fg;
      }),
      minimumSize: const WidgetStatePropertyAll(Size.zero),
      maximumSize: const WidgetStatePropertyAll(Size.infinite),
      elevation: const WidgetStatePropertyAll(0),
    );

    final mergedStyle = baseStyle.merge(widget.style);

    Widget core = ConstrainedBox(
      constraints: BoxConstraints.tightFor(width: widget.size, height: widget.size),
      child: ElevatedButton(
        onPressed: isDisabled ? null : _handleTap,
        onLongPress: isDisabled ? null : _handleLongPress,
        onFocusChange: widget.onFocusChange,
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        statesController: widget.statesController,
        onHover: widget.onHover,
        style: mergedStyle,
        clipBehavior: Clip.antiAlias,
        child: IgnorePointer(
          ignoring: _loading && widget.showLoading,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: (_loading && widget.showLoading)
                ? SizedBox(
              key: const ValueKey('loader'),
              width: iconSize,
              height: iconSize,
              child: Center(
                child: SpinKitCircle(size: iconSize, color: fg),
              ),
            )
                : (widget.child ?? Icon(widget.icon, key: const ValueKey('icon'), size: iconSize, color: fg)),
          ),
        ),
      ),
    );

    if (widget.tooltip?.isNotEmpty == true) {
      core = Tooltip(message: widget.tooltip!, child: core);
    }

    final effectiveBadge = _badgeOverride ?? widget.badge;

    if (effectiveBadge != null) {
      core = Stack(
        clipBehavior: Clip.none,
        children: [
          const Padding(padding: EdgeInsets.all(8)),
          Positioned.fill(child: Align(child: core)),
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              label: 'Badge',
              value: effectiveBadge,
              child: Badge(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                label: Text(effectiveBadge),
                textStyle: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                backgroundColor: (widget.border?.color ?? basePrimary),
              ),
            ),
          ),
        ],
      );
    }

    return ExcludeFocus(child: core);
  }
}
