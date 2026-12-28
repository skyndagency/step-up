import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'effacer_web.dart' if (dart.library.io) 'effacer.dart';

/// Fichier prêt à être envoyé.
class Fichier {
  const Fichier(this.nom, this.octets, this.type);
  final String nom, type;
  final Uint8List octets;
}

/// Refus d'un fichier, avec un message prêt à afficher (en français, passé à `tr` par l'écran).
class ErreurFichier implements Exception {
  const ErreurFichier(this.message);
  final String message;
}

enum Source { camera, galerie, fichier }

const tailleMax = 5 * 1024 * 1024;

/// Image faite pour être vue dans l'application (couverture, affiche, portrait) : inutile d'envoyer davantage.
const coteEcran = 1400;

/// Image redressée, réduite et réencodée en JPEG : poids maîtrisé, position GPS et autres métadonnées supprimées.
class ImagePrete {
  const ImagePrete(this.octets, this.largeur, this.hauteur);
  final Uint8List octets;
  final int largeur, hauteur;
}

ImagePrete? _preparer((Uint8List, int) x) {
  try {
    final lue = img.decodeImage(x.$1);
    if (lue == null) return null;
    var i = img.bakeOrientation(lue);
    final grand = i.width > i.height ? i.width : i.height;
    if (grand > x.$2) i = img.copyResize(i, width: (i.width * x.$2 / grand).round(), height: (i.height * x.$2 / grand).round(), interpolation: img.Interpolation.average);
    // Fond blanc sous une image transparente ; une image neuve n'a aucune métadonnée.
    final f = img.Image(width: i.width, height: i.height)..clear(img.ColorRgb8(255, 255, 255));
    img.compositeImage(f, i);
    return ImagePrete(img.encodeJpg(f, quality: 86), f.width, f.height);
  } catch (_) {
    return null; // image abîmée : la bibliothèque lève des erreurs variées
  }
}

/// Prépare une image dans une tâche à part, pour ne pas figer l'écran.
Future<ImagePrete> preparerImage(Uint8List octets, {int cote = 2000}) async {
  final r = await compute(_preparer, (await _alleger(octets, cote), cote));
  if (r == null) throw const ErreurFichier('Image illisible. Utilisez une photo JPG ou PNG.');
  return r;
}

/// Une photo de 48 millions de points prendrait 200 Mo une fois ouverte : elle est d'abord réduite par le système.
Future<Uint8List> _alleger(Uint8List octets, int cote) async {
  if (octets.length < 2 * 1024 * 1024) return octets;
  try {
    final codec = await ui.instantiateImageCodecWithSize(await ui.ImmutableBuffer.fromUint8List(octets), getTargetSize: (l, h) {
      final grand = l > h ? l : h;
      return grand <= cote ? const ui.TargetImageSize() : ui.TargetImageSize(width: (l * cote / grand).round(), height: (h * cote / grand).round());
    });
    final i = (await codec.getNextFrame()).image;
    final o = await i.toByteData(format: ui.ImageByteFormat.png);
    i.dispose();
    codec.dispose();
    return o == null ? octets : o.buffer.asUint8List();
  } catch (_) {
    return octets; // la préparation habituelle dira si l'image est illisible
  }
}

String _jpg(String nom) => '${nom.replaceFirst('scaled_', '').replaceFirst(RegExp(r'\.[^.]*$'), '')}.jpg'; // « scaled_ » : préfixe ajouté par le sélecteur

/// Photo prise juste avant qu'Android ne ferme l'application pour libérer de la mémoire. null : aucune.
Future<Fichier?> photoPerdue() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final x = (await ImagePicker().retrieveLostData()).file;
    if (x == null) return null;
    final o = await x.readAsBytes();
    await effacerCopie(x.path);
    return Fichier(_jpg(x.name), (await preparerImage(o)).octets, 'image/jpeg');
  } catch (_) {
    return null;
  }
}

/// Plusieurs images de la galerie, préparées comme les autres. Celles qui sont illisibles sont laissées de côté.
Future<List<Fichier>> choisirImages({required int max, int cote = 2000}) async {
  final List<XFile> l;
  try {
    l = await ImagePicker().pickMultiImage(maxWidth: cote.toDouble(), maxHeight: cote.toDouble(), imageQuality: 92, requestFullMetadata: false, limit: max < 2 ? null : max);
  } catch (_) {
    throw const ErreurFichier('Fichier inaccessible. Autorisez l’accès ou choisissez un autre fichier.');
  }
  final r = <Fichier>[];
  for (final x in l.take(max)) {
    try {
      r.add(Fichier(_jpg(x.name), (await preparerImage(await x.readAsBytes(), cote: cote)).octets, 'image/jpeg'));
    } on ErreurFichier {
      // Image illisible : les autres continuent.
    }
    await effacerCopie(x.path);
  }
  if (l.isNotEmpty && r.isEmpty) throw const ErreurFichier('Format non accepté : utilisez une image JPG ou PNG.');
  return r;
}

/// Fait choisir un fichier. null : la personne a renoncé. [pdf] et [images] : formats acceptés.
/// [max] : poids accepté, 5 ou 10 Mo. [cote] : plus grand côté de l'image envoyée. Les images sont préparées par [preparerImage] ; un PDF part tel quel.
Future<Fichier?> choisirFichier(Source source, {bool pdf = true, bool images = true, int max = tailleMax, int cote = 2000}) async {
  String nom;
  Uint8List o;
  try {
    if (source == Source.fichier) {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: [if (pdf) 'pdf', if (images) ...['jpg', 'jpeg', 'png']]);
      if (f == null) return null;
      nom = f.name;
      final x = f.xFile;
      if (await x.length() > 25 * 1024 * 1024) throw ErreurFichier(max == tailleMax ? 'Fichier trop lourd : 5 Mo maximum.' : 'Fichier trop lourd : 10 Mo maximum.');
      o = await x.readAsBytes();
      if (!kIsWeb) await FilePicker.clearTemporaryFiles().catchError((_) {});
    } else {
      final x = await ImagePicker().pickImage(source: source == Source.camera ? ImageSource.camera : ImageSource.gallery, maxWidth: cote.toDouble(), maxHeight: cote.toDouble(), imageQuality: 92, requestFullMetadata: false);
      if (x == null) return null;
      nom = x.name;
      o = await x.readAsBytes();
      await effacerCopie(x.path);
    }
  } on ErreurFichier {
    rethrow;
  } catch (_) {
    throw const ErreurFichier('Fichier inaccessible. Autorisez l’accès ou choisissez un autre fichier.');
  }
  final estPdf = o.length > 4 && String.fromCharCodes(o.take(5)) == '%PDF-';
  if (estPdf ? !pdf : !images) throw ErreurFichier(images ? 'Format non accepté : utilisez une image JPG ou PNG.' : 'Format non accepté : utilisez un fichier PDF.');
  if (!estPdf) {
    if (nom.toLowerCase().endsWith('.pdf')) throw const ErreurFichier('Ce PDF est abîmé ou illisible.');
    o = (await preparerImage(o, cote: cote)).octets;
    nom = _jpg(nom);
  }
  if (o.length > max) throw ErreurFichier(max == tailleMax ? 'Fichier trop lourd : 5 Mo maximum.' : 'Fichier trop lourd : 10 Mo maximum.');
  return Fichier(nom, o, estPdf ? 'application/pdf' : 'image/jpeg');
}
