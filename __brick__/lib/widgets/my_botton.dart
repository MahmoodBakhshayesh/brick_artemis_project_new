import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

typedef AsyncOrSyncVoidCallback = FutureOr<void> Function();

class MyButton extends StatefulWidget {
  final double height;
  final double? width;
  final double? fontSize;
  final double? iconSize;
  final double radius;

  // sync or async
  final AsyncOrSyncVoidCallback? onPressed;
  final AsyncOrSyncVoidCallback? onLongPress;

  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final FontWeight? fontWeight;
  final bool autofocus;
  final WidgetStatesController? statesController;
  final Widget? child;
  final String label;
  final bool showLoading;
  final bool fade;
  final bool flat;
  final bool iconInRight;
  final bool disabled;
  final bool reverse;
  final Color? color;     // main/primary color
  final Color? textColor; // explicit FG override
  final IconData? icon;
  final BorderSide? borderSide;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;

  /// When true, Enter/NumpadEnter triggers only if this button (or its subtree) has focus.
  final bool listenEnter;

  /// If true (default), button won't activate if it's not visible on screen.
  final bool requireVisibleToActivate;

  /// Optional tooltip (desktop/web)
  final String? tooltip;

  /// Keep the button’s content width stable while showing the loader.
  /// (Outer button stays flexible to parent constraints.)
  final bool lockSizeWhileLoading;

  const MyButton({
    super.key,
    this.height = 40,
    this.fontSize = 13,
    this.iconSize = 18,
    this.radius = 5,
    this.width,
    this.padding,
    this.onPressed,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.textColor,
    this.focusNode,
    this.borderRadius,
    this.borderSide,
    this.autofocus = false,
    this.iconInRight = false,
    this.disabled = false,
    this.statesController,
    this.showLoading = true,
    this.child,
    this.icon,
    required this.label,
    this.fade = false,
    this.flat = false,
    this.reverse = false,
    this.color,
    this.fontWeight,
    this.listenEnter = false,
    this.requireVisibleToActivate = true,
    this.tooltip,
    this.lockSizeWhileLoading = true,
  });

  @override
  State<MyButton> createState() => MyButtonState();
}

class MyButtonState extends State<MyButton> {
  bool _loading = false;
  bool _isVisible = true; // optionally managed by a parent VisibilityDetector
  late final FocusNode _internalFocusNode;

  // ---- content width locking (for loader only) ----
  final GlobalKey _contentKey = GlobalKey(); // measures the normal label/icon row
  double? _stableContentWidth;               // cached width to reuse while loading

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode;

  // ==== External control API ====
  bool get isLoading => _loading;

  Future<void> trigger({AsyncOrSyncVoidCallback? action}) async {
    if (widget.disabled) return;
    if (widget.requireVisibleToActivate && !_isVisible) return;
    final cb = action ?? widget.onPressed;
    if (cb == null) return;

    final r = cb();
    if (r is Future) {
      if (_loading) return;
      startLoading();
      try {
        await r;
      } finally {
        if (mounted) stopLoading();
      }
    }
  }

  void startLoading() {
    if (!_loading && mounted) setState(() => _loading = true);
  }

  void stopLoading() {
    if (_loading && mounted) setState(() => _loading = false);
  }

  void setVisibility(bool v) {
    if (mounted && _isVisible != v) setState(() => _isVisible = v);
  }

  // Back-compat aliases
  void triggerTap() => trigger();
  void press() => trigger();

  @override
  void initState() {
    super.initState();
    _internalFocusNode = FocusNode(debugLabel: 'MyButtonFN');
  }

  @override
  void dispose() {
    if (widget.focusNode == null) {
      _internalFocusNode.dispose();
    }
    super.dispose();
  }

  Future<void> _onTap() => trigger();

  Future<void> _onLongPress() async {
    final cb = widget.onLongPress;
    if (cb == null) return;
    final r = cb();
    if (r is Future) {
      if (_loading) return;
      startLoading();
      try {
        await r;
      } finally {
        if (mounted) stopLoading();
      }
    }
  }

  Future<void> _measureContentWidthAfterBuild() async {
    if (!mounted || !widget.lockSizeWhileLoading) return;
    await Future<void>.delayed(Duration.zero); // wait for layout
    final ctx = _contentKey.currentContext;
    final size = ctx?.size;
    if (size == null) return;
    final newW = size.width;
    if (_stableContentWidth == null || (newW - _stableContentWidth!).abs() > 0.5) {
      setState(() => _stableContentWidth = newW);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final disabled = widget.disabled || (widget.onPressed == null && widget.onLongPress == null);

    // Base colors from theme, then apply your flags
    final Color main = widget.color ?? cs.primary;
    final Color baseBg = widget.flat ? Colors.transparent : (widget.fade ? main.withOpacity(0.12) : main);
    final bool reversed = widget.reverse;

    Color bg = reversed ? Colors.transparent : baseBg;
    Color fg = reversed ? main : cs.onPrimary;

    if (widget.textColor != null) {
      fg = widget.textColor!;
    } else if (widget.fade && !reversed) {
      fg = main;
    }

    Color? borderColor = widget.borderSide?.color ?? (reversed ? main : null);

    if (disabled) {
      bg = theme.disabledColor.withOpacity(widget.flat ? 0.0 : 0.12);
      fg = theme.disabledColor;
      borderColor ??= theme.disabledColor;
    }

    final shape = RoundedRectangleBorder(
      borderRadius: widget.borderRadius ?? BorderRadius.circular(widget.radius),
      side: (widget.borderSide ?? BorderSide.none).copyWith(color: borderColor),
    );

    final ButtonStyle baseStyle = ButtonStyle(
      shape: WidgetStatePropertyAll(shape),
      padding: WidgetStatePropertyAll(widget.padding ?? const EdgeInsets.symmetric(horizontal: 10)),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      // IMPORTANT: do NOT lock width here; let parent decide.
      minimumSize: WidgetStatePropertyAll(Size(0, widget.height)),
      fixedSize: widget.width != null ? WidgetStatePropertyAll(Size(widget.width!, widget.height)) : null,
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (disabled) return bg;
        final pressed = states.contains(WidgetState.pressed);
        final hovered = states.contains(WidgetState.hovered);
        final blend = pressed ? 0.08 : (hovered ? 0.04 : 0.0);
        return Color.alphaBlend(cs.onSurface.withOpacity(blend), bg);
      }),
      foregroundColor: WidgetStatePropertyAll(fg),
      elevation: const WidgetStatePropertyAll(0),
    );

    final style = baseStyle.merge(widget.style);

    // ---- NORMAL CONTENT (measured via _contentKey) ----
    final normalContent = Padding(
      key: widget.lockSizeWhileLoading ? _contentKey : null, // only attach key if we plan to measure
      padding: const EdgeInsets.all(2.0),
      child: Row(
        mainAxisSize: MainAxisSize.min, // content's own width = label+icon, not full button
        children: [
          if (!widget.iconInRight && widget.icon != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: Icon(widget.icon, color: fg, size: widget.iconSize),
            ),
          widget.child != null
              ? Flexible(child: widget.child!)
              : Text(
            widget.label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: widget.fontSize, color: fg, fontWeight: widget.fontWeight),
          ),
          if (widget.iconInRight && widget.icon != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: Icon(widget.icon, color: fg, size: widget.iconSize),
            ),
        ],
      ),
    );

    // After we render normal content, measure it once
    if (!_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureContentWidthAfterBuild());
    }

    // ---- LOADING CONTENT (lock to measured content width) ----
    final loadingContent = SizedBox(
      width: widget.lockSizeWhileLoading ? _stableContentWidth : null,
      height: widget.iconSize,
      child: Center(
        child: SpinKitThreeBounce(color: fg, size: (widget.iconSize ?? 18)),
      ),
    );

    Widget content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) {
        // keep stack centered; prevents transient layout jumps
        return Stack(
          alignment: Alignment.center,
          children: <Widget>[
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      child: (_loading && widget.showLoading)
          ? Container(key: const ValueKey('loader'), child: loadingContent)
          : Container(key: const ValueKey('labelRow'), child: normalContent),
    );

    // OUTER BUTTON: let parent decide width; we only force height (and optional fixed width if provided)
    Widget button = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: widget.height,
        maxHeight: widget.height,
        // If you want full width by default: add minWidth: double.infinity here or wrap with SizedBox(width: double.infinity)
      ),
      child: SizedBox(
        width: widget.width, // if null, parent constraints apply
        child: ElevatedButton(
          onPressed: disabled ? null : _onTap,
          onLongPress: disabled ? null : _onLongPress,
          onFocusChange: widget.onFocusChange,
          autofocus: widget.autofocus,
          focusNode: _focusNode,
          statesController: widget.statesController,
          onHover: widget.onHover,
          style: style,
          clipBehavior: Clip.antiAlias,
          child: content,
        ),
      ),
    );

    if (widget.tooltip?.isNotEmpty == true) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }

    if (!widget.listenEnter) return button;

    // Focus-scoped Enter/NumpadEnter activation (no global conflicts)
    return Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      canRequestFocus: true,
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        },
        child: Actions(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (intent) {
                if (!Focus.of(context).hasFocus) return null;
                if (widget.requireVisibleToActivate && !_isVisible) return null;
                _onTap();
                return null;
              },
            ),
          },
          child: button,
        ),
      ),
    );
  }
}
