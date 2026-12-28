import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'ecran_election.dart' show PhotoCandidat;
import 'elections.dart';

/// Résultats publiés à la clôture, poste par poste.
class Resultats extends StatelessWidget {
  const Resultats(this.e, {super.key});
  final Election e;
  @override
  Widget build(BuildContext context) {
    final c = context.c, t = e.concernes, fiches = {for (final p in e.postes) for (final x in p.candidats) x.id: x};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      if (t != null && t > 0) Jauge(libelle: tr('Participation'), valeur: '${(100 * e.bulletins / t).round()}\u00a0%', part: e.bulletins / t),
      for (final p in e.resultats)
        Bloc(enfants: [
          TitrePartie(texte(p['title'])),
          Text(tr('{s} siège(s) · {b} vote(s) blanc(s)', {'s': nombre(p['seats']), 'b': nombre(p['blank'])}), style: Textes.caption.copyWith(color: c.ink3)),
          if (p['tie'] == true) Alerte(tr('Égalité au dernier siège : la Coordination départage selon le règlement.'), ton: Ton.attente),
          for (final x in liste(p['candidates']))
            Row(spacing: 12, children: [
              if (fiches[nombre(x['id'])] case final f?) PhotoCandidat(e.id, f, taille: 40),
              Expanded(child: Jauge(
                libelle: x['elected'] == true ? tr('{x} · élu(e)', {'x': isole(texte(x['name']))}) : texte(x['name']),
                valeur: tr('{n} voix · {p} %', {'n': nombre(x['votes']), 'p': '${x['share']}'.replaceFirst(RegExp(r'\.0$'), '')}),
                part: ((x['share'] as num?) ?? 0) / 100,
                forte: x['elected'] == true)),
            ]),
        ]),
    ]);
  }
}

String _contenu(Json b) {
  final n = objet(b['choices']).values.fold<int>(0, (n, x) => n + (x is List ? x.length : 0));
  return n == 0 ? tr('Vote blanc') : tr('{n} choix', {'n': n});
}

/// Urne publique : retrouver son bulletin par son reçu, et refaire le contrôle des empreintes sur le téléphone.
class VueUrne extends ConsumerStatefulWidget {
  const VueUrne(this.id, {super.key});
  final String id;
  @override
  ConsumerState<VueUrne> createState() => _VueUrneState();
}

class _VueUrneState extends ConsumerState<VueUrne> {
  final _recu = TextEditingController();
  String? _cherche;
  Urne? _controlee;
  int? _rupture;
  bool _tout = false;
  @override
  void dispose() {
    _recu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, etat = ref.watch(urneProvider(widget.id)), u = etat.value;
    if (u == null) {
      return etat.hasError && !etat.isLoading
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [Alerte(messageErreur(etat.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () => ref.invalidate(urneProvider(widget.id)))])
          : const Squelette(hauteur: 240);
    }
    final trouve = _cherche == null ? null : u.cherche(_cherche!);
    final vus = _tout || u.total <= 12 ? u.bulletins : u.bulletins.sublist(u.total - 12);
    return Bloc(enfants: [
      TitrePartie(tr('Urne publique')),
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(u.intacte ? tr('Urne intacte') : tr('Anomalie au bulletin n° {n}', {'n': u.rupture ?? 0}), ton: u.intacte ? Ton.ok : Ton.erreur)),
      Text(u.close ? tr('Le vote est clos : le contenu des bulletins est publié, sans aucun nom.') : tr('Le contenu des bulletins reste caché jusqu’à la clôture.'), style: context.corps.copyWith(color: c.ink2)),
      Champ(tr('Mon reçu'), controle: _recu, indice: 'R-XXXX-XXXX-XX', icone: 'search', capitales: TextCapitalization.characters, action: TextInputAction.search),
      // La recherche se fait sur le téléphone : le reçu n'est jamais envoyé avec le compte.
      Bouton(tr('Retrouver mon bulletin'), genre: Genre.secondaire, petit: true, action: () {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _cherche = _recu.text.trim().isEmpty ? null : _recu.text);
      }),
      if (_cherche != null) trouve == null ? Alerte(tr('Aucun bulletin avec ce reçu.'), ton: Ton.erreur) : Alerte(tr('Votre bulletin est bien dans l’urne : n° {n}.', {'n': nombre(trouve['seq'])}), ton: Ton.ok),
      Bouton(tr('Contrôler l’urne sur mon téléphone'), genre: Genre.discret, petit: true, icone: 'shield', action: () => setState(() {
            _rupture = u.verifier();
            _controlee = u;
          })),
      if (identical(_controlee, u)) _rupture == null ? Alerte(tr('Contrôle fait : les {n} bulletin(s) s’enchaînent sans rupture.', {'n': u.total}), ton: Ton.ok) : Alerte(tr('Rupture de la chaîne au bulletin n° {n}.', {'n': _rupture!}), ton: Ton.erreur),
      if (u.total == 0) Text(tr('Aucun bulletin pour le moment.'), style: context.corps.copyWith(color: c.ink3)),
      for (final b in vus)
        MergeSemantics(
            child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line)), color: trouve != null && trouve['seq'] == b['seq'] ? c.okBg : null),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 40, child: Text('${b['seq']}', style: Textes.label.copyWith(color: c.ink3))),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(texte(b['receipt']), textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 13, color: c.ink)),
                    Text(texte(b['hash']).length > 16 ? '${texte(b['hash']).substring(0, 10)}…${texte(b['hash']).substring(texte(b['hash']).length - 6)}' : texte(b['hash']), textDirection: TextDirection.ltr, style: Textes.caption.copyWith(color: c.ink3)),
                  ])),
                  if (u.close) Text(_contenu(b), style: Textes.caption.copyWith(color: c.ink2)),
                ]))),
      if (u.total > 12) Bouton(_tout ? tr('Voir les 12 derniers') : tr('Voir les {n} bulletins', {'n': u.total}), genre: Genre.discret, petit: true, action: () => setState(() => _tout = !_tout)),
    ]);
  }
}
