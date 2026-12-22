import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

class BiometricAuth {
  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<bool> available() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    try {
      return await _auth.canCheckBiometrics &&
          (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> verify() async {
    if (!await available()) return false;
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Khalid Networks staff workspace',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: false),
      );
    } catch (_) {
      return false;
    }
  }
}
