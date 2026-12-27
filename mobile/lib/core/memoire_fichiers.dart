import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'memoire.dart';

Memoire ouvrirMemoire() => MemoireFichiers(() async => Directory('${(await getApplicationSupportDirectory()).path}/hors-ligne'));

/// Un fichier par réponse. Les accès se suivent : une écriture en cours ne survit jamais à un effacement.
/// Une panne du stockage (téléphone plein) prive seulement de la lecture hors ligne.
class MemoireFichiers implements Memoire {
  MemoireFichiers(this._ouvrir);
  final Future<Directory> Function() _ouvrir;
  Future<void> _suite = Future.value();

  Future<T?> _apres<T>(Future<T?> Function(Directory) f) {
    final r = _suite.then((_) async {
      try {
        return await f(await _ouvrir());
      } catch (_) {
        return null;
      }
    });
    _suite = r;
    return r;
  }

  File _fichier(Directory d, String cle) => File('${d.path}/${sha256.convert(utf8.encode(cle))}');

  @override
  Future<String?> lire(String cle) => _apres((d) async {
        final f = _fichier(d, cle);
        return await f.exists() ? await f.readAsString() : null;
      });

  @override
  Future<void> ecrire(String cle, String v) => _apres<void>((d) async {
        await d.create(recursive: true);
        // Écrit à côté puis renommé : une coupure ne laisse jamais un fichier à moitié écrit.
        final f = _fichier(d, cle), t = File('${f.path}.tmp');
        await t.writeAsString(v, flush: true);
        await t.rename(f.path);
      });

  @override
  Future<void> vider() => _apres<void>((d) async {
        if (await d.exists()) await d.delete(recursive: true);
      });
}
