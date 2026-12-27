import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Rangement chiffré du téléphone (Keystore Android, Trousseau iOS). Seul le jeton de renouvellement y est écrit.
abstract class Coffre {
  Future<String?> lire();
  Future<void> ecrire(String? jeton);
}

class CoffreTelephone implements Coffre {
  static const _cle = 'su_refresh';
  final _s = const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device));

  @override
  Future<String?> lire() async {
    try {
      return await _s.read(key: _cle);
    } catch (_) {
      // Clé du téléphone perdue (restauration, changement de verrouillage) : on repart d'une session vide.
      await _s.deleteAll();
      return null;
    }
  }

  @override
  Future<void> ecrire(String? jeton) => jeton == null ? _s.delete(key: _cle) : _s.write(key: _cle, value: jeton);
}

/// Coffre en mémoire, pour les tests.
class CoffreMemoire implements Coffre {
  CoffreMemoire([this.jeton]);
  String? jeton;
  @override
  Future<String?> lire() async => jeton;
  @override
  Future<void> ecrire(String? j) async => jeton = j;
}
