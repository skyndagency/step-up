import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'points.dart';

const _operateurs = ['M-Pesa', 'Airtel Money', 'Orange Money', 'Afrimoney'];

/// Échanger ses points contre de l'argent, quand un échange est ouvert : en ligne par Mobile Money, ou au siège.
class Echanger extends ConsumerStatefulWidget {
  const Echanger(this.x, {super.key});
  final Echanges x;
  @override
  ConsumerState<Echanger> createState() => _EchangerState();
}

class _EchangerState extends ConsumerState<Echanger> {
  late final _numero = TextEditingController(text: chiffresCd(widget.x.numero).length == 9 ? telephone(widget.x.numero).replaceFirst('+243 ', '') : '');
  late String _operateur = widget.x.operateur;
  String? _erreurNumero, _erreurOperateur;
  final _quantites = <int, TextEditingController>{};
  final _erreurs = <int, String>{};

  TextEditingController _q(Seance s) => _quantites.putIfAbsent(s.id, () => TextEditingController(text: s.paquet ? '1' : ''));

  @override
  void dispose() {
    _numero.dispose();
    for (final c in _quantites.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _demander(Seance s) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final n = int.tryParse(_q(s).text) ?? 0, d = chiffresCd(_numero.text);
    setState(() {
      _erreurNumero = d.length == 9 ? null : tr('Numéro incomplet : 9 chiffres après +243.');
      _erreurOperateur = _operateur.isEmpty ? tr('Choisissez votre opérateur Mobile Money.') : null;
      n >= s.min && n <= s.max ? _erreurs.remove(s.id) : _erreurs[s.id] = tr('Entre {a} et {b}.', {'a': s.min, 'b': s.max});
    });
    if (_erreurs.containsKey(s.id)) return;
    if (_erreurNumero != null || _erreurOperateur != null) return dire(context, tr('Complétez votre numéro Mobile Money en haut de la page.'));
    final numero = '+243$d';
    if (!await confirmer(context,
        titre: tr('Demander cet échange ?'),
        texte: tr('Vous donnez {n} point(s) et recevez {m} au {t} ({o}).', {'n': s.points(n), 'm': francs(s.montantDe(n)), 't': sens(telephone(numero)), 'o': _operateur}),
        oui: tr('Demander')) || !mounted) {
      return;
    }
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);
    try {
      await envoyer(() => api.post(cheminEchanges, {'seance': s.id, s.paquet ? 'paquets' : 'points': n, 'numero': numero, 'operateur': _operateur}),
          fait: () async => Echanges(objet(await api.get(cheminEchanges))).seances.any((x) => x.id == s.id && x.enAttente));
      if (mounted) dire(context, tr('Demande envoyée. Vous serez prévenu(e) du paiement.'));
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreurs[s.id] = messageErreur(e));
    }
    k.invalidate(echangesProvider);
    k.invalidate(pointsProvider);
  }

  Future<void> _annuler(String reference) async {
    if (!await confirmer(context, titre: tr('Annuler cette demande ?'), texte: tr('Les points en réserve vous sont rendus.'), oui: tr('Annuler ma demande'), danger: true) || !mounted) return;
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);
    try {
      await envoyer(() => api.supprimer('$cheminEchanges$reference/'), fait: () async => Echanges(objet(await api.get(cheminEchanges))).paiements.any((p) => p['reference'] == reference && p['statut'] == 'ANNULEE'));
      if (mounted) dire(context, tr('Demande annulée'));
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    k.invalidate(echangesProvider);
    k.invalidate(pointsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      if (x.seances.isEmpty) EtatVide(icone: 'card', titre: tr('Aucun échange ouvert'), texte: tr('Quand un échange sera ouvert pour vous, vous serez prévenu(e).')),
      if (x.seances.any((s) => s.enLigne && s.obstacle == null))
        Bloc(enfants: [
          TitrePartie(tr('Où recevoir l’argent'), petit: true),
          Champ(tr('Numéro Mobile Money'), controle: _numero, telephone: true, erreur: _erreurNumero, action: TextInputAction.done, change: (_) => _erreurNumero == null ? null : setState(() => _erreurNumero = null)),
          ChampListe(tr('Opérateur'), valeur: _operateur, choix: [for (final o in _operateurs) Choix(o, o)], erreur: _erreurOperateur, change: (v) => setState(() {
                _operateur = v.valeur;
                _erreurOperateur = null;
              })),
        ]),
      for (final s in x.seances) _seance(context, s),
      if (x.paiements.isNotEmpty) TitrePartie(tr('Mes paiements')),
      for (final p in x.paiements) _paiement(context, p),
    ]);
  }

  Widget _seance(BuildContext context, Seance s) {
    final c = context.c, n = int.tryParse(_q(s).text) ?? 0;
    return Bloc(key: ValueKey('s${s.id}'), enfants: [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(s.offre)),
      TitrePartie(isole(s.titre), petit: true),
      if (s.designe) Alerte([tr('Vous êtes désigné(e) pour cet échange.'), if (s.motif.isNotEmpty) s.motif].join(' '), ton: Ton.ok),
      if (s.source.isNotEmpty) Alerte(tr('« {x} » paye : vous y étiez. Vous pouvez échanger les points gagnés là.', {'x': isole(s.source)}), ton: Ton.ok),
      Text(s.conditions, style: Textes.caption.copyWith(color: c.ink3)),
      if (s.auSiege) Text([tr('Au siège : présentez-vous avec votre carte ou votre matricule.'), if (s.lieu.isNotEmpty) s.lieu].join('\n'), style: context.corps.copyWith(color: c.ink2)),
      if (s.enLigne)
        if (s.obstacle case final o?)
          Alerte(o, ton: Ton.attente)
        else ...[
          if (!s.paquet || s.max > 1)
            Champ(s.paquet ? tr('Nombre d’échanges ({a} à {b})', {'a': s.min, 'b': s.max}) : tr('Points à échanger ({a} à {b})', {'a': s.min, 'b': s.max}),
                controle: _q(s), clavier: TextInputType.number, max: 7, erreur: _erreurs[s.id], action: TextInputAction.done, change: (_) => setState(() => _erreurs.remove(s.id)))
          else if (_erreurs[s.id] != null)
            Alerte(_erreurs[s.id]!, ton: Ton.erreur),
          if (n >= s.min && n <= s.max) Recu([(tr('Vous donnez'), pts(s.points(n))), (tr('Vous recevez'), francs(s.montantDe(n)))]),
          Bouton(tr('Demander l’échange'), petit: true, action: () => _demander(s)),
        ],
    ]);
  }

  Widget _paiement(BuildContext context, Json p) {
    final (l, ton) = switch (texte(p['statut'])) {
      'EN_ATTENTE' => (tr('En attente de paiement'), Ton.attente),
      'PAYEE' => (tr('Payé'), Ton.ok),
      'REFUSEE' => (tr('Refusé'), Ton.erreur),
      _ => (tr('Annulé'), Ton.info),
    };
    final ref = texte(p['reference']), tel = texte(p['numero_mm']), c = context.c;
    return Bloc(key: ValueKey(ref), ecart: 8, enfants: [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(l, ton: ton)),
      Text(francs(p['montant']), style: Textes.subtitle.copyWith(color: c.ink)),
      Text([pts(nombre(p['points'])), texte(p['mode']) == 'SIEGE' ? tr('au siège') : 'Mobile Money ${sens(telephone(tel))}', moment(p['demande_le'])].join(' · '), style: Textes.caption.copyWith(color: c.ink2)),
      Text([sens(ref), if (texte(p['transaction_ref']).isNotEmpty) tr('transaction {x}', {'x': sens(texte(p['transaction_ref']))}), if (texte(p['motif']).isNotEmpty) texte(p['motif'])].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
      if (texte(p['statut']) == 'EN_ATTENTE') Bouton(tr('Annuler ma demande'), petit: true, genre: Genre.secondaire, action: () => _annuler(ref)),
    ]);
  }
}
