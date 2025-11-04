import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/legacy.dart';
import 'number_input_sheet.dart';

final globalFormValidationMode = StateProvider<bool>((ref) => false);

class MyTextField extends ConsumerStatefulWidget {
  // ---- props (kept as-is to avoid breaking) ----
  final FocusNode? focusNode;
  final FocusNode? nextFn;
  final FocusNode? prevFn;
  final TextInputType? keyboardType;
  final EdgeInsetsGeometry? padding;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final TextStyle? style;
  final TextStyle? labelStyle;
  final StrutStyle? strutStyle;
  final TextDirection? textDirection;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final bool autofocus;
  final bool readOnly;
  final String? label;
  final TextEditingController? controller;
  final String? Function(String v)? validator;
  final double? fontSize;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final List<TextInputFormatter>? inputFormatters;
  final bool isPassword;
  final ValueChanged<String>? onSubmit;
  final String? placeholder;
  final Widget? prefix;
  final Widget? prefixIcon;
  final Widget? suffix;
  final Widget? suffixIcon;
  final IconData? validationIcon;
  final ValueChanged<String>? onChanged;
  final bool showClearButton;
  final bool locked;
  final bool openNumberSheet;
  final bool showLimit;
  final bool required;
  final bool disabled;
  final bool labelInRow; // respected via layout
  final bool showError;
  final Color? validationColor;
  final Color? backgroundColor;
  final Color? headerBgColor;
  final Color? bodyBgColor;
  final BorderRadius? radius;
  final double? height;
  final double? suffixWidth;
  final BorderSide? borderSide;
  final List<int> rowLabelRatio;

  const MyTextField({
    super.key,
    this.label,
    this.headerBgColor,
    this.bodyBgColor,
    this.nextFn,
    this.rowLabelRatio = const [12, 33],
    this.validationColor,
    this.backgroundColor,
    this.prevFn,
    this.labelInRow = false,
    this.openNumberSheet = false,
    this.controller,
    this.labelStyle,
    this.focusNode,
    this.maxLength,
    this.placeholder,
    this.suffixWidth,
    this.height = 40,
    this.fontSize = 14,
    this.keyboardType,
    this.inputFormatters,
    this.onSubmit,
    this.disabled = false,
    this.showError = true,
    this.radius,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.style,
    this.strutStyle,
    this.textDirection,
    this.validationIcon,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.showClearButton = false,
    this.locked = false,
    this.showLimit = false,
    this.required = false,
    this.validator,
    this.prefix,
    this.borderSide,
    this.prefixIcon,
    this.suffixIcon,
    this.suffix,
    this.maxLines = 1,
    this.onChanged,
    this.padding,
    this.minLines,
    this.autofocus = false,
    this.isPassword = false,
    this.readOnly = false,
  });

  @override
  ConsumerState<MyTextField> createState() => MyTextFieldState();
}

class MyTextFieldState extends ConsumerState<MyTextField> {
  late final TextEditingController _controller;
  late final bool _ownsController;
  late final FocusNode _internalFocusNode;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode;

  bool _obscure = false;
  String? _errorText;
  bool _isVisible = true;
  Timer? _debounce;

  // ---------- externally callable helpers ----------
  String get text => _controller.text;
  set text(String v) => _controller.text = v;

  void focus() => FocusScope.of(context).requestFocus(_focusNode);
  void blur() => _focusNode.unfocus();

  /// run validation and update UI
  String? validateNow() => _setError(_runValidator(_controller.text));

  /// set a custom error (null to clear)
  String? setError(String? message) => _setError(message);

  /// programmatically toggle password visibility
  void toggleObscure() => setState(() => _obscure = !_obscure);

  /// parent can report visibility (if using VisibilityDetector outside)
  void setVisibility(bool isVisible) {
    if (_isVisible != isVisible) setState(() => _isVisible = isVisible);
  }

  @override
  void initState() {
    super.initState();
    _obscure = widget.isPassword;
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _internalFocusNode = FocusNode(debugLabel: 'MyTextFieldFN');

    // debounce to reduce validation churn
    _controller.addListener(_onTextChange);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onTextChange);
    if (_ownsController) _controller.dispose();
    if (widget.focusNode == null) _internalFocusNode.dispose();
    super.dispose();
  }

  // ----------------- internals -----------------
  void _onTextChange() {
    widget.onChanged?.call(_controller.text);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      _setError(_runValidator(_controller.text));
    });
    setState(() {}); // update clear button / counter / suffix enablement
  }

  String? _runValidator(String v) {
    if (widget.required && v.isEmpty) return 'Required';
    final msg = widget.validator?.call(v);
    if (msg != null && msg.isNotEmpty) return msg;
    return null;
  }

  String? _setError(String? msg, {bool force = false}) {
    if (!mounted) return msg;
    if (!force && _errorText == msg) return msg;
    setState(() => _errorText = msg);
    return msg;
  }

  Future<void> _openNumberSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => NumericInputSheet(
        label: widget.label ?? '',
        maxLength: widget.maxLength,
        onDone: (value) {
          if (value is String) {
            _controller.text = value;
            widget.onSubmit?.call(value);
          }
        },
      ),
    );
  }

  void _handleSubmitted(String v) {
    widget.onSubmit?.call(v);
    if (widget.textInputAction == TextInputAction.next && widget.nextFn != null) {
      FocusScope.of(context).requestFocus(widget.nextFn);
    } else if (widget.textInputAction == TextInputAction.previous && widget.prevFn != null) {
      FocusScope.of(context).requestFocus(widget.prevFn);
    } else {
      _focusNode.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ Move listen here (allowed for ConsumerStatefulWidget)
    ref.listen<bool>(globalFormValidationMode, (prev, next) {
      if (!mounted) return;
      _setError(_runValidator(_controller.text), force: true);
    });

    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final bgHeader = widget.headerBgColor ?? cs.surfaceContainerHighest;
    final bgBody = widget.bodyBgColor ?? cs.surfaceContainer;
    final txtColor = widget.style?.color ?? theme.textTheme.bodyMedium?.color ?? Colors.black87;
    final valColor = widget.validationColor ?? cs.error;

    final disabled = widget.disabled || widget.readOnly;
    final radius = widget.radius ?? BorderRadius.circular(8);

    final baseBorder = (widget.borderSide ?? BorderSide.none);
    final showGlobalRequiredBorder = ref.watch(globalFormValidationMode) && widget.required && _controller.text.isEmpty;

    final decoration = BoxDecoration(
      color: bgBody,
      borderRadius: radius,
      border: Border.fromBorderSide(
        showGlobalRequiredBorder ? BorderSide(color: cs.error, width: 1) : baseBorder,
      ),
    );

    final height = (widget.height ?? 40).clamp(36.0, double.infinity);

    // label cell (left)
    final labelCell = widget.label == null
        ? const SizedBox()
        : Container(
      height: height,
      alignment: Alignment.center,
      color: bgHeader,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            widget.label!,
            style: widget.labelStyle ??
                theme.textTheme.labelLarge?.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: theme.textTheme.bodyMedium?.color?.withOpacity(0.8),
                ),
          ),
          if (widget.required)
            const Padding(
              padding: EdgeInsets.only(bottom: 8.0, left: 4),
              child: Icon(Icons.star_rate_rounded, color: Colors.red, size: 8),
            ),
        ],
      ),
    );

    // suffix cluster: lock | clear | pw toggle | custom suffix/suffixIcon
    Widget? dynamicSuffix;
    if (widget.isPassword) {
      dynamicSuffix = ExcludeFocus(
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          onPressed: disabled ? null : toggleObscure,
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off, size: 18, color: txtColor.withOpacity(0.7)),
          tooltip: _obscure ? 'Show password' : 'Hide password',
        ),
      );
    } else if (widget.locked) {
      dynamicSuffix = const Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Icon(Icons.lock, size: 18),
      );
    } else if (widget.showClearButton && _controller.text.isNotEmpty && !disabled) {
      dynamicSuffix = ExcludeFocus(
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          onPressed: () {
            _controller.clear();
            widget.onChanged?.call('');
            validateNow();
          },
          icon: Icon(Icons.clear_rounded, size: 18, color: txtColor.withOpacity(0.7)),
          tooltip: 'Clear',
        ),
      );
    }

    final trailing = widget.suffixIcon ?? widget.suffix ?? dynamicSuffix;

    final field = CupertinoTextField(
      controller: _controller,
      enabled: !disabled,
      readOnly: widget.readOnly || widget.openNumberSheet,
      focusNode: _focusNode,
      maxLength: widget.maxLength,
      maxLines: _obscure ? 1 : (widget.maxLines == 0 ? null : widget.maxLines),
      minLines: widget.minLines,
      keyboardType: widget.keyboardType,
      textAlign: widget.textAlign,
      textCapitalization: widget.textCapitalization,
      textInputAction: widget.textInputAction ?? TextInputAction.done,
      style: (widget.style ?? TextStyle(fontSize: widget.fontSize, color: txtColor)),
      placeholder: widget.placeholder,
      autofocus: widget.autofocus,
      obscureText: _obscure,
      inputFormatters: widget.inputFormatters,
      onSubmitted: _handleSubmitted,
      prefix: widget.prefix,
      suffix: trailing,
      decoration: decoration,
      padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      placeholderStyle: TextStyle(color: txtColor.withOpacity(0.45), fontSize: widget.fontSize),
    );

    // error chip (only when showError)
    final errorChip = AnimatedSwitcher(
      duration: const Duration(milliseconds: 120),
      child: (widget.showError && (_errorText?.isNotEmpty ?? false))
          ? Container(
        key: const ValueKey('err'),
        height: height,
        margin: const EdgeInsets.only(left: 12),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: valColor),
          color: valColor.withOpacity(0.06),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.validationIcon != null)
              Padding(
                padding: const EdgeInsets.only(right: 4.0),
                child: Icon(widget.validationIcon!, color: valColor, size: 18),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: Text(
                _errorText!,
                style: TextStyle(color: valColor, fontSize: 10, height: 1.1),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
          ],
        ),
      )
          : const SizedBox(key: ValueKey('noerr')),
    );

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: widget.rowLabelRatio[0], child: labelCell),
        Expanded(
          flex: widget.rowLabelRatio[1],
          child: Container(
            color: bgBody,
            height: height,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Expanded(child: widget.openNumberSheet
                    ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openNumberSheet,
                  child: AbsorbPointer(absorbing: true, child: field),
                )
                    : field),
                errorChip,
              ],
            ),
          ),
        ),
      ],
    );

    final content = ClipRRect(borderRadius: radius, child: row);

    final counter = (!widget.showLimit || widget.maxLength == null)
        ? const SizedBox.shrink()
        : Padding(
      padding: const EdgeInsets.only(top: 2, right: 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          '${_controller.text.characters.length}/${widget.maxLength}',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10, color: txtColor.withOpacity(0.5)),
        ),
      ),
    );

    return Semantics(
      label: widget.label,
      textField: true,
      value: _controller.text,
      onTapHint: widget.openNumberSheet ? 'Open numeric keypad' : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [content, counter],
      ),
    );
  }
}
