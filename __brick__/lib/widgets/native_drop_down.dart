import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class MyFieldPickerDesktop<T> extends StatefulWidget {
  // Mapping / data
  final String Function(T)? itemToString;
  final String Function(T)? valueToString;
  final String Function(T)? searchBuilder;
  final Color Function(T)? itemToColor;
  final Widget Function(T)? itemToWidget;
  final List<T> items;
  final List<T> suggestion;
  final ValueChanged<T?>? onChange;
  final T? value;

  // Visuals & layout
  final String? label;
  final String? placeholder;
  final bool required;
  final List<int> rowLabelRatio;
  final double height;
  final BorderRadius? radius;
  final Color? headerBgColor;
  final Color? bodyBgColor;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final Widget? prefix;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final double? suffixWidth;
  final EdgeInsetsGeometry? valuePadding;

  // Behavior
  final bool hasSearch;
  final bool searchAutoFocus;
  final bool supportNull;
  final bool showClearButton;
  final bool locked;
  final bool disabled;

  // Validation
  final String? Function(String displayText)? validator;
  final Color? validationColor;
  final bool showError;
  final IconData? validationIcon;
  final bool validationMode;

  // Focus/open
  final bool openOnFocus;
  final FocusNode? focusNode;

  const MyFieldPickerDesktop({
    super.key,
    // mapping
    this.itemToString,
    this.valueToString,
    this.searchBuilder,
    this.itemToColor,
    this.itemToWidget,
    required this.items,
    this.onChange,
    this.value,
    this.suggestion = const [],

    // visuals
    required this.label,
    this.placeholder,
    this.rowLabelRatio = const [30, 70],
    this.height = 40,
    this.radius,
    this.headerBgColor,
    this.bodyBgColor,
    this.labelStyle,
    this.valueStyle,
    this.prefix,
    this.prefixIcon,
    this.suffixIcon,
    this.suffixWidth,
    this.valuePadding = const EdgeInsets.symmetric(horizontal: 8),

    // behavior
    this.hasSearch = true,
    this.searchAutoFocus = true,
    this.supportNull = true,
    this.showClearButton = true,
    this.locked = false,
    this.disabled = false,

    // validation
    this.required = false,
    this.validator,
    this.validationColor,
    this.showError = true,
    this.validationIcon,
    this.validationMode = false,

    // focus/open
    this.openOnFocus = true,
    this.focusNode,
  });

  @override
  State<MyFieldPickerDesktop<T>> createState() => _MyFieldPickerStateDesktop<T>();
}

class _MyFieldPickerStateDesktop<T> extends State<MyFieldPickerDesktop<T>> {
  // constants
  static const double _kMenuHeight = 300;
  static const double _kItemExtent = 40;
  static const double _kGap = 4;
  static const double _kMenuRadius = 8;
  static const Duration _kReopenCooldown = Duration(milliseconds: 250);

  // selected value & display
  late final ValueNotifier<T?> _value = ValueNotifier<T?>(widget.value);

  // search state
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final GlobalKey _searchFieldKey = GlobalKey();

  // when hasSearch == false, this node gets keyboard events
  final _overlayFocus = FocusNode(debugLabel: 'PickerOverlayFocus');

  // list scroll
  final _listScroll = ScrollController();

  // anchoring
  final _link = LayerLink();
  final _valueBoxKey = GlobalKey();
  Size _valueBoxSize = Size.zero;

  // overlay
  OverlayEntry? _entry;
  bool _open = false;

  // data
  int _highlight = -1;
  late List<T> _filtered = List<T>.from(widget.items);

  // focus for the value cell (to open on focus)
  late FocusNode _valueFocusNode;
  bool _ownsFocusNode = false;
  bool _opening = false; // guard to avoid re-entrancy when opening on focus

  // Suppress open-on-focus until this moment (prevents bounce reopen)
  DateTime? _suppressOpenUntil;

  // helpers
  String _itemToText(T item) => widget.itemToString?.call(item) ?? item.toString();
  String _valueToText(T? v) =>
      v == null ? '' : (widget.valueToString?.call(v as T) ?? _itemToText(v as T));
  String _itemToSearchText(T item) => widget.searchBuilder?.call(item) ?? _itemToText(item);

  @override
  void initState() {
    super.initState();

    _value.addListener(() {
      widget.onChange?.call(_value.value);
      if (mounted) setState(() {}); // refresh displayed text + validation box
      _rebuildOverlay(); // deferred
    });

    _ownsFocusNode = widget.focusNode == null;
    _valueFocusNode = widget.focusNode ?? FocusNode(debugLabel: 'MyFieldPickerDesktopValue');
    _valueFocusNode.addListener(_onValueFocusChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) => _measureValueBox());
  }

  @override
  void didUpdateWidget(covariant MyFieldPickerDesktop<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.value != oldWidget.value) {
      _value.value = widget.value;
    }

    if (oldWidget.focusNode != widget.focusNode) {
      _valueFocusNode.removeListener(_onValueFocusChanged);
      if (_ownsFocusNode) _valueFocusNode.dispose();
      _ownsFocusNode = widget.focusNode == null;
      _valueFocusNode = widget.focusNode ?? FocusNode(debugLabel: 'MyFieldPickerDesktopValue');
      _valueFocusNode.addListener(_onValueFocusChanged);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyFilter(_searchCtrl.text);
      _measureValueBox();
    });
  }

  @override
  void dispose() {
    _value.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _overlayFocus.dispose();
    _listScroll.dispose();

    _valueFocusNode.removeListener(_onValueFocusChanged);
    if (_ownsFocusNode) _valueFocusNode.dispose();

    _closeOverlay(restoreFocus: false);
    super.dispose();
  }

  void _measureValueBox() {
    final ctx = _valueBoxKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    setState(() => _valueBoxSize = box.size);
  }

  // === OPEN-ON-FOCUS with cooldown ===
  Future<void> _onValueFocusChanged() async {
    if (!mounted) return;
    if (!widget.openOnFocus) return;
    if (widget.locked || widget.disabled) return;

    // Cooldown guard
    final now = DateTime.now();
    if (_suppressOpenUntil != null && now.isBefore(_suppressOpenUntil!)) {
      return;
    }

    if (_valueFocusNode.hasFocus && !_opening) {
      _opening = true;
      try {
        _openOverlay();
      } finally {
        _opening = false;
      }
    }
  }

  // overlay open/close
  void _toggleOverlay() => _open ? _closeOverlay() : _openOverlay();

  void _openOverlay() {
    if (_open || widget.locked || widget.disabled) return;
    _open = true;

    _entry = OverlayEntry(
      builder: (_) {
        return Stack(
          children: [
            // dim + click-away
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeOverlay,
                child: Container(color: Colors.black.withOpacity(0.12)),
              ),
            ),
            // anchored menu below the value box
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: _kGap),
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(_kMenuRadius),
                  clipBehavior: Clip.antiAlias,
                  color: widget.bodyBgColor ?? Theme.of(context).cardColor,
                  child: SizedBox(
                    width: _valueBoxSize.width,
                    height: _kMenuHeight,
                    child: FocusTraversalGroup(child: _buildMenu()),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context, rootOverlay: true).insert(_entry!);

    // keep cached search & filter
    _applyFilter(_searchCtrl.text);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.hasSearch && widget.searchAutoFocus) {
        final ctx = _searchFieldKey.currentContext;
        if (ctx != null) {
          FocusScope.of(ctx).requestFocus(_searchFocus);
        } else {
          _searchFocus.requestFocus();
        }
        _searchCtrl.selection =
            TextSelection.fromPosition(TextPosition(offset: _searchCtrl.text.length));
      } else {
        _overlayFocus.requestFocus();
      }

      if (_filtered.isNotEmpty) {
        setState(() => _highlight = widget.supportNull ? 0 : 0);
        _ensureHighlightedVisible();
      }

      _rebuildOverlay();
    });
  }

  /// Close overlay.
  /// If [restoreFocus] is true (our case on select), focus returns to the value cell.
  /// We also set a cooldown so openOnFocus won't reopen immediately.
  void _closeOverlay({
    bool restoreFocus = true,
    bool moveFocusToNext = false,
    bool moveFocusToPrevious = false,
  }) {
    if (!_open) return;

    // Clear search on close
    _searchCtrl.clear();
    _applyFilter('');

    _entry?.remove();
    _entry = null;
    _open = false;

    if (mounted) {
      final scope = FocusScope.of(context);

      // set cooldown to prevent open-on-focus bounce
      _suppressOpenUntil = DateTime.now().add(_kReopenCooldown);

      if (moveFocusToNext) {
        final moved = scope.nextFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_valueFocusNode.hasFocus) _valueFocusNode.unfocus();
        });
      } else if (moveFocusToPrevious) {
        scope.previousFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_valueFocusNode.hasFocus) _valueFocusNode.unfocus();
        });
      } else if (restoreFocus) {
        // restore focus to self; cooldown prevents immediate reopen
        _valueFocusNode.requestFocus();
      } else {
        _valueFocusNode.unfocus();
      }
    }

    setState(() {});
  }

  // SAFE: always defer overlay rebuild
  void _rebuildOverlay() {
    if (!_open || _entry == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      _entry?.markNeedsBuild();
    });
  }

  // menu ui
  Widget _buildMenu() => Container(
    color: Colors.white,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.hasSearch) _buildSearchBar(),
        if (widget.suggestion.isNotEmpty) _buildSuggestionStrip(),
        const Divider(height: 1),
        Expanded(child: _buildListWithFocus()),
      ],
    ),
  );

  Widget _buildSearchBar() => Focus(
    onKeyEvent: (_, e) => _handleKeys(e),
    child: Container(
      height: widget.height,
      color: widget.headerBgColor ?? Theme.of(context).colorScheme.surfaceVariant,
      child: TextField(
        key: _searchFieldKey,
        focusNode: _searchFocus,
        controller: _searchCtrl,
        autofocus: widget.searchAutoFocus,
        onChanged: _applyFilter,
        decoration: const InputDecoration(
          hintText: 'Search…',
          prefixIcon: Icon(Icons.search),
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
    ),
  );

  // Wrap the list with a Focus when search is disabled so it receives key events.
  Widget _buildListWithFocus() {
    if (widget.hasSearch) return _buildList();
    return Focus(
      focusNode: _overlayFocus,
      autofocus: true,
      onKeyEvent: (_, e) => _handleKeys(e),
      child: _buildList(),
    );
  }

  Widget _buildSuggestionStrip() => Container(
    width: double.infinity,
    color: (widget.headerBgColor ?? Theme.of(context).colorScheme.surface).withOpacity(0.7),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: widget.suggestion
          .map(
            (sug) => ActionChip(
          label: Text(_itemToText(sug), overflow: TextOverflow.ellipsis),
          onPressed: () => _selectValue(sug),
        ),
      )
          .toList(),
    ),
  );

  Widget _buildList() {
    final list = _filtered;
    if (list.isEmpty) return const Center(child: Text('No results'));
    return Scrollbar(
      controller: _listScroll,
      child: ListView.builder(
        controller: _listScroll,
        padding: EdgeInsets.zero,
        itemExtent: _kItemExtent,
        itemCount: list.length + (widget.supportNull ? 1 : 0),
        itemBuilder: (context, idx) {
          if (widget.supportNull) {
            if (idx == 0) {
              final selected = _value.value == null;
              return InkWell(
                onTap: () => _selectValue(null),
                child: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  color: selected
                      ? Theme.of(context).colorScheme.primary.withOpacity(0.08)
                      : null,
                  child: const Text('— None —'),
                ),
              );
            }
            idx -= 1;
          }

          final item = list[idx];
          final hiIdx = widget.supportNull ? idx + 1 : idx;
          final hover = _highlight == hiIdx;
          final bg = widget.itemToColor?.call(item);

          return InkWell(
            onTap: () => _selectValue(item),
            onHover: (hov) {
              if (hov) setState(() => _highlight = hiIdx);
              _rebuildOverlay();
            },
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: bg ??
                  (hover ? Theme.of(context).colorScheme.primary.withOpacity(0.08) : null),
              child: widget.itemToWidget?.call(item) ??
                  Text(
                    _itemToText(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            ),
          );
        },
      ),
    );
  }

  // filter / keys / selection
  void _applyFilter(String q) {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) {
      _filtered = List<T>.from(widget.items);
    } else {
      final filter =
          (String qq, T item) => _itemToSearchText(item).toLowerCase().contains(qq);
      _filtered = widget.items.where((e) => filter(query, e)).toList();
    }

    _highlight = _filtered.isEmpty ? -1 : (widget.supportNull ? 0 : 0);
    if (mounted) setState(() {});
    if (_open) _rebuildOverlay();
    _ensureHighlightedVisible();
  }

  KeyEventResult _handleKeys(KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;

    if (k == LogicalKeyboardKey.tab) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      _closeOverlay(
        restoreFocus: true, // restore focus to this field (so traversal starts here)
        moveFocusToNext: !shift ? false : false, // we want Tab handled by FocusTraversal after restore
        moveFocusToPrevious: false,
      );
      // After closing, the focus remains here; the framework will move on Tab naturally.
      return KeyEventResult.handled;
    }

    if (k == LogicalKeyboardKey.arrowDown) {
      _moveHighlight(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _moveHighlight(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageDown) {
      _moveHighlight(8);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageUp) {
      _moveHighlight(-8);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home) {
      _jumpHighlight(false);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.end) {
      _jumpHighlight(true);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (_open) {
        _pickHighlighted(); // will close + restore focus (no reopen)
      } else {
        _openOverlay();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space) {
      if (_open) {
        _pickHighlighted(); // same as Enter
      } else {
        _openOverlay();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      _closeOverlay(restoreFocus: true); // keep focus here
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.f4) {
      _toggleOverlay();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _moveHighlight(int delta) {
    final max = _filtered.length + (widget.supportNull ? 1 : 0) - 1;
    if (max < 0) return;
    setState(() {
      if (_highlight < 0) {
        _highlight = widget.supportNull ? 0 : 0;
      } else {
        _highlight = (_highlight + delta).clamp(0, max);
      }
    });
    _ensureHighlightedVisible();
    _rebuildOverlay();
  }

  void _jumpHighlight(bool toEnd) {
    final max = _filtered.length + (widget.supportNull ? 1 : 0) - 1;
    if (max < 0) return;
    setState(() => _highlight = toEnd ? max : 0);
    _ensureHighlightedVisible();
    _rebuildOverlay();
  }

  void _ensureHighlightedVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open || !_listScroll.hasClients) return;
      try {
        final targetTop = (_highlight < 0 ? 0 : _highlight) * _kItemExtent;
        final pos = _listScroll.position;
        final viewStart = pos.pixels;
        final viewEnd = pos.pixels + pos.viewportDimension;
        if (targetTop < viewStart) {
          _listScroll.jumpTo(targetTop);
        } else if (targetTop + _kItemExtent > viewEnd) {
          _listScroll.jumpTo(targetTop - pos.viewportDimension + _kItemExtent);
        }
      } catch (_) {/* ignore */}
    });
  }

  void _pickHighlighted() {
    if (_highlight < 0) return;
    if (widget.supportNull && _highlight == 0) {
      _selectValue(null);
      return;
    }
    final idxInList = widget.supportNull ? _highlight - 1 : _highlight;
    if (idxInList < 0 || idxInList >= _filtered.length) return;
    _selectValue(_filtered[idxInList]);
  }

  void _selectValue(T? v) {
    _value.value = v;

    // Defer close & RESTORE focus here (so Tab goes to next naturally).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _closeOverlay(
        restoreFocus: true,  // keep focus here
        moveFocusToNext: false,
      );
    });
  }

  // ---- CUSTOM BOX RENDER (label + value) ----
  @override
  Widget build(BuildContext context) {
    final displayText = _valueToText(_value.value);
    final reqError = widget.required && (displayText.isEmpty) && false;
    final valMsg = widget.validator?.call(displayText) ?? '';
    final hasError = (valMsg.isNotEmpty) || reqError;
    final Color vColor = widget.validationColor ?? Colors.red;
    final bool showErrorBorder = widget.validationMode && hasError;

    final InputBorder? border = showErrorBorder
        ? OutlineInputBorder(
      borderSide: BorderSide(color: vColor),
      borderRadius: widget.radius ?? BorderRadius.circular(8),
    )
        : InputBorder.none;

    // left label cell
    final labelCell = Container(
      height: widget.height,
      color: widget.headerBgColor,
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            widget.label ?? '',
            style: widget.labelStyle ??
                const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.black87),
            overflow: TextOverflow.ellipsis,
          ),
          if (widget.required)
            const Padding(
              padding: EdgeInsets.only(bottom: 10.0, left: 3),
              child: Icon(Icons.star_rate_rounded, color: Colors.red, size: 10),
            ),
        ],
      ),
    );

    // right value cell (clickable) — anchor overlay here
    final valueCore = InkWell(
      onTap: (widget.locked || widget.disabled) ? null : _toggleOverlay,
      child: Container(
        height: widget.height,
        alignment: Alignment.center,
        padding: widget.valuePadding,
        child: InputDecorator(
          decoration: InputDecoration(
            isDense: true,
            border: border,
            enabledBorder: border,
            disabledBorder: border,
            prefixIcon: widget.prefixIcon,
            suffixIconConstraints: BoxConstraints(
              maxWidth: widget.suffixWidth ?? 200,
              maxHeight: widget.height,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showClearButton &&
                    _value.value != null &&
                    !widget.locked &&
                    !widget.disabled)
                  IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close),
                    onPressed: () => _selectValue(null),
                  ),
                widget.suffixIcon ??
                    Icon(_open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
              ],
            ),
          ),
          child: Container(
            alignment: Alignment.centerLeft,
            height: widget.height,
            child: Row(
              children: [
                if (widget.prefix != null) widget.prefix!,
                if (widget.prefixIcon != null) const SizedBox(width: 6),
                Expanded(
                  child: (widget.value != null && widget.valueToString != null)
                      ? Text(displayText, overflow: TextOverflow.ellipsis)
                      : (widget.value != null && widget.itemToWidget != null)
                      ? widget.itemToWidget!(widget.value as T)
                      : Text(
                    displayText.isEmpty ? (widget.placeholder ?? '') : displayText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: (displayText.isEmpty
                        ? (widget.valueStyle ??
                        const TextStyle(fontSize: 13, color: Colors.black54))
                        .copyWith(color: Colors.black45)
                        : widget.valueStyle ??
                        const TextStyle(fontSize: 13, color: Colors.black))
                        .copyWith(height: 1.1),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // focus + keyboard shortcuts on the value cell
    final valueCell = CompositedTransformTarget(
      key: _valueBoxKey,
      link: _link,
      child: Focus(
        focusNode: _valueFocusNode,
        canRequestFocus: !widget.disabled && !widget.locked,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent) return KeyEventResult.ignored;
          final k = e.logicalKey;
          if (k == LogicalKeyboardKey.enter ||
              k == LogicalKeyboardKey.numpadEnter ||
              k == LogicalKeyboardKey.space ||
              k == LogicalKeyboardKey.f4) {
            if (!widget.disabled && !widget.locked) {
              _toggleOverlay();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.f4): ActivateIntent(),
          },
          child: Actions(
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  if (!widget.disabled && !widget.locked) {
                    _toggleOverlay();
                  }
                  return null;
                },
              ),
            },
            child: valueCore,
          ),
        ),
      ),
    );

    // optional validation bubble
    final validationBubble = (widget.showError && hasError)
        ? Container(
      height: widget.height,
      margin: const EdgeInsets.only(left: 12),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: vColor),
        color: vColor.withOpacity(0.06),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.validationIcon != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(widget.validationIcon, color: vColor, size: 18),
            ),
          Text(
            valMsg.isNotEmpty ? valMsg : (reqError ? 'Required' : ''),
            style: TextStyle(color: vColor, fontSize: 10, height: 1),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    )
        : const SizedBox.shrink();

    final labelFlex = widget.rowLabelRatio.isNotEmpty ? widget.rowLabelRatio[0] : 12;
    final valueFlex = (widget.rowLabelRatio.length > 1 ? widget.rowLabelRatio[1] : 33);

    return ClipRRect(
      borderRadius: widget.radius ?? BorderRadius.circular(5),
      child: Container(
        height: widget.height,
        color: widget.bodyBgColor,
        alignment: Alignment.center,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: labelFlex, child: labelCell),
            Expanded(
              flex: valueFlex,
              child: Row(
                children: [
                  Expanded(child: valueCell),
                  validationBubble,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
