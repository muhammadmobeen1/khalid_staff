import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  static const _key = 'khalid_networks_staff_session';
  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> read() => _storage.read(key: _key);
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  static const _biometricKey = 'khalid_networks_staff_biometric';
  Future<bool> biometricEnabled() async => await _storage.read(key: _biometricKey) == '1';
  Future<void> setBiometricEnabled(bool enabled) async {
    if (enabled) {
      await _storage.write(key: _biometricKey, value: '1');
    } else {
      await _storage.delete(key: _biometricKey);
    }
  }
  Future<void> clear() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _biometricKey);
  }
}
