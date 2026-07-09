// Regression test for the interceptor-hang bug: a throwing dependency inside an
// interceptor's async `onRequest` (e.g. flutter_secure_storage raising a
// PlatformException) must surface as a `Result.failure` — never a request that
// hangs forever with no response returned.
import 'package:flutter_test/flutter_test.dart';
import 'package:linking_dreams/config/index.dart';
import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/core/network/index.dart';

/// A token store that always throws, standing in for a keychain/keystore that
/// fails to decrypt.
class _ThrowingTokenStorage implements TokenStorage {
  @override
  Future<String?> read() async => throw StateError('keychain unavailable');

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<void> clearAll() async {}
}

/// Connectivity that always throws, to prove the connectivity guard also fails
/// closed into a Failure rather than hanging.
class _ThrowingConnectivity implements ConnectivityService {
  @override
  Future<bool> get isConnected async => throw StateError('lookup blew up');
}

void main() {
  setUpAll(AppConfig.init);

  test('throwing TokenStorage yields a Failure, not a hang', () async {
    final client = ApiClient(tokens: _ThrowingTokenStorage());

    final result = await client
        .get<dynamic>('/anything', parser: (json) => json)
        .timeout(const Duration(seconds: 2));

    expect(result.isFailure, isTrue);
  });

  test('throwing ConnectivityService yields a Failure, not a hang', () async {
    final client = ApiClient(connectivity: _ThrowingConnectivity());

    final result = await client
        .get<dynamic>('/anything', parser: (json) => json)
        .timeout(const Duration(seconds: 2));

    expect(result.isFailure, isTrue);
  });
}
