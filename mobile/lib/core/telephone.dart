import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const _agenda = MethodChannel('org.oyobiso.stepup/agenda');

/// Ouvre l'agenda du téléphone sur un nouvel événement déjà rempli : la personne l'enregistre elle-même, sans autorisation à donner.
/// Ailleurs que sur Android, ou sans application d'agenda, propose le fichier [ics].
Future<void> ajouterAgenda({required String titre, required DateTime debut, required DateTime fin, required String lieu, required String note, required String ics}) async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await _agenda.invokeMethod<void>('ajouter', {'titre': titre, 'debut': debut.millisecondsSinceEpoch, 'fin': fin.millisecondsSinceEpoch, 'lieu': lieu, 'note': note});
      return;
    } on PlatformException {
      // Aucune application d'agenda : on passe au fichier.
    } on MissingPluginException {
      // Idem.
    }
  }
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(utf8.encode(ics), mimeType: 'text/calendar', name: 'rendez-vous.ics')], fileNameOverrides: ['rendez-vous.ics']));
}

/// Ouvre un lien ou compose un numéro hors de l'application. Faux si rien ne peut l'ouvrir.
Future<bool> ouvrirDehors(Uri u) async {
  if (!const {'https', 'http', 'tel'}.contains(u.scheme)) return false;
  try {
    return await launchUrl(u, mode: LaunchMode.externalApplication);
  } on PlatformException {
    return false;
  }
}

Uri appel(String numero) => Uri(scheme: 'tel', path: numero.replaceAll(RegExp(r'[^\d+]'), ''));

/// Empêche (ou non) l'écran de s'éteindre tout seul : contrôle des entrées, QR code présenté à une salle.
Future<void> garderAllume(bool oui) => _regler('allumer', oui);

/// Bloque (ou non) les captures d'écran. Android seulement ; l'écran s'affiche normalement si le téléphone ne sait pas le faire.
Future<void> bloquerCaptures(bool oui) => _regler('proteger', oui);

Future<void> _regler(String methode, bool oui) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _agenda.invokeMethod<void>(methode, {'oui': oui});
  } on PlatformException {
    // L'écran suit le réglage du téléphone.
  } on MissingPluginException {
    // Idem.
  }
}
