import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Rangement chiffré du téléphone (Keystore Android, Trousseau iOS) : jeton de renouvellement, et brouillons pas encore envoyés.
abstract class Coffre {
  Future<String?> lire();
  Future<void> ecrire(String? jeton);

  /// Copie de secours d'une saisie que le serveur n'a pas reçue. null : effacer.
  Future<String?> lireSecours(String cle);
  Future<void> ecrireSecours(String cle, String? v);

  /// Efface toutes les copies de secours (déconnexion).
  Future<void> viderSecours();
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

  static const _prefixe = 'secours_';
  @override
  Future<String?> lireSecours(String cle) async {
    try {
      return await _s.read(key: '$_prefixe$cle');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> ecrireSecours(String cle, String? v) async {
    try {
      v == null ? await _s.delete(key: '$_prefixe$cle') : await _s.write(key: '$_prefixe$cle', value: v);
    } catch (_) {
      // Une copie de secours manquée ne doit pas gêner la saisie.
    }
  }

  @override
  Future<void> viderSecours() async {
    try {
      for (final k in (await _s.readAll()).keys) {
        if (k.startsWith(_prefixe)) await _s.delete(key: k);
      }
    } catch (_) {
      // Coffre illisible : il sera vidé à la prochaine lecture du jeton.
    }
  }
}

/// Coffre en mémoire, pour les tests.
class CoffreMemoire implements Coffre {
  CoffreMemoire([this.jeton]);
  String? jeton;
  @override
  Future<String?> lire() async => jeton;
  @override
  Future<void> ecrire(String? j) async => jeton = j;
  final secours = <String, String>{};
  @override
  Future<String?> lireSecours(String cle) async => secours[cle];
  @override
  Future<void> ecrireSecours(String cle, String? v) async => v == null ? secours.remove(cle) : secours[cle] = v;
  @override
  Future<void> viderSecours() async => secours.clear();
}
