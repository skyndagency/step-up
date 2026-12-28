import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/lecture.dart';

const _cle = 'invitation.points';

/// Code d'un lien d'invitation (« …/inscription?invite=CODE »), ou du code seul.
String codeParrain(String s) {
  final c = (RegExp(r'[?&]invite=([A-Za-z0-9]+)').firstMatch(s)?.group(1) ?? s).toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  return c.length > 12 ? c.substring(0, 12) : c;
}

/// Prénom de la personne qui invite. null : le code n'est plus valable.
Future<String?> lireParrain(Api api, String code) async {
  try {
    return texte(objet(await api.get('/points/invitation/$code/'))['prenom']);
  } on ErreurApi catch (e) {
    if (e.code == 404) return null;
    rethrow;
  }
}

/// Le code attend la fin de l'inscription, même si l'application se ferme entre-temps.
Future<void> garderParrain(String code) async {
  final p = await SharedPreferences.getInstance();
  code.isEmpty ? await p.remove(_cle) : await p.setString(_cle, code);
}

/// Relie le nouvel étudiant à la personne qui l'a invité. Sans réseau, l'envoi se refera à la prochaine ouverture. Renvoie son nom.
Future<String?> relierParrain(Api api) async {
  try {
    final code = (await SharedPreferences.getInstance()).getString(_cle) ?? '';
    if (code.isEmpty) return null;
    try {
      final nom = texte(objet(await api.post('/points/espace/parrain/', {'code': code}))['parrain']);
      await garderParrain('');
      return nom;
    } on ErreurApi catch (e) {
      if (const {404, 409, 422}.contains(e.code)) await garderParrain('');
    }
  } catch (e) {
    debugPrint('Invitation non reliée : $e');
  }
  return null;
}
