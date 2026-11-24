import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import '../models/sql_models.dart';

/// A local TCP port forwarded through an SSH jump host to the database server.
///
/// The database driver connects to `127.0.0.1:<localPort>`; every accepted
/// connection opens a `direct-tcpip` channel to the database host through the
/// SSH session, so the server never needs to be reachable from this device.
class SshTunnel {
  SshTunnel._(this._client, this._server, this._remoteHost, this._remotePort);

  final SSHClient _client;
  final ServerSocket _server;
  final String _remoteHost;
  final int _remotePort;
  final List<Socket> _sockets = <Socket>[];
  bool _closed = false;

  /// Loopback address the driver should connect to.
  String get localHost => InternetAddress.loopbackIPv4.address;

  /// Local port bound for this tunnel.
  int get localPort => _server.port;

  /// Opens the SSH session and binds a loopback port for [remoteHost].
  ///
  /// Throws when the SSH server cannot be reached, authentication fails, or
  /// the private key cannot be read/decoded — the caller surfaces the message.
  static Future<SshTunnel> open(
    SshTunnelConfig config, {
    required String remoteHost,
    required int remotePort,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final validation = config.validationError;
    if (validation != null) throw StateError(validation);

    final identities = <SSHKeyPair>[];
    if (config.usePrivateKey) {
      final file = File(config.privateKeyPath.trim());
      if (!await file.exists()) {
        throw StateError('SSH key not found: ${file.path}');
      }
      final pem = await file.readAsString();
      final passphrase = config.passphrase.isEmpty ? null : config.passphrase;
      identities.addAll(SSHKeyPair.fromPem(pem, passphrase));
      if (identities.isEmpty) {
        throw StateError('No private key found in ${file.path}');
      }
    }

    final socket = await SSHSocket.connect(
      config.host.trim(),
      config.port,
      timeout: timeout,
    );
    final client = SSHClient(
      socket,
      username: config.username.trim(),
      onPasswordRequest: config.usePrivateKey ? null : () => config.password,
      identities: identities.isEmpty ? null : identities,
    );
    try {
      await client.authenticated.timeout(timeout);
    } catch (error) {
      client.close();
      rethrow;
    }

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final tunnel = SshTunnel._(client, server, remoteHost, remotePort);
    tunnel._accept();
    return tunnel;
  }

  void _accept() {
    _server.listen(
      (socket) {
        if (_closed) {
          socket.destroy();
          return;
        }
        _sockets.add(socket);
        unawaited(_bridge(socket));
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
  }

  Future<void> _bridge(Socket socket) async {
    SSHForwardChannel? channel;
    try {
      channel = await _client.forwardLocal(_remoteHost, _remotePort);
      channel.stream.listen(
        socket.add,
        onDone: socket.destroy,
        onError: (Object _) => socket.destroy(),
        cancelOnError: true,
      );
      socket.listen(
        channel.sink.add,
        onDone: () {
          channel?.sink.close();
        },
        onError: (Object _) {
          channel?.sink.close();
        },
        cancelOnError: true,
      );
    } catch (_) {
      socket.destroy();
    }
  }

  /// Closes the listener and the SSH session.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final socket in List<Socket>.of(_sockets)) {
      socket.destroy();
    }
    _sockets.clear();
    await _server.close();
    _client.close();
    await _client.done;
  }
}
