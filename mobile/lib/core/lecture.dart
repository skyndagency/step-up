import 'api.dart';
import 'format.dart';
import 'langue.dart';

/// Lecture prudente des réponses du serveur : une donnée absente ne fait jamais tomber un écran.
List<Json> liste(Object? l) => [for (final x in l as List? ?? const []) (x as Map).cast<String, dynamic>()];
Json objet(Object? m) => (m as Map? ?? const {}).cast<String, dynamic>();
String texte(Object? v) => '${v ?? ''}'.trim();
int? entier(Object? v) => (v as num?)?.toInt();
int nombre(Object? v) => entier(v) ?? 0;

/// « 28 décembre 2026 · 14:05 »
String moment(Object? iso) {
  final d = lireDate(iso);
  return d == null ? '' : '${jour(d)} · ${heure(d)}';
}

String heure(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// « 1,2 Mo », « 340 Ko »
String poids(int octets) => octets >= 1048576 ? '${(octets / 1048576).toStringAsFixed(1).replaceAll('.', ',')} ${tr('Mo')}' : '${(octets / 1024).ceil()} ${tr('Ko')}';

/// Un code ou un numéro garde son sens de lecture dans une phrase en arabe.
String sens(String s) => langueActuelle == 'ar' ? '\u2066$s\u2069' : s;

/// Texte libre (nom, titre) dont le sens dépend de sa première lettre.
String isole(String s) => langueActuelle == 'ar' ? '\u2068$s\u2069' : s;
