import 'dart:async';
import 'dart:io';

abstract interface class ConnectivityService {
  /// `true` if the internet looks reachable. Never throws.
  Future<bool> get isConnected;
}

/// Dependency-free implementation using a short, bounded DNS lookup.
class ConnectivityServiceImpl implements ConnectivityService {
  const ConnectivityServiceImpl({
    this.lookupHost = 'one.one.one.one',
    this.timeout = const Duration(seconds: 2),
  });

  final String lookupHost;

  final Duration timeout;

  @override
  Future<bool> get isConnected async {
    try {
      final result = await InternetAddress.lookup(lookupHost).timeout(timeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return true;
    }
  }
}
