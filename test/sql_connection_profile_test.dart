// Unit tests for SQL connection profiles and their stored representation.

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/services/app_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('parse decodes a PostgreSQL URI with credentials and TLS mode', () {
    final profile = SqlConnectionProfile.parse(
      'postgresql://alice:p%40ss@db.example:6543/analytics?sslmode=disable',
      id: 'p1',
      name: 'Production',
    );

    expect(profile.id, 'p1');
    expect(profile.name, 'Production');
    expect(profile.dialect, SqlDialect.postgres);
    expect(profile.host, 'db.example');
    expect(profile.port, 6543);
    expect(profile.database, 'analytics');
    expect(profile.username, 'alice');
    expect(profile.password, 'p@ss');
    expect(profile.sslMode, 'disable');
    expect(profile.legacy, isFalse);
  });

  test('parse accepts mariadb scheme and dialect defaults', () {
    final profile = SqlConnectionProfile.parse(
      'mariadb://root@127.0.0.1/app',
    );

    expect(profile.dialect, SqlDialect.mysql);
    expect(profile.host, '127.0.0.1');
    expect(profile.port, 3306);
    expect(profile.database, 'app');
    expect(profile.username, 'root');
    expect(profile.password, isEmpty);
    expect(profile.sslMode, 'require');
    expect(profile.name, 'MySQL / MariaDB Server');
  });

  test('composeUri encodes credentials, database and TLS mode', () {
    final uri = SqlConnectionProfile.composeUri(
      dialect: SqlDialect.postgres,
      host: 'localhost',
      port: 5432,
      database: 'my db',
      username: 'u ser',
      password: 'p@ss',
      sslMode: 'disable',
    );

    expect(
      uri,
      'postgresql://u%20ser:p%40ss@localhost:5432/my%20db?sslmode=disable',
    );
  });

  test('toJson/fromJson round-trips every SQL profile field', () {
    final profile = SqlConnectionProfile.parse(
      'mysql://admin:secret@db.internal:3307/reporting?sslmode=verify-full',
      id: 'm1',
      name: 'Reporting',
      favorite: true,
      lastConnected: '2026-11-19T00:00:00.000Z',
      readOnly: true,
    );

    final decoded = SqlConnectionProfile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );

    expect(decoded.id, profile.id);
    expect(decoded.name, profile.name);
    expect(decoded.dialect, profile.dialect);
    expect(decoded.host, profile.host);
    expect(decoded.port, profile.port);
    expect(decoded.database, profile.database);
    expect(decoded.username, profile.username);
    expect(decoded.password, profile.password);
    expect(decoded.sslMode, profile.sslMode);
    expect(decoded.uri, profile.uri);
    expect(decoded.favorite, isTrue);
    expect(decoded.lastConnected, profile.lastConnected);
    expect(decoded.readOnly, isTrue);
    expect(decoded.legacy, isFalse);
  });

  test('stored profiles without a dialect stay visible as legacy', () {
    final profile = SqlConnectionProfile.fromJson(<String, dynamic>{
      'id': 'old-1',
      'name': 'Old server',
      'uri': 'mongodb://old.example:27017',
      'favorite': true,
    });

    expect(profile.legacy, isTrue);
    expect(profile.host, 'localhost');
    expect(profile.port, 5432);
    expect(profile.favorite, isTrue);
  });

  test('AppPreferences migrates plaintext profiles and preserves an empty list',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'saved_connections': jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'old-1',
          'name': 'Legacy server',
          'uri': 'mongodb://old.example:27017',
        },
      ]),
    });
    final preferences = AppPreferences();

    final migrated = await preferences.load();
    expect(migrated.savedConnections, hasLength(1));
    expect(migrated.savedConnections!.single.legacy, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getString('saved_connections'),
      isNull,
      reason: 'legacy plaintext data must be removed after migration',
    );

    await preferences.setSavedConnections(const <SqlConnectionProfile>[]);
    final afterDeletion = await preferences.load();
    expect(afterDeletion.savedConnections, isEmpty);
  });

  test('SSH tunnel settings survive the profile JSON round-trip', () {
    final profile = SqlConnectionProfile.parse(
      'postgresql://app@db.internal:5432/app',
      id: 'ssh-1',
      name: 'Bastion',
    ).copyWith(
      ssh: const SshTunnelConfig(
        host: 'bastion.example',
        port: 2222,
        username: 'deploy',
        usePrivateKey: true,
        privateKeyPath: '/home/me/.ssh/id_ed25519',
        passphrase: 'secret',
      ),
    );

    final json =
        jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>;
    final restored = SqlConnectionProfile.fromJson(json);

    expect(restored.ssh, isNotNull);
    expect(restored.ssh!.host, 'bastion.example');
    expect(restored.ssh!.port, 2222);
    expect(restored.ssh!.username, 'deploy');
    expect(restored.ssh!.usePrivateKey, isTrue);
    expect(restored.ssh!.privateKeyPath, '/home/me/.ssh/id_ed25519');
    expect(restored.ssh!.passphrase, 'secret');
    // The SQL URI itself never carries the tunnel.
    expect(restored.uri, isNot(contains('bastion')));
  });

  test('profiles without SSH settings decode with no tunnel', () {
    final profile = SqlConnectionProfile.parse('postgresql://localhost/app');
    final restored = SqlConnectionProfile.fromJson(profile.toJson());
    expect(restored.ssh, isNull);
  });

  test('SSH validation names the missing field', () {
    const empty = SshTunnelConfig();
    expect(empty.isConfigured, isFalse);
    expect(empty.validationError, contains('SSH host'));

    const noUser = SshTunnelConfig(host: 'bastion', password: 'pw');
    expect(noUser.validationError, contains('username'));

    const noSecret = SshTunnelConfig(host: 'bastion', username: 'deploy');
    expect(noSecret.validationError, contains('password'));

    const noKey = SshTunnelConfig(
      host: 'bastion',
      username: 'deploy',
      usePrivateKey: true,
    );
    expect(noKey.validationError, contains('private key'));

    const valid = SshTunnelConfig(
      host: 'bastion',
      username: 'deploy',
      password: 'pw',
    );
    expect(valid.isConfigured, isTrue);
    expect(valid.validationError, isNull);
  });
}
