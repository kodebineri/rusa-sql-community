import 'package:flutter/widgets.dart';

import '../icons/compass_svg_icons.dart';
import '../models/sql_models.dart';
import '../theme/compass_colors.dart';
import '../theme/compass_density.dart';
import '../theme/compass_theme.dart';
import '../theme/compass_typography.dart';
import '../utils/sql_duration.dart';
import '../utils/sql_syntax_text_controller.dart';
import 'compass_hover.dart';
import 'compass_icon_button.dart';
import 'compass_text_menu.dart';

/// SQL query bar for a table.
///
/// Editing a field only validates its text. Nothing is sent to the engine —
/// and no result is refreshed — until **Find** is pressed; at that point all
/// fragments are committed through [onChangeOptions] and [onExecute] runs.
class CompassQueryBar extends StatefulWidget {
  final SqlQueryOptions options;
  final ValueChanged<SqlQueryOptions> onChangeOptions;
  final VoidCallback onExecute;
  final VoidCallback onReset;

  /// Optional result statistics shown on the ribbon below the fields.
  final double? executionTimeMs;
  final int? totalResultsCount;
  final bool isLoading;

  /// Whether the options panel (order / offset / limit) is expanded.
  ///
  /// The state lives in the host so the root-level overflow sheet can toggle it.
  final bool isOptionsExpanded;
  final ValueChanged<bool> onToggleOptions;

  /// Opens the host's overflow action sheet.
  final VoidCallback? onOpenOverflow;

  /// Forces the touch layout on touch-primary platforms regardless of the
  /// viewport width reported by Flutter tests.
  final bool isTouch;

  const CompassQueryBar({
    super.key,
    required this.options,
    required this.onChangeOptions,
    required this.onExecute,
    required this.onReset,
    required this.isOptionsExpanded,
    required this.onToggleOptions,
    this.onOpenOverflow,
    this.isTouch = false,
    this.executionTimeMs,
    this.totalResultsCount,
    this.isLoading = false,
  });

  @override
  State<CompassQueryBar> createState() => _CompassQueryBarState();
}

class _CompassQueryBarState extends State<CompassQueryBar> {
  bool _whereError = false;

  late final SqlSyntaxTextController _whereController;
  late final TextEditingController _orderController;
  late final TextEditingController _offsetController;
  late final TextEditingController _limitController;

  final FocusNode _whereFocus = FocusNode(debugLabel: 'query-where');
  final FocusNode _orderFocus = FocusNode(debugLabel: 'query-order');
  final FocusNode _offsetFocus = FocusNode(debugLabel: 'query-offset');
  final FocusNode _limitFocus = FocusNode(debugLabel: 'query-limit');

  /// Every field needs its own link: the menu is positioned relative to the
  /// [CompositedTransformTarget] that wraps the box being edited.
  final LayerLink _whereMenuAnchor = LayerLink();
  final LayerLink _orderMenuAnchor = LayerLink();
  final LayerLink _offsetMenuAnchor = LayerLink();
  final LayerLink _limitMenuAnchor = LayerLink();

  @override
  void initState() {
    super.initState();
    _whereController = SqlSyntaxTextController(
      text: widget.options.where,
      // The real palette is assigned in build(); using the default here avoids
      // reading an InheritedWidget from initState.
      theme: const CompassTheme(child: SizedBox.shrink()),
    );
    _orderController = TextEditingController(text: widget.options.orderBy);
    _offsetController =
        TextEditingController(text: widget.options.offset.toString());
    _limitController =
        TextEditingController(text: widget.options.limit.toString());

    // Snap partial numeric entries back to the last committed value on blur.
    // Blur never commits options: only Execute does.
    _offsetFocus.addListener(() {
      if (!_offsetFocus.hasFocus) {
        _syncIfUnfocused(
            _offsetController, _offsetFocus, widget.options.offset.toString());
      }
    });
    _limitFocus.addListener(() {
      if (!_limitFocus.hasFocus) {
        _syncIfUnfocused(
            _limitController, _limitFocus, widget.options.limit.toString());
      }
    });
  }

  @override
  void didUpdateWidget(covariant CompassQueryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.options.where != oldWidget.options.where) {
      _sync(_whereController, widget.options.where);
      if (widget.options.where.trim().isEmpty && _whereError) {
        _whereError = false;
      }
    }
    if (widget.options.orderBy != oldWidget.options.orderBy) {
      _sync(_orderController, widget.options.orderBy);
    }
    if (widget.options.offset != oldWidget.options.offset) {
      _syncIfUnfocused(
          _offsetController, _offsetFocus, widget.options.offset.toString());
    }
    if (widget.options.limit != oldWidget.options.limit) {
      _syncIfUnfocused(
          _limitController, _limitFocus, widget.options.limit.toString());
    }
  }

  @override
  void dispose() {
    _whereController.dispose();
    _orderController.dispose();
    _offsetController.dispose();
    _limitController.dispose();
    _whereFocus.dispose();
    _orderFocus.dispose();
    _offsetFocus.dispose();
    _limitFocus.dispose();
    super.dispose();
  }

  void _sync(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  /// Like [_sync] but leaves a field the user is actively editing untouched.
  void _syncIfUnfocused(
      TextEditingController controller, FocusNode focus, String value) {
    if (focus.hasFocus) return;
    _sync(controller, value);
  }

  /// Cheap syntax sanity check for a SQL fragment: quotes and parentheses must
  /// be balanced. It never parses or executes the expression.
  bool _isValidFragment(String text) {
    var singleOpen = false;
    var doubleOpen = false;
    var depth = 0;
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (char == "'" && !doubleOpen) {
        if (i + 1 < text.length && text[i + 1] == "'") {
          i++;
        } else {
          singleOpen = !singleOpen;
        }
      } else if (char == '"' && !singleOpen) {
        if (i + 1 < text.length && text[i + 1] == '"') {
          i++;
        } else {
          doubleOpen = !doubleOpen;
        }
      } else if (!singleOpen && !doubleOpen) {
        if (char == '(') depth++;
        if (char == ')') depth--;
        if (depth < 0) return false;
      }
    }
    return !singleOpen && !doubleOpen && depth == 0;
  }

  void _handleWhereChange(String value) {
    final invalid = value.trim().isNotEmpty && !_isValidFragment(value);
    if (_whereError != invalid) setState(() => _whereError = invalid);
  }

  void _executeWithCurrentWhere() {
    // Commit all query options here. Typing never executes a query.
    final offset = _parseInt(_offsetController.text, fallback: 0) < 0
        ? 0
        : _parseInt(_offsetController.text, fallback: 0);
    final rawLimit = _parseInt(_limitController.text, fallback: 20);
    final limit = rawLimit < 1 ? 1 : rawLimit;
    widget.onChangeOptions(widget.options.copyWith(
      where: _whereController.text.trim(),
      columns: '*',
      orderBy: _orderController.text.trim(),
      offset: offset,
      limit: limit,
    ));
    widget.onExecute();
  }

  int _parseInt(String text, {required int fallback}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return fallback;
    return int.tryParse(trimmed) ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    _whereController.theme = theme;
    final density = CompassDensity.of(context);
    final touch = widget.isTouch || density.isTouch;

    final windowWidth = MediaQuery.maybeOf(context)?.size.width ?? 1440.0;
    final showKeyboardHint = windowWidth >= 900.0 && !touch;
    final isTiny = touch && windowWidth < 440.0;

    return Container(
      decoration: BoxDecoration(
        color: theme.bgPanel,
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      padding:
          EdgeInsets.symmetric(horizontal: 16.0, vertical: isTiny ? 6.0 : 10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (isTiny) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _buildWhereInput(theme, compact: true)),
                        const SizedBox(width: 6.0),
                        _buildFindButton(theme, density,
                            compact: true, onTap: _executeWithCurrentWhere),
                        if (widget.onOpenOverflow != null) ...[
                          const SizedBox(width: 4.0),
                          SizedBox(
                            width: density.minTapTarget,
                            height: density.minTapTarget,
                            child: Semantics(
                              button: true,
                              label: 'More query actions',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onOpenOverflow,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.bgSubtle,
                                    borderRadius: BorderRadius.circular(8.0),
                                    border: Border.all(
                                        color: theme.border, width: 1.0),
                                  ),
                                  alignment: Alignment.center,
                                  child: CompassSvg(
                                    svgString: CompassSvgIcons.moreVertical,
                                    size: 14.0,
                                    color: theme.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (widget.isOptionsExpanded) ...[
                      const SizedBox(height: 6.0),
                      _buildOptionsPanel(theme, density),
                    ],
                  ],
                );
              }

              final minInlineWidth = touch ? 700.0 : 640.0;
              final stackActions = constraints.maxWidth < minInlineWidth;
              if (stackActions) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildWhereInput(theme),
                    const SizedBox(height: 8.0),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8.0,
                      runSpacing: 8.0,
                      children: [
                        _buildOptionsButton(theme, density),
                        _buildResetButton(theme),
                        _buildFindButton(theme, density,
                            onTap: _executeWithCurrentWhere),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: _buildWhereInput(theme)),
                  const SizedBox(width: 8.0),
                  _buildOptionsButton(theme, density),
                  const SizedBox(width: 6.0),
                  _buildResetButton(theme),
                  const SizedBox(width: 8.0),
                  _buildFindButton(theme, density,
                      onTap: _executeWithCurrentWhere),
                ],
              );
            },
          ),
          if (!isTiny && widget.isOptionsExpanded) ...[
            const SizedBox(height: 10.0),
            _buildOptionsPanel(theme, density),
          ],
          if (!isTiny &&
              (widget.totalResultsCount != null ||
                  widget.executionTimeMs != null)) ...[
            const SizedBox(height: 6.0),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text('Rows: ',
                        style: CompassTypography.monoSmall(
                            color: theme.textSecondary)),
                    Text(
                      widget.isLoading
                          ? '…'
                          : '${widget.totalResultsCount ?? 0}',
                      style: CompassTypography.monoBold(
                          color: theme.textPrimary, size: 11.0),
                    ),
                    const SizedBox(width: 8.0),
                    Text('·',
                        style: CompassTypography.monoSmall(
                            color: theme.textMuted)),
                    const SizedBox(width: 8.0),
                    Text('Time: ',
                        style: CompassTypography.monoSmall(
                            color: theme.textSecondary)),
                    Text(
                      formatExecutionTime(widget.executionTimeMs ?? 0),
                      style: CompassTypography.monoBold(
                          color: theme.accent, size: 11.0),
                    ),
                  ],
                ),
                if (showKeyboardHint)
                  Text(
                    'Tip: Press Enter to find',
                    style: CompassTypography.caption(color: theme.textMuted),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOptionField({
    required CompassTheme theme,
    required String title,
    String? subtitle,
    required String placeholder,
    required TextEditingController controller,
    required FocusNode focusNode,
    required LayerLink anchorLink,
    TextInputType keyboardType = TextInputType.text,
    VoidCallback? onCommitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: CompassTypography.monoBold(
                  color: theme.textMuted, size: 10.0),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: CompassTypography.caption(color: theme.textMuted),
              ),
          ],
        ),
        const SizedBox(height: 4.0),
        CompositedTransformTarget(
          link: anchorLink,
          child: Container(
            height: 30.0,
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            decoration: BoxDecoration(
              color: theme.bgInput,
              borderRadius: BorderRadius.circular(4.0),
              border: Border.all(color: theme.border, width: 1.0),
            ),
            alignment: Alignment.centerLeft,
            child: _buildEditable(
              theme: theme,
              controller: controller,
              focusNode: focusNode,
              placeholder: placeholder,
              onChanged: (_) {},
              onSubmitted: (_) {
                onCommitted?.call();
                _executeWithCurrentWhere();
              },
              keyboardType: keyboardType,
              fontSize: 11.0,
              anchorLink: anchorLink,
            ),
          ),
        ),
      ],
    );
  }

  /// Material-free single-line editable text with a placeholder overlay.
  ///
  /// The placeholder stays in the tree (only its visibility toggles) so the
  /// [EditableText] keeps its slot when the field changes between empty and
  /// non-empty.
  Widget _buildEditable({
    required CompassTheme theme,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String placeholder,
    required ValueChanged<String> onChanged,
    required LayerLink anchorLink,
    ValueChanged<String>? onSubmitted,
    TextInputType keyboardType = TextInputType.text,
    double fontSize = 11.0,
  }) {
    final style =
        CompassTypography.monoRegular(color: theme.textPrimary, size: fontSize)
            .copyWith(fontFamily: 'JetBrains Mono');
    final density = CompassDensity.of(context);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            Visibility(
              visible: value.text.isEmpty,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: Text(
                placeholder,
                style: style.copyWith(color: theme.textMuted),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            EditableText(
              controller: controller,
              focusNode: focusNode,
              style: style,
              cursorColor: theme.accent,
              selectionColor: theme.accent.withValues(alpha: 0.4),
              backgroundCursorColor: theme.bgInput,
              keyboardType: keyboardType,
              maxLines: null,
              minLines: 1,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              onTapOutside: (event) =>
                  compassHandleTapOutside(event, focusNode),
              contextMenuBuilder: compassTextContextMenuBuilderFor(
                anchorLink,
                density: density,
              ),
            ),
          ],
        );
      },
    );
  }

  /// ORDER BY / OFFSET / LIMIT (the WHERE field lives on the main ribbon).
  ///
  /// On a phone the three secondary fields are stacked: inline they would each
  /// be ~80 px wide, which is unusable for a SQL expression.
  Widget _buildOptionsPanel(CompassTheme theme, CompassDensity density) {
    final orderField = _buildOptionField(
      theme: theme,
      title: 'ORDER BY',
      subtitle: 'e.g. created_at DESC',
      placeholder: '',
      controller: _orderController,
      focusNode: _orderFocus,
      anchorLink: _orderMenuAnchor,
    );
    final offsetField = _buildOptionField(
      theme: theme,
      title: 'OFFSET',
      subtitle: 'rows to skip',
      placeholder: '0',
      controller: _offsetController,
      focusNode: _offsetFocus,
      keyboardType: TextInputType.number,
      anchorLink: _offsetMenuAnchor,
    );
    final limitField = _buildOptionField(
      theme: theme,
      title: 'LIMIT',
      subtitle: 'max rows',
      placeholder: '20',
      controller: _limitController,
      focusNode: _limitFocus,
      keyboardType: TextInputType.number,
      anchorLink: _limitMenuAnchor,
    );

    return Container(
      padding: const EdgeInsets.only(top: 10.0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: density.isTouch || widget.isTouch
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                orderField,
                const SizedBox(height: 8.0),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: offsetField),
                    const SizedBox(width: 8.0),
                    Expanded(child: limitField),
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: orderField),
                const SizedBox(width: 8.0),
                Expanded(flex: 1, child: offsetField),
                const SizedBox(width: 8.0),
                Expanded(flex: 1, child: limitField),
              ],
            ),
    );
  }

  Widget _buildFindButton(CompassTheme theme, CompassDensity density,
      {bool compact = false, VoidCallback? onTap}) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: density.minTapTarget),
      child: CompassHover(
        onTap: onTap ?? widget.onExecute,
        semanticLabel: 'Run query',
        builder: (hovered) => Container(
          height: compact ? 34.0 : 36.0,
          padding: EdgeInsets.symmetric(horizontal: compact ? 12.0 : 20.0),
          decoration: BoxDecoration(
            color: hovered ? theme.accentHover : theme.accent,
            borderRadius: BorderRadius.circular(8.0),
            boxShadow: compact
                ? null
                : [
                    BoxShadow(
                      color: theme.accent.withValues(alpha: 0.2),
                      blurRadius: 4.0,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          alignment: Alignment.center,
          child: Text(
            'Find',
            style: CompassTypography.header(color: theme.onAccent),
          ),
        ),
      ),
    );
  }

  Widget _buildWhereInput(CompassTheme theme, {bool compact = false}) {
    return CompositedTransformTarget(
      link: _whereMenuAnchor,
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 34.0 : 36.0),
        decoration: BoxDecoration(
          color: theme.bgInput,
          borderRadius: BorderRadius.circular(8.0),
          border: Border.all(color: theme.border, width: 1.0),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: CompassSvg(
                svgString: CompassSvgIcons.search,
                size: 14.0,
                color: theme.textMuted,
              ),
            ),
            const SizedBox(width: 6.0),
            Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text(
                'WHERE',
                style: CompassTypography.monoBold(
                  color: theme.accent,
                  size: 11.0,
                ),
              ),
            ),
            const SizedBox(width: 8.0),
            Expanded(
              child: _buildEditable(
                theme: theme,
                controller: _whereController,
                focusNode: _whereFocus,
                placeholder: "status = 'active' AND year >= 2015",
                onChanged: _handleWhereChange,
                onSubmitted: (_) => _executeWithCurrentWhere(),
                fontSize: 12.0,
                anchorLink: _whereMenuAnchor,
              ),
            ),
            if (_whereError)
              const CompassSvg(
                svgString: CompassSvgIcons.activity,
                size: 14.0,
                color: CompassColors.warningAmber,
              )
            else if (widget.options.where.trim().isNotEmpty)
              CompassSvg(
                svgString: CompassSvgIcons.check,
                size: 14.0,
                color: theme.accent,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionsButton(CompassTheme theme, CompassDensity density) {
    final expanded = widget.isOptionsExpanded;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: density.minTapTarget),
      child: CompassHover(
        onTap: () => widget.onToggleOptions(!expanded),
        semanticLabel: 'Query options',
        builder: (hovered) => Container(
          height: 36.0,
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          decoration: BoxDecoration(
            color: expanded
                ? theme.greenBadgeBg
                : (hovered ? theme.bgHover : theme.bgSubtle),
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(
              color: expanded
                  ? theme.greenBadgeBorder
                  : (hovered ? theme.borderHover : theme.border),
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              CompassSvg(
                svgString: CompassSvgIcons.sliders,
                size: 14.0,
                color: expanded ? theme.accent : theme.textSecondary,
              ),
              const SizedBox(width: 6.0),
              Text(
                'Options',
                style: CompassTypography.bodyMedium(
                  color: expanded ? theme.accent : theme.textSecondary,
                ),
              ),
              const SizedBox(width: 4.0),
              CompassSvg(
                svgString: expanded
                    ? CompassSvgIcons.chevronUp
                    : CompassSvgIcons.chevronDown,
                size: 12.0,
                color: theme.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResetButton(CompassTheme theme) {
    return CompassIconButton(
      svgString: CompassSvgIcons.rotateCcw,
      onTap: widget.onReset,
      size: 14.0,
      padding: 4.0,
      boxSize: 36.0,
      borderRadius: 8.0,
      background: theme.bgSubtle,
      borderColor: theme.border,
      color: theme.textMuted,
      semanticLabel: 'Reset query',
    );
  }
}
