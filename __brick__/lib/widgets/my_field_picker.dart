import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:collection/collection.dart';
import '../core/extenstions/context_exp.dart';
import 'my_text_field.dart';
import 'native_drop_down.dart';


// Same public API, plus a couple of harmless extras (see state methods)

class MyFieldPicker<T> extends StatefulWidget {
  final String Function(T)? itemToString;
  final String Function(T)? valueToString;
  final String Function(T)? searchBuilder;
  final Color Function(T)? itemToColor;
  final Widget Function(T)? itemToWidget;
  final List<T> items;
  final List<T> suggestion;
  final ValueChanged<T?>? onChange;
  final T? value;
  final String? label;
  final String? placeholder;
  final bool showClearButton;
  final bool supportNull;
  final bool locked;
  final Widget? prefix;
  final Widget? prefixIcon;
  final bool hasSearch;
  final bool required;
  final bool labelInRow;
  final bool searchAutoFocus;
  final TextStyle? style;
  final Color? backgroundColor;
  final Color? headerBgColor;
  final Color? bodyBgColor;
  final TextStyle? labelStyle;
  final List<int> rowLabelRatio;
  final Widget? suffixIcon;
  final Widget? headerWidget; // (new) optional extra header in sheet

  const MyFieldPicker({
    super.key,
    this.itemToString,
    this.valueToString,
    this.searchBuilder,
    this.suffixIcon,
    this.headerBgColor,
    this.bodyBgColor,
    this.locked = false,
    this.required = false,
    this.labelInRow = false,
    this.style,
    this.backgroundColor,
    this.itemToColor,
    required this.label,
    this.placeholder,
    required this.items,
    this.onChange,
    this.suggestion = const [],
    this.labelStyle,
    this.hasSearch = true,
    this.searchAutoFocus = false,
    this.value,
    this.showClearButton = true,
    this.supportNull = true,
    this.itemToWidget,
    this.prefix,
    this.prefixIcon,
    this.rowLabelRatio = const [12, 33],
    this.headerWidget,
  });

  @override
  State<MyFieldPicker<T>> createState() => MyFieldPickerState<T>();
}

class MyFieldPickerState<T> extends State<MyFieldPicker<T>> {
  late final TextEditingController _controller;
  late final ValueNotifier<T?> _value;

  // ------ external control API ------
  T? get value => _value.value;
  void setValue(T? v, {bool notify = true}) {
    if (_value.value == v) return;
    _value.value = v;
    _controller.text = _formatValue(v);
    if (notify) widget.onChange?.call(v);
  }

  void clear({bool notify = true}) => setValue(null, notify: notify);
  Future<void> open() => _openBottomSheet();
  String textOf(T? v) => _formatValue(v);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatValue(widget.value));
    _value = ValueNotifier<T?>(widget.value);
    _value.addListener(() {
      // decouple user typing from field text — we only mirror programmatic changes
      _controller.text = _formatValue(_value.value);
      // don't call onChange here; it’s invoked in setValue() to avoid double events
      setState(() {}); // refresh the readonly display
    });
  }

  @override
  void didUpdateWidget(covariant MyFieldPicker<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!const DeepCollectionEquality().equals(oldWidget.items, widget.items)) {
      // keep selected value if it still exists, otherwise clear (optional: keep anyway)
      if (widget.value != null && !widget.items.contains(widget.value)) {
        setValue(null);
      }
    }
    if (oldWidget.value != widget.value) {
      // external value change
      setValue(widget.value, notify: false);
    }
  }

  @override
  void dispose() {
    _value.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _formatItem(T a) =>
      (widget.itemToString?.call(a) ??
          widget.valueToString?.call(a) ??
          a.toString());

  String _formatValue(T? v) =>
      v == null ? '' : (widget.valueToString?.call(v) ?? _formatItem(v));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    // Desktop: keep your branch (assumes you have MyFieldPickerDesktop)
    if (context.isDesktop) {
      return ValueListenableBuilder<T?>(
        valueListenable: _value,
        builder: (_, v, __) {
          return MyFieldPickerDesktop(
            headerBgColor: widget.headerBgColor ?? cs.surfaceContainerHighest,
            bodyBgColor: widget.bodyBgColor ?? cs.surfaceContainer,
            rowLabelRatio: widget.rowLabelRatio,
            items: widget.items,
            supportNull: widget.supportNull,
            value: v,
            hasSearch: widget.hasSearch,
            valueToString: widget.valueToString ?? widget.itemToString,
            required: widget.required,
            label: widget.label,
            itemToWidget: widget.itemToWidget,
            placeholder: widget.placeholder,
            onChange: (nv) => setValue(nv),
          );
        },
      );
    }

    // Mobile / others: read-only text field that opens bottom sheet
    return ValueListenableBuilder<T?>(
      valueListenable: _value,
      builder: (_, v, __) {
        return GestureDetector(
          onTap: widget.locked ? null : _openBottomSheet,
          behavior: HitTestBehavior.opaque,
          child: MyTextField(
            showError: false,
            headerBgColor: widget.headerBgColor ?? cs.surfaceContainer,
            bodyBgColor: widget.bodyBgColor ?? cs.surfaceContainerHighest,
            disabled: true,
            backgroundColor: widget.backgroundColor,
            labelStyle: widget.labelStyle,
            required: widget.required,
            prefix: widget.prefix,
            prefixIcon: widget.prefixIcon,
            rowLabelRatio: widget.rowLabelRatio,
            labelInRow: true,
            controller: _controller,
            borderSide: const BorderSide(color: Colors.white, width: 1),
            radius: BorderRadius.circular(8),
            label: widget.label,
            fontSize: 12,
            placeholder: widget.placeholder,
            suffixIcon: widget.suffixIcon ??
                const SizedBox(height: 25, child: Icon(Icons.arrow_drop_down, size: 20)),
          ),
        );
      },
    );
  }

  Future<void> _openBottomSheet() async {
    final selected = await showModalBottomSheet<T?>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      elevation: 2,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PickerSheetWidget<T>(
        label: widget.label ?? '',
        items: widget.items,
        suggestion: widget.suggestion,
        value: _value.value,
        hasSearch: widget.hasSearch,
        hasClear: widget.showClearButton && widget.supportNull,
        searchAutoFocus: widget.searchAutoFocus,
        itemToWidget: widget.itemToWidget,
        searchBuilder: widget.searchBuilder ?? _formatItem,
        headerWidget: widget.headerWidget,
      ),
    );

    if (selected == null && !widget.supportNull) {
      // ignore null when not supported
      return;
    }
    // Note: we treat "clear" as null
    setValue(selected);
  }
}

class PickerSheetWidget<T> extends StatefulWidget {
  final List<T> items;
  final List<T> suggestion;
  final String label;
  final bool hasSearch;
  final bool hasClear;
  final bool searchAutoFocus;
  final T? value;
  final Widget? headerWidget;
  final Widget Function(T)? itemToWidget;
  final String Function(T) searchBuilder;

  const PickerSheetWidget({
    super.key,
    required this.items,
    required this.suggestion,
    required this.label,
    required this.hasClear,
    required this.value,
    required this.searchAutoFocus,
    required this.hasSearch,
    required this.searchBuilder,
    this.headerWidget,
    this.itemToWidget,
  });

  @override
  State<PickerSheetWidget<T>> createState() => _PickerSheetWidgetState<T>();
}

class _PickerSheetWidgetState<T> extends State<PickerSheetWidget<T>> {
  final TextEditingController _searchC = TextEditingController();
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener = ItemPositionsListener.create();

  Timer? _searchDebounce;
  String _query = '';
  bool _autoPopped = false;

  @override
  void initState() {
    super.initState();
    _searchC.addListener(() {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        setState(() => _query = _searchC.text.trim().toLowerCase());
        _scrollToTopIfQuery();
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  @override
  void didUpdateWidget(covariant PickerSheetWidget<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value || oldWidget.items != widget.items) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchC.dispose();
    super.dispose();
  }

  List<T> _filterAndSort(List<T> all) {
    if (_query.isEmpty) {
      // keep original order, but suggestions will be displayed separately
      return all.where((a) => !widget.suggestion.contains(a)).toList();
    }

    int rank(T a) {
      final s = widget.searchBuilder(a).toLowerCase();
      final idx = s.indexOf(_query);
      final starts = s.split(' ').any((w) => w.startsWith(_query));
      // lower rank = higher priority
      if (starts) return 0;
      if (idx >= 0) return 1 + idx; // nearer to start is better
      return 1 << 20; // push non-matches far away (shouldn't happen due to filter)
    }

    final filtered = all
        .where((a) {
      final s = widget.searchBuilder(a).toLowerCase();
      return s.contains(_query) || s.split(' ').any((w) => w.startsWith(_query));
    })
        .toList();

    filtered.sort((a, b) {
      final ra = rank(a), rb = rank(b);
      if (ra != rb) return ra.compareTo(rb);
      // stable tiebreaker
      return widget.searchBuilder(a).compareTo(widget.searchBuilder(b));
    });

    return filtered.where((a) => !widget.suggestion.contains(a)).toList();
  }

  void _scrollToSelected() {
    if (!mounted || widget.value == null) return;
    final items = _filterAndSort(widget.items);
    final idx = items.indexOf(widget.value as T);
    if (idx < 0) return;

    if (!_itemScrollController.isAttached || _positionsListener.itemPositions.value.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
      return;
    }

    if (_listFitsInViewport(items.length)) return;
    if (_isIndexFullyVisible(idx)) return;

    _itemScrollController.scrollTo(
      index: idx,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: 0.1,
    );
  }

  void _scrollToTopIfQuery() {
    if (!mounted) return;
    if (!_itemScrollController.isAttached || _positionsListener.itemPositions.value.isEmpty) return;
    if (_listFitsInViewport(_filterAndSort(widget.items).length)) return;
    _itemScrollController.scrollTo(index: 0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut, alignment: 0.0);
  }

  bool _listFitsInViewport(int count) {
    final pos = _positionsListener.itemPositions.value;
    if (pos.isEmpty) return false;
    final first = pos.firstWhereOrNull((p) => p.index == 0);
    final last = pos.firstWhereOrNull((p) => p.index == count - 1);
    final firstOk = first != null && first.itemLeadingEdge >= 0 && first.itemTrailingEdge <= 1;
    final lastOk = last != null && last.itemLeadingEdge >= 0 && last.itemTrailingEdge <= 1;
    return firstOk && lastOk;
  }

  bool _isIndexFullyVisible(int i) {
    final pos = _positionsListener.itemPositions.value;
    return pos.any((p) => p.index == i && p.itemLeadingEdge >= 0 && p.itemTrailingEdge <= 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final filtered = _filterAndSort(widget.items);

    // Smart auto-pick when there's exactly one obvious choice
    if (!_autoPopped) {
      final sugFiltered = widget.suggestion.where((a) {
        if (_query.isEmpty) return true;
        final s = widget.searchBuilder(a).toLowerCase();
        return s.contains(_query) || s.split(' ').any((w) => w.startsWith(_query));
      }).toList();

      if (filtered.length == 1 && _query.isNotEmpty) {
        _autoPopped = true;
        Future.microtask(() => Navigator.of(context).pop(filtered.first));
      } else if (filtered.isEmpty && sugFiltered.length == 1 && _query.isNotEmpty) {
        _autoPopped = true;
        Future.microtask(() => Navigator.of(context).pop(sugFiltered.first));
      }
    }

    return SafeArea(
      child: BottomSheet(
        onClosing: () {},
        backgroundColor: cs.surfaceContainerHighest.withOpacity(0.75),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        constraints: BoxConstraints(maxHeight: context.height * 0.9),
        builder: (_) {
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  color: cs.surface,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "Pick ${widget.label}",
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (widget.hasClear)
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(null),
                          child: const Text('Clear'),
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                ),

                if (widget.headerWidget != null) widget.headerWidget!,

                // Search
                if (widget.hasSearch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                    child: CupertinoTextField(
                      controller: _searchC,
                      autofocus: widget.searchAutoFocus,
                      prefix: const Padding(
                        padding: EdgeInsets.only(left: 8.0),
                        child: Icon(Icons.search),
                      ),
                      placeholder: 'Search…',
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                  ),

                // Suggestions
                if (widget.suggestion.isNotEmpty)
                  Column(
                    children: widget.suggestion.map((s) {
                      final bg = cs.primary.withOpacity(0.08);
                      return InkWell(
                        onTap: () => Navigator.of(context).pop(s),
                        child: Container(
                          decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: cs.surface))),
                          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(child: widget.itemToWidget?.call(s) ?? Text(widget.searchBuilder(s))),
                              Text("Suggestion", style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                // List
                Expanded(
                  child: ScrollablePositionedList.builder(
                    itemScrollController: _itemScrollController,
                    itemPositionsListener: _positionsListener,
                    itemCount: filtered.length,
                    itemBuilder: (c, i) {
                      final item = filtered[i];
                      final isSelected = widget.value == item;
                      final bg = isSelected ? cs.primary.withOpacity(0.15) : cs.surfaceVariant.withOpacity(0.35);
                      return InkWell(
                        onTap: () => Navigator.of(context).pop(item),
                        child: Container(
                          decoration: BoxDecoration(
                            color: bg,
                            border: Border(bottom: BorderSide(color: cs.surface)),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(child: widget.itemToWidget?.call(item) ?? Text(widget.searchBuilder(item))),
                              if (isSelected) Icon(Icons.check, size: 18, color: cs.primary),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
