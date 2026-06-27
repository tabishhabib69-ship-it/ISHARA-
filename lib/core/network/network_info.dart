import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dartz/dartz.dart' as ConnectivityResult;

/// Utility to check network availability before making API calls.
///
/// Used by repositories to throw [NetworkException] early with a
/// clear "No internet" message rather than waiting for a timeout.
class NetworkInfo {
  NetworkInfo._();

  /// Returns `true` if any network interface is available.
  static Future<bool> get isConnected async {
    final result = await Connectivity().checkConnectivity();
    return !result.contains(ConnectivityResult.none);
  }
}
