import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'memoire.dart';

Memoire ouvrirMemoire() => MemoireFichiers(() async => Directory('${(await getApplicationSupportDirectory()).path}/hors-ligne'));

/// Un fichier par réponse. Les accès se suivent : une écriture en cours ne survit jamais à un effacement.
/// Une panne du stockage (téléphone plein) prive seulement de la lecture hors ligne.
class MemoireFichiers implements Memoire {
  MemoireFichiers(this._ouvrir, {this.placeImages = 30 * 1024 * 1024});

  /// Place laissée aux images : au-delà, les plus anciennes sont effacées.
  final int placeImages;
  final Future<Directory> Function() _ouvrir;
  Future<void> _suite = Future.value();

  /// Les images ont leur propre file : une liste illustrée ne retarde pas la lecture des écrans.
  Future<void> _suiteImages = Future.value();
  int? _total;

  Future<T?> _apres<T>(Future<T?> Function(Directory) f, {bool image = false}) {
    final r = (image ? _suiteImages : _suite).then((_) => _proteger(f));
    image ? _suiteImages = r : _suite = r;
    return r;
  }

  Future<T?> _proteger<T>(Future<T?> Function(Directory) f) async {
    try {
      return await f(await _ouvrir());
    } catch (_) {
      return null;
    }
  }

  File _fichier(Directory d, String cle) => File('${d.path}/${sha256.convert(utf8.encode(cle))}');

  @override
  Future<String?> lire(String cle) => _apres((d) async {
        final f = _fichier(d, cle);
        return await f.exists() ? await f.readAsString() : null;
      });

  @override
  Future<void> ecrire(String cle, String v) => _apres<void>((d) async {
        await _poser(d, _fichier(d, cle), utf8.encode(v));
      });

  /// Écrit à côté puis renommé : une coupure ne laisse jamais un fichier à moitié écrit.
  Future<void> _poser(Directory d, File f, List<int> o) async {
    await d.create(recursive: true);
    final t = File('${f.path}.tmp');
    await t.writeAsBytes(o, flush: true);
    await t.rename(f.path);
  }

  static const _suffixe = '.image';
  File _image(Directory d, String cle) => File('${_fichier(d, cle).path}$_suffixe');

  /// L'empreinte occupe le début du fichier, complétée par des espaces.
  static const _entete = 64;

  @override
  Future<ImageGardee?> lireImage(String cle) => _apres(image: true, (d) async {
        final f = _image(d, cle);
        if (!await f.exists()) return null;
        final o = await f.readAsBytes();
        return o.length <= _entete ? null : (octets: Uint8List.sublistView(o, _entete), le: await f.lastModified(), marque: latin1.decode(Uint8List.sublistView(o, 0, _entete)).trim());
      });

  @override
  Future<void> ecrireImage(String cle, Uint8List o, String marque) => _apres<void>(image: true, (d) async {
        if (marque.length > _entete) return;
        final f = _image(d, cle), avant = await f.exists() ? await f.length() : 0;
        await _poser(d, f, (BytesBuilder(copy: false)..add(latin1.encode(marque.padRight(_entete)))..add(o)).takeBytes());
        if (_total case final n?) _total = n - avant + o.length + _entete;
        if ((_total ?? placeImages + 1) > placeImages) await _alleger(d);
      });

  Future<void> _alleger(Directory d) async {
    final l = <(File, FileStat)>[
      await for (final f in d.list())
        if (f is File && f.path.endsWith(_suffixe)) (f, await f.stat())
    ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var total = 0, plein = false;
    for (final (f, s) in l) {
      plein = plein || total + s.size > placeImages;
      plein ? await f.delete() : total += s.size;
    }
    _total = total;
  }

  @override
  Future<void> effacerImage(String cle) => _apres<void>(image: true, (d) async {
        final f = _image(d, cle);
        if (await f.exists()) await f.delete();
        _total = null;
      });

  /// Attend les deux files : aucune écriture en cours ne survit à l'effacement.
  @override
  Future<void> vider() {
    final r = Future.wait([_suite, _suiteImages]).then((_) => _proteger<void>((d) async {
          _total = null;
          if (await d.exists()) await d.delete(recursive: true);
        }));
    _suite = _suiteImages = r;
    return r;
  }
}
