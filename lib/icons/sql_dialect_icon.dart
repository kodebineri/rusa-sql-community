import '../icons/compass_svg_icons.dart';
import '../models/sql_models.dart';

/// The SVG mark that identifies a database engine.
///
/// Single source of truth for every surface that shows a dialect: the
/// connection dialog's dialect chips and saved profiles, the header connection
/// pill, and the sidebar's database rows. PostgreSQL and MySQL/MariaDB use the
/// engines' published open-source marks; SQL Server uses a neutral
/// stacked-server glyph because Microsoft's mark is not redistributable — the
/// dialect is referenced descriptively, never with its vendor logo.
extension SqlDialectIcon on SqlDialect {
  String get iconSvg => switch (this) {
        SqlDialect.postgres => CompassSvgIcons.postgresql,
        SqlDialect.mysql => CompassSvgIcons.mysql,
        SqlDialect.sqlServer => CompassSvgIcons.sqlServer,
      };

  /// Screen-reader text for the mark, so the icon is not the only signal.
  String get iconSemanticLabel => '$label database';
}
