import 'package:flutter/widgets.dart';

import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_spinner.dart';

/// Shared "the server has not answered yet" placeholder.
///
/// Rows, Structure, Relations, Indexes, Triggers, Partitions, Show DDL and the
/// Query tab all use it so a pending load never looks like an empty result.
/// The wording names the [what] being fetched, so the user can tell that the
/// table is being read rather than being genuinely empty.
class TabLoadingState extends StatelessWidget {
  const TabLoadingState({
    super.key,
    required this.what,
    this.objectName,
    this.detail,
    this.compact = false,
  });

  /// Plural noun for the things being fetched, e.g. `rows`, `columns`,
  /// `indexes`, `foreign keys`, `triggers`, `partitions`, `definition`.
  final String what;

  /// Optional `schema.table` shown in the explanatory line.
  final String? objectName;

  /// Extra sentence explaining what is happening. Defaults to a sentence built
  /// from [objectName].
  final String? detail;

  /// Renders tighter, for use inside a tab that already has its own card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final density = CompassDensity.of(context);
    final explanation = detail ??
        (objectName == null
            ? 'Fetching $what from the server.'
            : 'Fetching $what for "$objectName" from the server.');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: compact ? 24.0 : 48.0,
        horizontal: 24.0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Semantics(
            label: 'Loading $what',
            liveRegion: true,
            child: SizedBox(
              width: 18.0,
              height: 18.0,
              child: CompassSpinner(
                size: compact ? 16.0 : 20.0,
                color: theme.accent,
                strokeWidth: 2.0,
              ),
            ),
          ),
          SizedBox(height: compact ? 10.0 : 14.0),
          Text(
            'Loading $what…',
            textAlign: TextAlign.center,
            style: compact
                ? CompassTypography.bodyMedium(color: theme.textSecondary)
                : CompassTypography.header(color: theme.textPrimary),
          ),
          if (!compact) ...[
            const SizedBox(height: 6.0),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420.0),
              child: Text(
                explanation,
                textAlign: TextAlign.center,
                style: CompassTypography.bodyMedium(color: theme.textMuted),
              ),
            ),
            if (density.isTouch) const SizedBox(height: 4.0),
          ],
        ],
      ),
    );
  }
}

/// Shared "there really is nothing here" placeholder.
///
/// The counterpart to [TabLoadingState]: same shape, muted tone, and it states
/// that the server answered rather than leaving the user guessing.
class TabEmptyState extends StatelessWidget {
  const TabEmptyState({
    super.key,
    required this.message,
    this.hint,
    this.compact = false,
  });

  /// Primary line, e.g. `No indexes on this table`.
  final String message;

  /// Optional second line, e.g. why there are none or what to do next.
  final String? hint;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        vertical: compact ? 20.0 : 24.0,
        horizontal: 16.0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: compact
                ? CompassTypography.caption(color: theme.textMuted)
                : CompassTypography.bodyMedium(color: theme.textSecondary),
          ),
          if (hint != null) ...[
            const SizedBox(height: 4.0),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: CompassTypography.caption(color: theme.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}
