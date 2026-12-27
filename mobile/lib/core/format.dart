import 'package:intl/intl.dart';

import 'langue.dart';

String _loc() => langueActuelle == 'ar' ? 'ar' : langueActuelle;
DateTime? lireDate(Object? iso) => iso is String ? DateTime.tryParse(iso)?.toLocal() : null;

/// « 28 décembre 2026 »
String jour(DateTime? d) => d == null ? '' : DateFormat.yMMMMd(_loc()).format(d);

/// « lundi 28 décembre 2026 »
String jourComplet(DateTime d) {
  final s = DateFormat.yMMMMEEEEd(_loc()).format(d);
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// « 5 000 FC », « 12,50 USD »
String montant(Object? valeur, String devise) {
  final n = num.tryParse('$valeur') ?? 0;
  final t = NumberFormat(n == n.roundToDouble() ? '#,##0' : '#,##0.00', 'fr').format(n).replaceAll('\u202f', '\u00a0');
  return '$t\u00a0${devise == 'CDF' ? 'FC' : devise}';
}

/// Chiffres nationaux d'un numéro congolais, sans indicatif ni zéro initial.
String chiffresCd(String s) {
  var d = s.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00243')) d = d.substring(5);
  if (d.startsWith('243') && d.length > 9) d = d.substring(3);
  if (d.startsWith('0')) d = d.substring(1);
  return d;
}

/// « +243 820 111 222 »
String telephone(String s) {
  final d = chiffresCd(s);
  if (d.length != 9) return s;
  return '+243 ${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
}

/// Comparaison sans accents ni majuscules, comme la recherche du site.
String normaliser(String s) {
  const de = 'àâäáãçéèêëíîïìñóôöòõúûüùÿœæ’', a = 'aaaaaceeeeiiiinooooouuuuyoa\'';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString();
}
