import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const accessTokenStorageKey = 'snakecare_driver_access_token';
const refreshTokenStorageKey = 'snakecare_driver_refresh_token';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

class TokenStore {
  TokenStore(this._storage);
  final FlutterSecureStorage _storage;

  Future<void> save({required String accessToken, required String refreshToken}) async {
    await _storage.write(key: accessTokenStorageKey, value: accessToken);
    await _storage.write(key: refreshTokenStorageKey, value: refreshToken);
  }

  Future<String?> readAccessToken() => _storage.read(key: accessTokenStorageKey);
  Future<String?> readRefreshToken() => _storage.read(key: refreshTokenStorageKey);

  Future<void> clear() async {
    await _storage.delete(key: accessTokenStorageKey);
    await _storage.delete(key: refreshTokenStorageKey);
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return TokenStore(ref.watch(secureStorageProvider));
});
