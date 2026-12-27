import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// Activités dont ce compte contrôle l'entrée (`GET /paiements/scan/`) : toutes pour la Coordination, sinon celles qu'on lui a confiées.
final entreesProvider = FutureProvider.autoDispose<List<Entree>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  final d = await lireGarde(ref, '/paiements/scan/') as Json;
  return parProximite([for (final x in liste(d['activities'])) Entree(x)], DateTime.now());
}, retry: (_, _) => null);

class Entree {
  Entree(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get code => texte(j['code']);
  String get titre => texte(j['title']);
  String get lieu => texte(j['place']);
  DateTime? get debut => lireDate(j['starts_at']);
  int get inscrits => nombre(j['paid']);
  int get entres => nombre(j['entered']);
}

/// L'activité du moment d'abord, puis les prochaines, celles sans date, et les passées en dernier.
List<Entree> parProximite(List<Entree> l, DateTime maintenant) {
  final veille = maintenant.subtract(const Duration(hours: 18));
  int rang(Entree e) => e.debut == null ? 1 : e.debut!.isBefore(veille) ? 2 : 0;
  return [...l]..sort((a, b) {
      final r = rang(a).compareTo(rang(b));
      if (r != 0 || a.debut == null || b.debut == null) return r;
      return rang(a) == 2 ? b.debut!.compareTo(a.debut!) : a.debut!.compareTo(b.debut!);
    });
}

/// [inconnue] : code absent de la liste du téléphone, sans réseau pour demander au serveur.
enum Issue { acceptee, dejaEntre, refusee, inconnue }

/// Réponse à un code présenté : celle du serveur ou, sans réseau, celle de la liste gardée ([local]).
class Controle {
  Controle(this.j);
  final Json j;
  Issue get issue => switch (j['result']) { 'ok' => Issue.acceptee, 'already' => Issue.dejaEntre, 'unknown' => Issue.inconnue, _ => Issue.refusee };
  bool get local => j['local'] == true;
  DateTime? get liste => lireDate(j['liste']);
  String get raison => texte(j['reason']);

  /// Raison dans la langue de la personne. Le titre d'une autre activité reste tel quel.
  String get raisonLue {
    final autre = RegExp(r'^Ce code est pour une autre activité : « (.*) »\.$').firstMatch(raison)?.group(1);
    return autre == null ? tr(raison) : tr('Ce code est pour une autre activité : « {x} ».', {'x': isole(autre)});
  }

  String get nom => texte(j['name']);
  String get universite => texte(j['university']);
  String get promotion => texte(j['promotion']);
  DateTime? get quand => lireDate(j['at']);
  int? get entres => entier(j['entered']);
  int? get inscrits => entier(j['paid']);
}

/// Ignore un code relu aussitôt : l'appareil photo voit le même QR code plusieurs fois par seconde.
class Filtre {
  Filtre([this.pause = const Duration(seconds: 4)]);
  final Duration pause;
  String _dernier = '';
  DateTime _vu = DateTime(0);

  /// Vrai si le code est à envoyer. Tant que le même reste devant l'appareil, la pause se prolonge.
  bool prendre(String code, DateTime t) {
    final neuf = code != _dernier || t.difference(_vu) > pause;
    _dernier = code;
    _vu = t;
    return neuf;
  }

  /// Le même code est encore devant l'appareil pendant qu'un résultat est affiché.
  void prolonger(String code, DateTime t) {
    if (code == _dernier) _vu = t;
  }

  void oublier() => _dernier = '';
}
