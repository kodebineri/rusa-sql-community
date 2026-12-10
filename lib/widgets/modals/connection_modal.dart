import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../icons/sql_dialect_icon.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_hover.dart';
import '../compass_icon_button.dart';
import 'compass_modal.dart';

/// SQL connection dialog: pick a dialect, type a connection URI or fill in the
/// advanced form, test it, then connect. Saved profiles can be reconnected,
/// edited in place, or removed.
///
/// It deliberately does not use `CompassModalShell`: like the confirmation
/// dialog it owns a fixed-width `Positioned.fill` overlay, matching the
/// desktop connection dialog it replaced.
class ConnectionModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  /// Profiles saved by the user, including legacy entries kept for cleanup.
  final List<SqlConnectionProfile> savedConnections;

  /// Opens a connection. Returns `null` on success or a human-readable error
  /// message when the server could not be reached or authenticated.
  final Future<String?> Function(SqlConnectionProfile profile) onConnect;

  final ValueChanged<SqlConnectionProfile> onSaveConnection;
  final ValueChanged<String> onDeleteConnection;

  /// Opens the bundled offline sample databases instead of a live server.
  final VoidCallback onConnectSampleData;

  /// Tests the connection without saving or navigating. Returns `null` on
  /// success or a human-readable error message on failure.
  final Future<String?> Function(SqlConnectionProfile profile)?
      onTestConnection;

  const ConnectionModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.savedConnections,
    required this.onConnect,
    required this.onSaveConnection,
    required this.onDeleteConnection,
    required this.onConnectSampleData,
    this.onTestConnection,
  });

  @override
  State<ConnectionModal> createState() => _ConnectionModalState();
}

class _ConnectionModalState extends State<ConnectionModal> {
  CompassTheme get _theme => CompassTheme.of(context);

  static const List<String> _sslModes = ['disable', 'prefer', 'require'];

  late final TextEditingController _uriController;
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _databaseController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;

  late final TextEditingController _sshHostController;
  late final TextEditingController _sshPortController;
  late final TextEditingController _sshUserController;
  late final TextEditingController _sshPasswordController;
  late final TextEditingController _sshKeyPathController;
  late final TextEditingController _sshPassphraseController;

  SqlDialect _dialect = SqlDialect.postgres;
  String _sslMode = 'require';

  /// SSH jump host settings for the profile being edited.
  bool _useSsh = false;
  bool _sshUsePrivateKey = false;

  /// True while the OS file picker for the private key is open.
  bool _isPickingSshKey = false;

  bool _showAdvanced = false;
  bool _syncingUri = false;
  bool _isConnecting = false;
  bool _isTesting = false;
  String? _connectError;
  String? _testMessage;

  /// Briefly true after the URI is copied, so the icon can show a check.
  bool _uriCopied = false;

  /// Saved profile currently being edited. Saving keeps its id and updates it
  /// in place instead of adding a duplicate entry.
  String? _editingId;
  String? _editingName;

  @override
  void initState() {
    super.initState();
    _uriController = TextEditingController();
    _nameController = TextEditingController();
    _hostController = TextEditingController();
    _portController = TextEditingController();
    _databaseController = TextEditingController();
    _usernameController = TextEditingController();
    _passwordController = TextEditingController();
    _sshHostController = TextEditingController();
    _sshPortController = TextEditingController();
    _sshUserController = TextEditingController();
    _sshPasswordController = TextEditingController();
    _sshKeyPathController = TextEditingController();
    _sshPassphraseController = TextEditingController();
    _resetFields();
    _wireAdvancedSync();
  }

  void _resetFields() {
    _syncingUri = true;
    _dialect = SqlDialect.postgres;
    _nameController.text = 'Local PostgreSQL';
    _hostController.text = 'localhost';
    _portController.text = '${SqlDialect.postgres.defaultPort}';
    _databaseController.text = 'postgres';
    _usernameController.text = '';
    _passwordController.text = '';
    _sslMode = 'require';
    _useSsh = false;
    _sshUsePrivateKey = false;
    _sshHostController.text = '';
    _sshPortController.text = '22';
    _sshUserController.text = '';
    _sshPasswordController.text = '';
    _sshKeyPathController.text = '';
    _sshPassphraseController.text = '';
    _isPickingSshKey = false;
    _uriController.text = _composeUri();
    _showAdvanced = false;
    _isConnecting = false;
    _isTesting = false;
    _connectError = null;
    _testMessage = null;
    _uriCopied = false;
    _editingId = null;
    _editingName = null;
    _syncingUri = false;
  }

  @override
  void didUpdateWidget(covariant ConnectionModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A closed dialog is not mounted in the React original, so a fresh open
    // starts from the default form again.
    if (widget.isOpen && !oldWidget.isOpen) {
      setState(_resetFields);
    }
  }

  @override
  void dispose() {
    _uriController.dispose();
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _databaseController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _sshHostController.dispose();
    _sshPortController.dispose();
    _sshUserController.dispose();
    _sshPasswordController.dispose();
    _sshKeyPathController.dispose();
    _sshPassphraseController.dispose();
    super.dispose();
  }

  /// Keeps the URI in sync while the advanced fields are edited, so the user
  /// always sees the connection string that will actually be used.
  void _wireAdvancedSync() {
    for (final controller in [
      _hostController,
      _portController,
      _databaseController,
      _usernameController,
      _passwordController,
    ]) {
      controller.addListener(_syncUriFromAdvanced);
    }
  }

  String _composeUri() {
    final host = _hostController.text.trim().isEmpty
        ? 'localhost'
        : _hostController.text.trim();
    final port =
        int.tryParse(_portController.text.trim()) ?? _dialect.defaultPort;
    return SqlConnectionProfile.composeUri(
      dialect: _dialect,
      host: host,
      port: port,
      database: _databaseController.text.trim(),
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      sslMode: _sslMode,
    );
  }

  void _syncUriFromAdvanced() {
    if (_syncingUri) return;
    final composed = _composeUri();
    _syncingUri = true;
    _uriController.value = TextEditingValue(
      text: composed,
      selection: TextSelection.collapsed(offset: composed.length),
    );
    _syncingUri = false;
    if (mounted) setState(() {});
  }

  /// Form ← URI: parse whatever the user typed into the advanced fields.
  void _onUriChanged(String value) {
    if (_syncingUri) return;
    final parsed = SqlConnectionProfile.parse(
      value.trim().isEmpty ? _composeUri() : value,
    );
    _syncingUri = true;
    _dialect = parsed.dialect;
    _hostController.text = parsed.host;
    _portController.text = '${parsed.port}';
    _databaseController.text = parsed.database;
    _usernameController.text = parsed.username;
    _passwordController.text = parsed.password;
    _sslMode = parsed.sslMode;
    _syncingUri = false;
    setState(() {});
  }

  String _effectiveUri() {
    final typed = _uriController.text.trim();
    return typed.isEmpty ? _composeUri() : typed;
  }

  static String _defaultNameFor(SqlDialect dialect) => switch (dialect) {
        SqlDialect.postgres => 'Local PostgreSQL',
        SqlDialect.mysql => 'Local MySQL / MariaDB',
        SqlDialect.sqlServer => 'Local SQL Server',
      };

  void _selectDialect(SqlDialect dialect) {
    if (_isConnecting) return;
    final previousDefault = _defaultNameFor(_dialect);
    final keepName = _nameController.text.trim().isNotEmpty &&
        _nameController.text.trim() != previousDefault;
    setState(() {
      _syncingUri = true;
      _dialect = dialect;
      if (!keepName) _nameController.text = _defaultNameFor(dialect);
      _hostController.text = 'localhost';
      _portController.text = '${dialect.defaultPort}';
      _databaseController.text = dialect.defaultDatabase;
      _sslMode = 'require';
      _uriController.text = _composeUri();
      _connectError = null;
      _testMessage = null;
      _syncingUri = false;
    });
  }

  void _selectSslMode(String mode) {
    if (_isConnecting || _sslMode == mode) return;
    _sslMode = mode;
    _syncUriFromAdvanced();
  }

  SqlConnectionProfile? get _editingProfile {
    final id = _editingId;
    if (id == null) return null;
    for (final profile in widget.savedConnections) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  /// SSH settings from the form, or `null` when the tunnel is disabled.
  SshTunnelConfig? _sshConfig() {
    if (!_useSsh) return null;
    return SshTunnelConfig(
      host: _sshHostController.text.trim(),
      port: int.tryParse(_sshPortController.text.trim()) ?? 22,
      username: _sshUserController.text.trim(),
      password: _sshPasswordController.text,
      usePrivateKey: _sshUsePrivateKey,
      privateKeyPath: _sshKeyPathController.text.trim(),
      passphrase: _sshPassphraseController.text,
    );
  }

  /// Opens the OS file picker for an SSH private key.
  ///
  /// No extension filter is applied: OpenSSH keys (`id_ed25519`, `id_rsa`) are
  /// usually extension-less.
  Future<void> _pickSshKey() async {
    if (_isPickingSshKey || _isConnecting) return;
    setState(() {
      _isPickingSshKey = true;
      _testMessage = null;
    });
    try {
      final file = await openFile();
      if (!mounted) return;
      if (file != null) {
        setState(() {
          _sshKeyPathController.text = file.path;
          _connectError = null;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _connectError = 'Could not open the file picker: '
            '${_cleanError(error)}';
      });
    } finally {
      if (mounted) setState(() => _isPickingSshKey = false);
    }
  }

  /// Validates the SSH fields, showing the reason in the dialog on failure.
  bool _validateSsh() {
    final config = _sshConfig();
    final error = config?.validationError;
    if (error == null) return true;
    setState(() {
      _connectError = error;
      _testMessage = null;
    });
    return false;
  }

  /// Builds the profile from the URI the dialog shows. The advanced fields are
  /// authoritative when the URI box was cleared; otherwise the URI wins and is
  /// parsed into structured fields.
  SqlConnectionProfile _buildProfile() {
    final base = _editingProfile;
    final id = base?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final typedName = _nameController.text.trim();
    final name = typedName.isEmpty
        ? (base?.name ?? _defaultNameFor(_dialect))
        : typedName;
    final parsed = SqlConnectionProfile.parse(
      _effectiveUri(),
      id: id,
      name: name,
      favorite: base?.favorite ?? false,
      lastConnected: base?.lastConnected,
      readOnly: base?.readOnly ?? false,
    );
    // Editing an old MongoDB-only entry converts it into a usable SQL profile.
    return parsed.copyWith(
      legacy: false,
      ssh: _sshConfig(),
      clearSsh: !_useSsh,
    );
  }

  void _startEditing(SqlConnectionProfile profile) {
    _syncingUri = true;
    if (profile.legacy) {
      // Legacy entries have no valid SQL URI: start from PostgreSQL defaults.
      _dialect = SqlDialect.postgres;
      _hostController.text = 'localhost';
      _portController.text = '${SqlDialect.postgres.defaultPort}';
      _databaseController.text = 'postgres';
      _usernameController.text = '';
      _passwordController.text = '';
      _sslMode = 'require';
      _uriController.text = _composeUri();
    } else {
      _dialect = profile.dialect;
      _uriController.text = profile.uri;
      _hostController.text = profile.host;
      _portController.text = '${profile.port}';
      _databaseController.text = profile.database;
      _usernameController.text = profile.username;
      _passwordController.text = profile.password;
      _sslMode = profile.sslMode;
    }
    _nameController.text = profile.name;
    // SSH settings are stored beside the URI, so editing restores them too.
    final ssh = profile.ssh;
    _useSsh = ssh != null;
    _sshUsePrivateKey = ssh?.usePrivateKey ?? false;
    _sshHostController.text = ssh?.host ?? '';
    _sshPortController.text = '${ssh?.port ?? 22}';
    _sshUserController.text = ssh?.username ?? '';
    _sshPasswordController.text = ssh?.password ?? '';
    _sshKeyPathController.text = ssh?.privateKeyPath ?? '';
    _sshPassphraseController.text = ssh?.passphrase ?? '';
    _syncingUri = false;
    setState(() {
      _editingId = profile.id;
      _editingName = profile.name;
      _connectError = null;
      _testMessage = null;
    });
  }

  void _cancelEditing() {
    setState(_resetFields);
  }

  void _cancel() {
    if (_editingId != null) {
      _cancelEditing();
      return;
    }
    widget.onClose();
  }

  Future<void> _connect() async {
    if (!_validateSsh()) return;
    await _attemptConnect(_buildProfile());
  }

  Future<void> _saveAndConnect() async {
    if (!_validateSsh()) return;
    final profile = _buildProfile();
    widget.onSaveConnection(profile);
    await _attemptConnect(profile);
  }

  Future<void> _testConnection() async {
    if (_isConnecting || _isTesting) return;
    final tester = widget.onTestConnection;
    if (tester == null) return;
    if (!_validateSsh()) return;
    final profile = _buildProfile();
    setState(() {
      _isTesting = true;
      _testMessage = null;
      _connectError = null;
    });
    try {
      final error = await tester(profile).timeout(const Duration(seconds: 45));
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        if (error == null) {
          _testMessage = 'Connection successful';
        } else {
          _connectError = error;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        _connectError = _cleanError(e);
      });
    }
  }

  /// Attempts to open a connection. [ConnectionModal.onConnect] resolves to a
  /// failure message (or `null` on success), so the dialog can stay open and
  /// show the error instead of silently closing.
  Future<void> _attemptConnect(SqlConnectionProfile profile) async {
    if (_isConnecting) return;
    setState(() {
      _isConnecting = true;
      _connectError = null;
      _testMessage = null;
    });
    try {
      final error =
          await widget.onConnect(profile).timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (error == null) {
        widget.onClose();
        return;
      }
      setState(() {
        _isConnecting = false;
        _connectError = error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _connectError = _cleanError(e);
      });
    }
  }

  static String _cleanError(Object error) => error
      .toString()
      .replaceFirst('Exception: ', '')
      .replaceFirst('TimeoutException after ', 'Timeout after ');

  void _connectToSampleData() {
    widget.onConnectSampleData();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    // Phone layout: the fixed 560 px card becomes an edge-to-edge sheet with
    // narrower padding, a tile grid for the database types and stacked field
    // pairs, so nothing is squeezed into half of a 320 px viewport.
    final compact = _compact;
    final hPad = compact ? 16.0 : 20.0;
    final gap = compact ? 12.0 : 16.0;

    return Positioned.fill(
      child: Container(
        color: CompassColors.modalOverlay,
        alignment: Alignment.center,
        child: SafeArea(
          // The shell's keyboard inset padding wraps only the shell column, so
          // the dialog has to lift itself: otherwise the footer (and the
          // Connect button) sits behind the on-screen keyboard while typing.
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final margin = compact ? 12.0 : 24.0;
                // The card fills the width on a phone; `double.infinity` is not a
                // valid width under the loose constraints `Align` hands down.
                final width =
                    compact ? constraints.maxWidth - margin * 2 : 560.0;
                return Container(
                  width: width,
                  margin: EdgeInsets.all(margin),
                  decoration: BoxDecoration(
                    color: _theme.bgPanel,
                    borderRadius: BorderRadius.circular(12.0),
                    border: Border.all(color: _theme.border, width: 1.0),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 24.0,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            compact ? 12.0 : 16.0,
                            hPad,
                            compact ? 12.0 : 16.0,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildDialectSection(),
                              SizedBox(height: gap),
                              _buildUriSection(),
                              if (_editingId != null) ...[
                                const SizedBox(height: 12.0),
                                _buildEditingBanner(),
                              ],
                              if (_connectError != null) ...[
                                const SizedBox(height: 12.0),
                                CompassErrorBanner(message: _connectError!),
                              ],
                              if (_testMessage != null) ...[
                                const SizedBox(height: 12.0),
                                _buildSuccessBanner(),
                              ],
                              SizedBox(height: gap),
                              _buildNameSection(),
                              SizedBox(height: gap),
                              _buildAdvancedSection(),
                              SizedBox(height: gap),
                              _buildSshSection(),
                              SizedBox(height: gap),
                              _buildSampleDataSection(),
                              SizedBox(height: gap),
                              _buildSavedSection(),
                            ],
                          ),
                        ),
                      ),
                      _buildFooter(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// True when the dialog has phone-sized room. The layout then swaps the
  /// fixed 560 px card for a full-width sheet: equal-width dialect tiles,
  /// stacked paired fields and a 2×2 footer action grid.
  bool get _compact => MediaQuery.sizeOf(context).width < 600.0;

  Widget _buildHeader() {
    final compact = _compact;
    final titles = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Connect to SQL Server',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.title(
            color: _theme.textPrimary,
          ),
        ),
        const SizedBox(height: 2.0),
        Text(
          'PostgreSQL, MySQL / MariaDB and SQL Server over a connection URI',
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.caption(
            color: _theme.textMuted,
          ),
        ),
      ],
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 16.0 : 20.0,
        14.0,
        compact ? 8.0 : 20.0,
        14.0,
      ),
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        border: Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The brand mark costs 42 of the ~190 px a phone has for the title,
          // which used to ellipsize "Connect to SQL Server".
          if (!compact) ...[
            Container(
              width: 32.0,
              height: 32.0,
              alignment: Alignment.center,
              child: CompassSvg(
                svgString: CompassSvgIcons.rusa,
                size: 32.0,
                color: _theme.brandMark,
              ),
            ),
            const SizedBox(width: 10.0),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: compact ? 2.0 : 0.0),
              child: titles,
            ),
          ),
          CompassIconButton(
            svgString: CompassSvgIcons.close,
            onTap: _isConnecting ? null : widget.onClose,
            size: 14.0,
            padding: 4.0,
            color: _theme.textMuted,
            semanticLabel: 'Close',
          ),
        ],
      ),
    );
  }

  Widget _buildDialectSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompassFieldLabel(label: 'Database Type'),
        if (_compact)
          // Three equal tiles read as one control; the desktop wrap left ragged
          // half-rows at phone widths. The tiles have a fixed height, so the row
          // must not stretch them (the scroller has no bounded height).
          Row(
            children: [
              for (var i = 0; i < SqlDialect.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8.0),
                Expanded(child: _dialectTile(SqlDialect.values[i])),
              ],
            ],
          )
        else
          Wrap(
            spacing: 8.0,
            children: [
              for (final dialect in SqlDialect.values)
                _dialectChip(dialect.label, dialect),
            ],
          ),
        if (_dialect == SqlDialect.sqlServer) ...[
          const SizedBox(height: 8.0),
          Text(
            'SQL Server authentication is used. Enter a SQL Server username '
            'and password under Advanced Connection Options; Windows '
            'integrated authentication is not supported.',
            style: CompassTypography.caption(color: _theme.textMuted),
          ),
        ],
      ],
    );
  }

  /// Phone dialect option: icon above a centred label, all three the same
  /// width and height.
  Widget _dialectTile(SqlDialect dialect) {
    final selected = dialect == _dialect;
    return GestureDetector(
      onTap: _isConnecting ? null : () => _selectDialect(dialect),
      child: Container(
        height: 76.0,
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgSubtle,
          borderRadius: BorderRadius.circular(8.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Semantics(
              label: dialect.iconSemanticLabel,
              image: true,
              child: CompassSvg(
                svgString: dialect.iconSvg,
                size: 18.0,
                color: selected ? _theme.accent : _theme.textSecondary,
              ),
            ),
            const SizedBox(height: 8.0),
            // The label box takes the rest of the tile so the icons line up
            // across all three, whether the label needs one line or two.
            Expanded(
              child: Center(
                child: Text(
                  dialect.label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: CompassTypography.caption(
                    color: selected ? _theme.accent : _theme.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dialectChip(String label, SqlDialect dialect) {
    final selected = dialect == _dialect;
    return GestureDetector(
      onTap: _isConnecting ? null : () => _selectDialect(dialect),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 7.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgSubtle,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: dialect.iconSemanticLabel,
              image: true,
              child: CompassSvg(
                svgString: dialect.iconSvg,
                size: 13.0,
                color: selected ? _theme.accent : _theme.textSecondary,
              ),
            ),
            const SizedBox(width: 6.0),
            Text(
              label,
              style: CompassTypography.bodyMedium(
                color: selected ? _theme.accent : _theme.textSecondary,
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 6.0),
              CompassSvg(
                svgString: CompassSvgIcons.check,
                size: 12.0,
                color: _theme.accent,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUriSection() {
    final field = CompassInput(
      controller: _uriController,
      onChanged: _onUriChanged,
      placeholder: switch (_dialect) {
        SqlDialect.postgres => 'postgresql://localhost:5432/postgres',
        SqlDialect.mysql => 'mysql://localhost:3306',
        SqlDialect.sqlServer => 'sqlserver://localhost:1433/master',
      },
      suffix: _buildUriCopyButton(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompassFieldLabel(label: 'Connection String'),
        // On a phone the field gets the full row: a 44 dp Connect beside it
        // squeezed the URI (and duplicated the footer's primary action).
        if (_compact)
          field
        else
          Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 8.0),
              CompassPrimaryButton(
                label: _isConnecting ? 'Connecting…' : 'Connect',
                onTap: _isConnecting ? null : _connect,
              ),
            ],
          ),
      ],
    );
  }

  /// Copies the connection string that Connect would use and briefly shows a
  /// check in place of the icon.
  void _copyUri() {
    final uri = _effectiveUri();
    if (uri.isEmpty) return;
    Clipboard.setData(ClipboardData(text: uri));
    setState(() => _uriCopied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _uriCopied = false);
    });
  }

  Widget _buildUriCopyButton() {
    return CompassIconButton(
      svgString: _uriCopied ? CompassSvgIcons.check : CompassSvgIcons.copy,
      onTap: _copyUri,
      size: 14.0,
      padding: 4.0,
      color: _uriCopied ? _theme.accent : _theme.textMuted,
      semanticLabel: _uriCopied ? 'Copied' : 'Copy connection string',
    );
  }

  Widget _buildEditingBanner() {
    final label = Text(
      'Editing “${_editingName ?? ''}”. Update & Connect to save it.',
      style: CompassTypography.bodyMedium(color: _theme.textPrimary),
    );
    final icon = CompassSvg(
      svgString: CompassSvgIcons.pencil,
      size: 14.0,
      color: _theme.accent,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: _theme.greenBadgeBg,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.accent, width: 1.0),
      ),
      child: _compact
          // The inline "Cancel edit" link was a ~15 dp tap target; on a phone it
          // becomes a proper button on its own line.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    icon,
                    const SizedBox(width: 8.0),
                    Expanded(child: label),
                  ],
                ),
                const SizedBox(height: 8.0),
                Align(
                  alignment: Alignment.centerRight,
                  child: CompassSecondaryButton(
                    label: 'Cancel edit',
                    onTap: _isConnecting ? null : _cancelEditing,
                  ),
                ),
              ],
            )
          : Row(
              children: [
                icon,
                const SizedBox(width: 8.0),
                Expanded(child: label),
                GestureDetector(
                  onTap: _isConnecting ? null : _cancelEditing,
                  child: Text(
                    'Cancel edit',
                    style: CompassTypography.header(color: _theme.accent),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSuccessBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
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
              _testMessage!,
              style: CompassTypography.bodyMedium(color: _theme.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNameSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompassFieldLabel(
          label: 'Friendly Connection Name',
          hint: 'Optional',
        ),
        CompassInput(
          controller: _nameController,
          mono: false,
          placeholder: 'e.g. Production Database, Localhost Dev',
        ),
      ],
    );
  }

  Widget _buildAdvancedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _showAdvanced = !_showAdvanced),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  'Advanced Connection Options',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompassTypography.bodyMedium(color: _theme.accent),
                ),
              ),
              const SizedBox(width: 4.0),
              CompassSvg(
                svgString: _showAdvanced
                    ? CompassSvgIcons.chevronUp
                    : CompassSvgIcons.chevronDown,
                size: 13.0,
                color: _theme.accent,
              ),
            ],
          ),
        ),
        if (_showAdvanced) ...[
          const SizedBox(height: 10.0),
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fieldPair(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CompassFieldLabel(label: 'Host'),
                      CompassInput(controller: _hostController),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CompassFieldLabel(label: 'Port'),
                      CompassInput(controller: _portController),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
                CompassFieldLabel(
                  label: 'Database',
                  hint: switch (_dialect) {
                    SqlDialect.mysql => 'Optional for MySQL / MariaDB',
                    SqlDialect.sqlServer => 'Defaults to master',
                    SqlDialect.postgres => 'Defaults to postgres',
                  },
                ),
                CompassInput(
                  controller: _databaseController,
                  mono: false,
                  placeholder: _dialect.defaultDatabase.isEmpty
                      ? 'Optional'
                      : _dialect.defaultDatabase,
                ),
                const SizedBox(height: 12.0),
                _fieldPair(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CompassFieldLabel(
                        label: 'Username',
                        hint: _dialect == SqlDialect.sqlServer
                            ? 'Required for SQL Server'
                            : 'Optional',
                      ),
                      CompassInput(
                        controller: _usernameController,
                        mono: false,
                        placeholder: _dialect == SqlDialect.sqlServer
                            ? 'sa'
                            : 'Optional',
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CompassFieldLabel(
                        label: 'Password',
                        hint: _dialect == SqlDialect.sqlServer
                            ? 'Required for SQL Server'
                            : 'Optional',
                      ),
                      CompassInput(
                        controller: _passwordController,
                        mono: false,
                        obscureText: true,
                        placeholder: _dialect == SqlDialect.sqlServer
                            ? 'Required'
                            : 'Optional',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
                const CompassFieldLabel(label: 'SSL Mode'),
                _chipGroup([
                  for (final mode in _sslModes) _sslChip(mode),
                ]),
                if (_sslMode != 'require') ...[
                  const SizedBox(height: 8.0),
                  CompassErrorBanner(
                    message: _sslMode == 'disable'
                        ? 'SSL is disabled. Credentials and queries will travel '
                            'over the network unencrypted. Use require unless '
                            'the server is on a trusted private network.'
                        : _dialect == SqlDialect.sqlServer
                            ? 'Prefer encrypts the connection but accepts a '
                                'self-signed server certificate. Use require to '
                                'validate the certificate.'
                            : 'Prefer allows an unencrypted fallback when the '
                                'server refuses TLS. Use require to protect '
                                'credentials and queries in transit.',
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Two fields side by side on desktop, stacked on a phone so neither input is
  /// squeezed into half of the sheet.
  Widget _fieldPair(Widget first, Widget second, {int firstFlex = 1}) {
    if (_compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 12.0), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: firstFlex, child: first),
        const SizedBox(width: 12.0),
        Expanded(child: second),
      ],
    );
  }

  /// Chips in a wrap on desktop, in one equal-width row on a phone.
  Widget _chipGroup(List<Widget> chips) {
    if (!_compact) return Wrap(spacing: 8.0, children: chips);
    return Row(
      children: [
        for (var i = 0; i < chips.length; i++) ...[
          if (i > 0) const SizedBox(width: 8.0),
          Expanded(child: chips[i]),
        ],
      ],
    );
  }

  Widget _sslChip(String mode) {
    final selected = mode == _sslMode;
    return GestureDetector(
      onTap: _isConnecting ? null : () => _selectSslMode(mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgPanel,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Text(
          mode,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: _compact ? TextAlign.center : TextAlign.start,
          style: CompassTypography.caption(
            color: selected ? _theme.accent : _theme.textSecondary,
          ),
        ),
      ),
    );
  }

  /// SSH jump-host settings, stored beside the SQL URI (an SSH tunnel is not
  /// part of a PostgreSQL/MySQL/SQL Server connection string).
  Widget _buildSshSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const Key('ssh-tunnel-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap:
              _isConnecting ? null : () => setState(() => _useSsh = !_useSsh),
          child: Row(
            children: [
              CompassSvg(
                svgString: CompassSvgIcons.layers,
                size: 14.0,
                color: _useSsh ? _theme.accent : _theme.textMuted,
              ),
              const SizedBox(width: 8.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SSH Tunnel',
                      style: CompassTypography.bodyMedium(
                        color: _theme.textPrimary,
                      ),
                    ),
                    Text(
                      'Reach the database through a bastion or jump host.',
                      style: CompassTypography.caption(color: _theme.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8.0),
              _buildSwitch(_useSsh),
            ],
          ),
        ),
        if (_useSsh) ...[
          const SizedBox(height: 10.0),
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fieldPair(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CompassFieldLabel(label: 'SSH Host'),
                      CompassInput(
                        key: const Key('ssh-host-input'),
                        controller: _sshHostController,
                        placeholder: 'bastion.example.com',
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CompassFieldLabel(label: 'Port'),
                      CompassInput(
                        key: const Key('ssh-port-input'),
                        controller: _sshPortController,
                        placeholder: '22',
                      ),
                    ],
                  ),
                  firstFlex: 2,
                ),
                const SizedBox(height: 12.0),
                const CompassFieldLabel(label: 'SSH Username'),
                CompassInput(
                  key: const Key('ssh-username-input'),
                  controller: _sshUserController,
                  mono: false,
                  placeholder: 'deploy',
                ),
                const SizedBox(height: 12.0),
                const CompassFieldLabel(label: 'Authentication'),
                _chipGroup([
                  _sshAuthChip('Password', useKey: false),
                  _sshAuthChip('Private Key', useKey: true),
                ]),
                const SizedBox(height: 12.0),
                if (_sshUsePrivateKey) ...[
                  const CompassFieldLabel(
                    label: 'Private Key File',
                    hint: 'OpenSSH, PKCS#1 or SEC1 PEM',
                  ),
                  _buildSshKeyPicker(),
                  const SizedBox(height: 12.0),
                  const CompassFieldLabel(
                    label: 'Key Passphrase',
                    hint: 'Optional',
                  ),
                  CompassInput(
                    key: const Key('ssh-passphrase-input'),
                    controller: _sshPassphraseController,
                    mono: false,
                    obscureText: true,
                    placeholder: 'Optional',
                  ),
                ] else ...[
                  const CompassFieldLabel(label: 'SSH Password'),
                  CompassInput(
                    key: const Key('ssh-password-input'),
                    controller: _sshPasswordController,
                    mono: false,
                    obscureText: true,
                    placeholder: 'Required',
                  ),
                ],
                const SizedBox(height: 10.0),
                Text(
                  'The database host and port above are reached from the SSH '
                  'server, not from this device.',
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Read-only key path with a Browse button — the user never types a path.
  Widget _buildSshKeyPicker() {
    final path = _sshKeyPathController.text.trim();
    final hasKey = path.isNotEmpty;
    final name = hasKey ? path.split(RegExp(r'[/\\]')).last : '';
    return Container(
      key: const Key('ssh-key-picker'),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: hasKey ? _theme.greenBadgeBg : _theme.bgInput,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: hasKey ? _theme.accent : _theme.border,
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          CompassSvg(
            svgString: hasKey ? CompassSvgIcons.file : CompassSvgIcons.upload,
            size: 18.0,
            color: hasKey ? _theme.accent : _theme.textMuted,
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasKey ? name : 'No key selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompassTypography.bodyMedium(
                    color: hasKey ? _theme.textPrimary : _theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2.0),
                Text(
                  hasKey ? path : 'Browse for your id_ed25519 / id_rsa file',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8.0),
          CompassSecondaryButton(
            key: const Key('ssh-key-browse'),
            label: _isPickingSshKey
                ? 'Opening…'
                : (hasKey ? 'Change Key' : 'Browse'),
            iconSvg: CompassSvgIcons.file,
            onTap: _isPickingSshKey || _isConnecting ? null : _pickSshKey,
          ),
        ],
      ),
    );
  }

  Widget _buildSwitch(bool value) {
    return GestureDetector(
      onTap: _isConnecting ? null : () => setState(() => _useSsh = !_useSsh),
      child: Container(
        width: 34.0,
        height: 18.0,
        padding: const EdgeInsets.all(2.0),
        decoration: BoxDecoration(
          color: value ? _theme.accent : _theme.bgInput,
          borderRadius: BorderRadius.circular(9.0),
          border: Border.all(
            color: value ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Align(
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 12.0,
            height: 12.0,
            decoration: BoxDecoration(
              color: value ? _theme.onAccent : _theme.textMuted,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }

  Widget _sshAuthChip(String label, {required bool useKey}) {
    final selected = _sshUsePrivateKey == useKey;
    return GestureDetector(
      key: ValueKey<String>('ssh-auth-${useKey ? 'key' : 'password'}'),
      onTap: _isConnecting
          ? null
          : () => setState(() => _sshUsePrivateKey = useKey),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgPanel,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: _compact ? TextAlign.center : TextAlign.start,
          style: CompassTypography.caption(
            color: selected ? _theme.accent : _theme.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildSampleDataSection() {
    final icon = Container(
      width: 32.0,
      height: 32.0,
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: _theme.greenBadgeBorder,
          width: 1.0,
        ),
      ),
      alignment: Alignment.center,
      child: CompassSvg(
        svgString: CompassSvgIcons.database,
        size: 16.0,
        color: _theme.accent,
      ),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bundled SQL sample data',
          style: CompassTypography.header(
            color: _theme.textPrimary,
          ),
        ),
        const SizedBox(height: 2.0),
        Text(
          'library: books · publishers · genres  |  '
          'social_networks: users · posts · comments',
          style: CompassTypography.caption(color: _theme.textMuted),
        ),
      ],
    );
    final action = CompassPrimaryButton(
      label: 'Connect',
      onTap: _isConnecting ? null : _connectToSampleData,
      fullWidth: _compact,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompassFieldLabel(label: 'Sample Data'),
        Container(
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: _theme.greenBadgeBg,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: _theme.greenBadgeBorder, width: 1.0),
          ),
          // The card's Connect used to sit in the same row, leaving the sample
          // table list ~100 px wide on a phone; it moves below the copy.
          child: _compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        icon,
                        const SizedBox(width: 10.0),
                        Expanded(child: copy),
                      ],
                    ),
                    const SizedBox(height: 10.0),
                    action,
                  ],
                )
              : Row(
                  children: [
                    icon,
                    const SizedBox(width: 10.0),
                    Expanded(child: copy),
                    const SizedBox(width: 8.0),
                    action,
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSavedSection() {
    return Container(
      padding: const EdgeInsets.only(top: 16.0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SAVED CONNECTIONS (${widget.savedConnections.length})',
            style: CompassTypography.caption(color: _theme.textMuted),
          ),
          const SizedBox(height: 8.0),
          if (widget.savedConnections.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(
                'No saved connections yet.',
                style: CompassTypography.bodyMedium(color: _theme.textMuted),
              ),
            ),
          for (final profile in widget.savedConnections)
            _buildSavedItem(profile),
        ],
      ),
    );
  }

  Widget _buildSavedItem(SqlConnectionProfile profile) {
    final isEditing = profile.id == _editingId;
    final density = CompassDensity.of(context);
    final canUse = !profile.legacy && !_isConnecting;

    final info = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canUse ? () => _attemptConnect(profile) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            profile.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CompassTypography.header(color: _theme.textPrimary),
          ),
          const SizedBox(height: 2.0),
          Row(
            children: [
              if (!profile.legacy) ...[
                Semantics(
                  label: profile.dialect.iconSemanticLabel,
                  image: true,
                  child: CompassSvg(
                    svgString: profile.dialect.iconSvg,
                    size: 12.0,
                    color: _theme.textMuted,
                  ),
                ),
                const SizedBox(width: 5.0),
              ],
              Expanded(
                child: Text(
                  profile.legacy
                      ? 'UNSUPPORTED — legacy profile'
                      : '${profile.dialect.label} · ${profile.uri}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompassTypography.monoSmall(
                    color: _theme.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    // The chip keeps its compact look but gets a finger-sized hit area on
    // touch: the padded box is the tap target, not the ~25 dp chip itself.
    final connectChip = CompassHover(
      onTap: canUse ? () => _attemptConnect(profile) : null,
      semanticLabel: 'Connect to ${profile.name}',
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: density.minTapTarget),
        child: Align(
          alignment: Alignment.center,
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10.0,
              vertical: 5.0,
            ),
            decoration: BoxDecoration(
              color: _theme.bgPanel,
              borderRadius: BorderRadius.circular(4.0),
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            child: Text(
              'Connect',
              maxLines: 1,
              style: CompassTypography.caption(
                color: profile.legacy ? _theme.textMuted : _theme.accent,
              ),
            ),
          ),
        ),
      ),
    );

    final editButton = CompassIconButton(
      svgString: CompassSvgIcons.pencil,
      onTap: canUse ? () => _startEditing(profile) : null,
      size: 13.0,
      padding: 4.0,
      color: isEditing ? _theme.accent : _theme.textMuted,
      semanticLabel: 'Edit saved connection',
    );
    final deleteButton = CompassIconButton(
      svgString: CompassSvgIcons.trash,
      onTap: () => widget.onDeleteConnection(profile.id),
      size: 14.0,
      padding: 4.0,
      color: CompassColors.errorRed,
      semanticLabel: 'Delete saved connection',
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 6.0),
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: isEditing ? _theme.greenBadgeBg : _theme.bgSubtle,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: isEditing ? _theme.accent : _theme.border,
          width: 1.0,
        ),
      ),
      // On a phone the name, the Connect chip and two icon buttons cannot share
      // 232 px: the actions move to their own right-aligned row.
      child: _compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 4.0),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    connectChip,
                    const SizedBox(width: 4.0),
                    editButton,
                    const SizedBox(width: 2.0),
                    deleteButton,
                  ],
                ),
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: info),
                const SizedBox(width: 4.0),
                connectChip,
                const SizedBox(width: 8.0),
                editButton,
                const SizedBox(width: 6.0),
                deleteButton,
              ],
            ),
    );
  }

  Widget _buildFooter() {
    final busy = _isConnecting || _isTesting;
    final compact = _compact;
    final signature = Text(
      'Rusa SQL — a SQL database client',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: CompassTypography.caption(color: _theme.textMuted),
    );

    final cancel = CompassSecondaryButton(
      label: 'Cancel',
      onTap: _isConnecting ? null : _cancel,
      fullWidth: compact,
    );
    final test = CompassSecondaryButton(
      label: _isTesting ? 'Testing…' : 'Test',
      onTap: busy ? null : _testConnection,
      fullWidth: compact,
    );
    final save = CompassSecondaryButton(
      label: _editingId != null ? 'Update & Connect' : 'Save & Connect',
      onTap: _isConnecting ? null : _saveAndConnect,
      fullWidth: compact,
    );
    final connect = CompassPrimaryButton(
      label: _isConnecting ? 'Connecting…' : 'Connect',
      onTap: _isConnecting ? null : _connect,
      fullWidth: compact,
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 16.0 : 20.0,
        12.0,
        compact ? 16.0 : 20.0,
        12.0,
      ),
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        border: Border(top: BorderSide(color: _theme.border, width: 1.0)),
      ),
      // The signature and the actions cannot share 520 px (the primary used to
      // wrap onto its own line underneath), so the caption sits above the
      // action row at every width.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          signature,
          const SizedBox(height: 8.0),
          if (compact) ...[
            _footerRow(cancel, test),
            const SizedBox(height: 8.0),
            _footerRow(save, connect),
          ] else
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8.0,
              runSpacing: 8.0,
              children: [cancel, test, save, connect],
            ),
        ],
      ),
    );
  }

  /// One row of the phone action grid: two equally wide, equally tall buttons.
  Widget _footerRow(Widget left, Widget right) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 8.0),
          Expanded(child: right),
        ],
      ),
    );
  }
}
