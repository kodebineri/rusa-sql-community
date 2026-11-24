import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_syntax_text_controller.dart';
import '../modals/compass_modal.dart';

/// "Show DDL" tab for a SQL table or view.
///
/// Tables show a read-only `CREATE TABLE` script generated from their columns
/// and indexes (schema changes are made from the Structure and Indexes tabs);
/// views show the read-only `CREATE OR REPLACE VIEW` statement loaded from the
/// server catalog.
class ShowDdlView extends StatefulWidget {
  final String dbName;
  final String schemaName;
  final String objectName;
  final String ddl;
  final bool isView;

  /// Label used in the heading and description, e.g. `Function`.
  ///
  /// Defaults to `Table` / `View` based on [isView].
  final String? objectLabel;

  /// Icon override for the heading (defaults to the table/view icons).
  final String? iconSvg;

  /// Opens the displayed statement in the Query tab instead of the DDL editor.
  final ValueChanged<String>? onOpenInQuery;

  /// Re-fetches a view definition from the server.
  final VoidCallback? onReload;

  /// True while the definition is being fetched.
  final bool isLoading;

  const ShowDdlView({
    super.key,
    required this.dbName,
    required this.schemaName,
    required this.objectName,
    required this.ddl,
    this.isView = false,
    this.objectLabel,
    this.iconSvg,
    this.onOpenInQuery,
    this.onReload,
    this.isLoading = false,
  });

  @override
  State<ShowDdlView> createState() => _ShowDdlViewState();
}

class _ShowDdlViewState extends State<ShowDdlView> {
  /// SQL-coloured like the Query tab, so keys, strings and comments in the
  /// generated script read the same way.
  late final SqlSyntaxTextController _controller = SqlSyntaxTextController(
    text: widget.ddl,
    // Replaced with the active palette in build(); reading it here would touch
    // an InheritedWidget before initState.
    theme: const CompassTheme(child: SizedBox.shrink()),
  );

  String? _error;
  String? _success;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void didUpdateWidget(covariant ShowDdlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ddl != widget.ddl && _controller.text != widget.ddl) {
      _controller.text = widget.ddl;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copyDdl() async {
    try {
      await Clipboard.setData(ClipboardData(text: _controller.text));
      setState(() {
        _error = null;
        _success = 'DDL copied to clipboard.';
      });
    } catch (error) {
      setState(() {
        _error = 'Could not copy DDL: $error';
        _success = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _controller.theme = _theme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final heading = Row(
                children: [
                  CompassSvg(
                    svgString: widget.iconSvg ??
                        (widget.isView
                            ? CompassSvgIcons.eye
                            : CompassSvgIcons.table),
                    size: 15.0,
                    color: widget.isView
                        ? CompassColors.warningAmber
                        : _theme.textMuted,
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      '${widget.objectLabel ?? (widget.isView ? 'View' : 'Table')} '
                      'DDL — '
                      '${widget.dbName}.${widget.schemaName}.${widget.objectName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          CompassTypography.header(color: _theme.textPrimary),
                    ),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: 8.0,
                runSpacing: 8.0,
                children: [
                  if (widget.onOpenInQuery != null)
                    CompassSecondaryButton(
                      label: 'Open in Query',
                      iconSvg: CompassSvgIcons.code,
                      onTap: () => widget.onOpenInQuery!(_controller.text),
                    ),
                  if (widget.onReload != null)
                    CompassSecondaryButton(
                      label: 'Reload',
                      iconSvg: CompassSvgIcons.rotateCcw,
                      onTap: widget.isLoading ? null : widget.onReload,
                    ),
                  CompassSecondaryButton(
                    label: 'Copy DDL',
                    iconSvg: CompassSvgIcons.copy,
                    onTap: _copyDdl,
                  ),
                ],
              );
              if (constraints.maxWidth < 560.0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading,
                    const SizedBox(height: 10.0),
                    actions,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12.0),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 6.0),
          Text(
            widget.isLoading
                ? 'Loading the definition from the server…'
                : widget.isView
                    ? 'This is the ${widget.objectLabel?.toLowerCase() ?? 'view'}\'s '
                        'CREATE statement, read from the server catalog. Copy '
                        'it or open it in the Query tab to change it.'
                    : 'This statement is generated from the current columns '
                        'and indexes. Use the Structure and Indexes tabs to '
                        'change the table.',
            style: CompassTypography.caption(color: _theme.textMuted),
          ),
          const SizedBox(height: 12.0),
          CompassInput(
            controller: _controller,
            mono: true,
            readOnly: true,
            maxLines: 24,
            minLines: 10,
            minLinesAuto: false,
            placeholder: widget.objectLabel == 'Function'
                ? 'CREATE FUNCTION function_name()\nRETURNS trigger AS \$\$ ... \$\$;'
                : widget.isView
                    ? 'CREATE VIEW view_name AS\nSELECT ... FROM ...;'
                    : 'CREATE TABLE table_name (\n  ...\n);',
          ),
          if (_error != null) ...[
            const SizedBox(height: 12.0),
            CompassErrorBanner(message: _error!),
          ],
          if (_success != null) ...[
            const SizedBox(height: 12.0),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
              decoration: BoxDecoration(
                color: _theme.greenBadgeBg,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: _theme.greenBadgeBorder, width: 1.0),
              ),
              child: Row(
                children: [
                  CompassSvg(
                    svgString: CompassSvgIcons.check,
                    size: 16.0,
                    color: _theme.accent,
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      _success!,
                      style: CompassTypography.bodyMedium(color: _theme.accent),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
