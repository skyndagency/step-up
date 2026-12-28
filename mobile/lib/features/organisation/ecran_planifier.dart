import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart' show isole;
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../agenda/rendez_vous.dart';
import '../coordination/candidatures.dart' show CandidatureRecue;
import '../emplois/emplois.dart';

/// Créneaux de 07:00 à 20:00, comme sur le serveur (backend/jobs/agenda.py).
const _ouvre = 7 * 60, _ferme = 20 * 60;
int enMinutes(String h) => int.parse(h.substring(0, 2)) * 60 + int.parse(h.substring(3));
String enHeure(int m) => '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}';

/// Entretien, ou convocation d'un candidat retenu : date, heure, lieu et consignes. Le créneau rejoint les deux agendas.
class EcranPlanifier extends ConsumerStatefulWidget {
  const EcranPlanifier(this.a, this.offre, {super.key, required this.convocation, this.actuel});
  final CandidatureRecue a;
  final String offre;
  final bool convocation;
  final RendezVous? actuel;
  @override
  ConsumerState<EcranPlanifier> createState() => _EcranPlanifierState();
}

class _EcranPlanifierState extends ConsumerState<EcranPlanifier> {
  late final _r = widget.actuel?.convocation == widget.convocation && !(widget.actuel?.annule ?? true) ? widget.actuel : null;
  late final _moi = ref.read(moiProvider);
  late String _jour = _r?.jour ?? _premier(), _de = _r?.de ?? '10:00', _a = _r?.a ?? (widget.convocation ? '11:00' : '10:45');
  late bool _visio = _r?.visio ?? false;
  late final Json _l = objet(_r?.j['lieu']);
  late final _adresse = TextEditingController(text: texte(_l['adresse'])), _salle = TextEditingController(text: texte(_l['salle'])), _lien = TextEditingController(text: texte(_l['lien']));
  late final _contact = TextEditingController(text: _r == null ? '${_moi?.prenom ?? ''} ${_moi?.nom ?? ''}'.trim() : texte(_l['contact'])), _tel = TextEditingController(text: _r == null ? _moi?.telephone : texte(_l['contact_tel']));
  late final _note = TextEditingController(text: _r?.note);
  bool _touche = false, _envoi = false;
  String? _erreur;

  /// Demain, sauf un dimanche.
  static String _premier() {
    final n = DateTime.now(), d = DateTime(n.year, n.month, n.day + 1);
    return (d.weekday == DateTime.sunday ? DateTime(d.year, d.month, d.day + 1) : d).toIso8601String().substring(0, 10);
  }

  @override
  void dispose() {
    for (final t in [_adresse, _salle, _lien, _contact, _tel, _note]) {
      t.dispose();
    }
    super.dispose();
  }

  /// Rendez-vous qui gêne ce créneau, dans mon agenda ou dans celui du candidat.
  Json? _gene(Emplois? e) => _geneA(e, _jour, enMinutes(_de), enMinutes(_a));

  Json? _geneA(Emplois? e, String jour, int de, int a) {
    final genre = widget.convocation ? 'convocation' : 'entretien', etudiant = 'srv-u${widget.a.etudiant['srv']}', entreprise = 'srv-u${objet(widget.a.j['_entreprise'])['srv']}';
    for (final b in liste(e?.j['busy'])) {
      if (b['date'] != jour || b['application_id'] == widget.a.id && b['kind'] == genre || b['student_id'] != etudiant && b['entreprise_id'] != entreprise) continue;
      if (de < enMinutes(texte(b['end'])) && a > enMinutes(texte(b['start']))) return b;
    }
    return null;
  }

  /// Premier créneau de même durée, du lundi au vendredi de 8 h à 18 h, dans les 30 jours. Faux : aucun.
  bool _prochainLibre(Emplois? e) {
    final duree = (enMinutes(_a) - enMinutes(_de)).clamp(15, _ferme - _ouvre), depart = DateTime.parse(_jour), tot = DateTime.now().add(const Duration(hours: 1));
    for (var k = 0; k < 30; k++) {
      final d = DateTime(depart.year, depart.month, depart.day + k);
      if (d.weekday > DateTime.friday) continue;
      final iso = d.toIso8601String().substring(0, 10);
      for (var m = 8 * 60; m + duree <= 18 * 60; m += 15) {
        if (DateTime(d.year, d.month, d.day, 0, m).isBefore(tot) || _geneA(e, iso, m, m + duree) != null) continue;
        _jour = iso;
        _de = enHeure(m);
        _a = enHeure(m + duree);
        return true;
      }
    }
    return false;
  }

  Future<void> _envoyer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final e = ref.read(emploisProvider).value, b = _gene(e);
    final faute = enMinutes(_a) - enMinutes(_de) < 15
        ? tr('Durée minimale : 15 minutes.')
        : !(DateTime.tryParse('${_jour}T$_de')?.isAfter(DateTime.now()) ?? false)
            ? tr('Le rendez-vous doit être dans le futur.')
            : b != null
                ? tr('Créneau déjà pris de {a} à {b}. Choisissez une autre heure.', {'a': texte(b['start']), 'b': texte(b['end'])})
                : _visio
                    ? (RegExp(r'^https?://\S+\.\S+').hasMatch(_lien.text.trim()) ? null : tr('Indiquez un lien de visioconférence valide (https://…).'))
                    : _adresse.text.trim().length < 8
                        ? tr('Indiquez l’adresse précise du rendez-vous.')
                        : _contact.text.trim().isEmpty
                            ? tr('Indiquez la personne à demander sur place.')
                            : null;
    setState(() => _erreur = faute ?? (_note.text.trim().length < 20 ? tr('Écrivez les consignes pour le candidat (20 caractères minimum).') : null));
    if (_erreur != null) return;
    if (widget.convocation && _r == null && !await confirmer(context, titre: tr('Retenir {x} ?', {'x': isole(widget.a.nom)}), texte: tr('Le candidat et la Coordination sont prévenus. Cette décision ne se reprend pas.'), oui: tr('Retenir et convoquer'))) return;
    if (!mounted) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), statut = widget.convocation ? 'retenue' : 'entretien';
    setState(() => _envoi = true);
    try {
      await envoyer(
          () => api.post('/jobs/candidatures/${widget.a.srv}/', {
                'action': 'ent',
                'status': statut,
                'appointment': {'date': _jour, 'start': _de, 'end': _a, 'mode': _visio ? 'visio' : 'site', 'adresse': _adresse.text.trim(), 'salle': _salle.text.trim(), 'contact': _contact.text.trim(), 'contact_tel': _tel.text.trim(), 'lien': _lien.text.trim(), 'note': _note.text.trim()},
                'interview': <String, dynamic>{},
              }),
          fait: () async => liste(objet(await api.get('/jobs/sync/'))['appointments']).any((x) => x['application_id'] == widget.a.id && x['date'] == _jour && x['start'] == _de && x['end'] == _a && x['status'] == 'confirme'));
    } on ErreurApi catch (x) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = messageEnvoi(x);
        });
      }
      return;
    }
    k.invalidate(emploisProvider);
    if (!mounted) return;
    dire(context, widget.convocation ? tr('Convocation envoyée, ajoutée aux deux agendas.') : tr('Entretien fixé, ajouté aux deux agendas.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final n = DateTime.now(), b = _gene(ref.watch(emploisProvider).value);
    List<Choix> heures(int de, int a) => [for (var m = de; m <= a; m += 15) Choix(enHeure(m), enHeure(m))];
    void note(VoidCallback f) => setState(() {
          _touche = true;
          _erreur = null;
          f();
        });
    final modele = widget.convocation
        ? tr('Félicitations, vous êtes retenu(e). Présentez-vous 15 minutes en avance avec une pièce d’identité, votre carte STEP-Up et vos diplômes originaux.')
        : tr('Présentez-vous 10 minutes en avance avec une pièce d’identité et votre carte STEP-Up. L’entretien dure environ 45 minutes.');
    return EcranFormulaire(
        titre: widget.convocation ? tr('Convoquer le candidat retenu') : tr('Fixer un entretien'),
        modifie: () => _touche,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(widget.convocation ? tr('Envoyer la convocation') : tr('Envoyer l’invitation'), icone: 'send', action: _envoyer)],
        enfants: [
          TitreEcran(widget.a.nom, texte: [widget.offre, tr('Le candidat reçoit un message avec toutes ces informations.')].where((x) => x.isNotEmpty).join('\n')),
          ChampDate(tr('Jour'), valeur: _jour, min: DateTime(n.year, n.month, n.day), max: DateTime(n.year + 1, 12, 31), change: (v) => note(() => _jour = v)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
            Expanded(
                child: ChampListe(tr('Début'), valeur: _de, choix: heures(_ouvre, _ferme - 15), change: (x) => note(() {
                      final duree = (enMinutes(_a) - enMinutes(_de)).clamp(15, _ferme - _ouvre);
                      _de = x.valeur;
                      _a = enHeure((enMinutes(_de) + duree).clamp(_ouvre, _ferme));
                    }))),
            Expanded(child: ChampListe(tr('Fin'), valeur: _a, choix: heures(enMinutes(_de) + 15, _ferme), change: (x) => note(() => _a = x.valeur))),
          ]),
          if (b != null) Alerte(tr('Créneau déjà pris de {a} à {b}. Choisissez une autre heure.', {'a': texte(b['start']), 'b': texte(b['end'])}), ton: Ton.erreur) else Alerte(tr('Créneau libre dans les deux agendas.'), ton: Ton.ok),
          Lien(tr('Prochain créneau libre'), action: () => note(() {
                if (!_prochainLibre(ref.read(emploisProvider).value)) _erreur = tr('Aucun créneau libre dans les 30 jours.');
              })),
          ChoixSegments(libelle: tr('Où ?'), options: {'site': tr('Sur place'), 'visio': tr('Visioconférence')}, valeur: _visio ? 'visio' : 'site', change: (v) => note(() => _visio = v == 'visio')),
          if (_visio)
            Champ(tr('Lien de la visioconférence'), controle: _lien, clavier: TextInputType.url, indice: 'https://…', change: (_) => _touche = true)
          else ...[
            Champ(tr('Adresse précise'), controle: _adresse, max: 300, capitales: TextCapitalization.sentences, indice: tr('Avenue, numéro, commune, ville'), change: (_) => _touche = true),
            Champ(tr('Salle ou étage'), controle: _salle, facultatif: true, max: 120, change: (_) => _touche = true),
            Champ(tr('Personne à demander sur place'), controle: _contact, max: 120, capitales: TextCapitalization.words, change: (_) => _touche = true),
            Champ(tr('Son téléphone'), controle: _tel, facultatif: true, max: 32, clavier: TextInputType.phone, change: (_) => _touche = true),
          ],
          Champ(tr('Consignes pour le candidat'), controle: _note, lignes: 4, max: 2000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, change: (_) => _touche = true),
          Lien(tr('Utiliser le texte proposé'), action: () => note(() => _note.text = modele)),
          if (_r != null) Text(tr('L’ancien créneau du {x} est remplacé.', {'x': jour(lireDate(_r.jour))})),
        ]);
  }
}
