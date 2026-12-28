import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/envoi.dart';
import '../../../core/format.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/reference.dart';
import '../../../core/session.dart';
import '../../../design/composants.dart';
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import '../points.dart';
import 'elements.dart';
import 'formulaire.dart';
import 'gestion.dart';

const cheminSeances = '${racineGestion}seances/', cheminDemandes = '${racineGestion}conversions/?statut=EN_ATTENTE', cheminGuichet = '${racineGestion}guichet/';

/// Échanges de points contre de l'argent : campagnes, demandes en ligne à payer, guichet du siège.
class EchangesGestion extends ConsumerStatefulWidget {
  const EchangesGestion({super.key});
  @override
  ConsumerState<EchangesGestion> createState() => _EchangesGestionState();
}

class _EchangesGestionState extends ConsumerState<EchangesGestion> {
  String _o = 'campagnes';

  @override
  Widget build(BuildContext context) {
    final onglets = BandeOnglets(options: {'campagnes': tr('Échanges'), 'demandes': tr('À payer en ligne'), 'guichet': tr('Guichet du siège')}, valeur: _o, change: (v) => setState(() => _o = v));
    return switch (_o) {
      'demandes' => PageGestion(key: const ValueKey('d'), titre: tr('Échanges en argent'), onglets: onglets, chemin: cheminDemandes, enfants: (g, d) => _demandes(context, g, liste(d))),
      'guichet' => PageGestion(key: const ValueKey('g'), titre: tr('Échanges en argent'), onglets: onglets, chemin: cheminSeances, enfants: (g, d) => [_Guichet([for (final x in liste(d)) if (x['ouverte'] == true && x['au_siege'] == true && x['peut_gerer'] == true) x], g)]),
      _ => PageGestion(
          key: const ValueKey('c'),
          titre: tr('Échanges en argent'),
          onglets: onglets,
          chemin: cheminSeances,
          pied: (g, d) => [if (g.gerer) Bouton(tr('Nouvel échange'), icone: 'plus', action: () => ouvrirPage(context, _FormulaireSeance(liste(d))))],
          enfants: (g, d) => _campagnes(context, g, liste(d))),
    };
  }

  List<Widget> _campagnes(BuildContext context, Agent g, List<Json> l) => [
        corpsTexte(context, tr('Un point n’a pas de prix fixe : vous décidez le montant à chaque échange. Vous pouvez aussi faire payer une mission ou un événement précis : seuls ses présents y ont droit.')),
        if (l.isEmpty) EtatVide(icone: 'share', titre: tr('Aucun échange'), texte: tr('Créez le premier, puis proposez-le au conseil.')),
        for (final j in l)
          () {
            final s = Seance(j), designes = j['beneficiaires'] == 'DESIGNES', valide = j['conseil'] == 'APPROUVE';
            return Bloc(key: ValueKey('s${s.id}'), enfants: [
              ...teteFiche(context, j, j['ouverte'] == true ? tr('Ouvert') : valide ? tr('Fermé') : tr('Pas encore en ligne'), j['ouverte'] == true ? Ton.ok : Ton.info, joint([if (s.auSiege) tr('au siège'), if (s.enLigne) tr('en ligne'), if (lireDate(j['date_fin']) case final x?) tr('jusqu’au {x}', {'x': jour(x)})])),
              Text(s.offre, style: Textes.bodyStrong.copyWith(color: context.c.ink)),
              petitTexte(context, s.paquet ? (nombre(j['paquets_max']) > 0 ? tr('{n} échange(s) par personne', {'n': j['paquets_max']}) : tr('sans limite')) : joint([tr('minimum {n} point(s), une seule fois', {'n': s.min}), if (nombre(j['max_points']) > 0) tr('maximum {n} point(s)', {'n': j['max_points']})])),
              Recu([
                (tr('Pour qui'), s.source.isNotEmpty ? tr('Présents : {x}', {'x': isole(s.source)}) : designes ? tr('{n} désignée(s)', {'n': nombre(j['nb_designes'])}) : tr('Tous')),
                if (j['budget'] != null) (tr('Enveloppe'), francs(j['budget'])),
                (tr('Payé'), '${francs(j['paye'])} (${pts(nombre(j['points_payes']))})'),
                (tr('En attente'), '${nombre(j['demandes'])} (${francs(j['en_attente'])})'),
              ]),
              if (g.gerer && designes && !valide && j['peut_gerer'] == true) Bouton(tr('Personnes désignées'), petit: true, icone: 'users', genre: Genre.secondaire, action: () => ouvrirPage(context, _Designes(j))),
              EtatConseil('seance', j),
              if (g.gerer && valide && j['peut_gerer'] == true) Bouton(j['ouverte'] == true ? tr('Fermer l’échange') : tr('Rouvrir l’échange'), petit: true, genre: Genre.secondaire, action: () => agir(context, ref, (api) => api.patch('$cheminSeances${s.id}/', {'ouverte': j['ouverte'] != true}))),
            ]);
          }(),
      ];

  List<Widget> _demandes(BuildContext context, Agent g, List<Json> l) => [
        corpsTexte(context, tr('Envoyez le montant par Mobile Money au numéro indiqué, puis tapez la référence de la transaction. Les points sont alors retirés. En cas de refus, ils sont rendus au membre.')),
        if (l.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Rien à payer'), texte: tr('Aucune demande en attente.')),
        for (final v in l)
          Bloc(key: ValueKey('v${v['reference']}'), enfants: [
            TitrePartie(isole(texte(v['nom'])), petit: true),
            petitTexte(context, joint([sens(texte(v['matricule'])), texte(v['seance']), moment(v['demande_le'])])),
            Recu([
              (tr('Montant à envoyer'), francs(v['montant'])),
              (tr('Points'), '${nombre(v['points'])}'),
              (tr('Numéro Mobile Money'), sens(telephone(texte(v['numero_mm'])))),
              if (texte(v['operateur']).isNotEmpty) (tr('Opérateur'), texte(v['operateur'])),
              (tr('Référence'), sens(texte(v['reference']))),
            ]),
            if (g.gerer) ...[
              Bouton(tr('J’ai envoyé l’argent'), petit: true, icone: 'check', action: () => ouvrirPage(
                  context,
                  FormulaireGestion(
                      titre: tr('Paiement envoyé'),
                      initial: const {},
                      oui: tr('Enregistrer le paiement'),
                      dit: tr('Paiement enregistré : le membre est prévenu.'),
                      envoi: (api, c) => api.post(_decision(v), {'payer': true, ...c}),
                      fait: (api, _) => _traitee(api, v),
                      cases: [
                        Case.note('${isole(texte(v['nom']))} · ${francs(v['montant'])} · ${sens(telephone(texte(v['numero_mm'])))}'),
                        Case('transaction_ref', tr('Référence de la transaction'), max: 60, aide: tr('Écrite dans le message de l’opérateur.')),
                      ]))),
              Bouton(tr('Refuser'), petit: true, genre: Genre.secondaire, action: () async {
                final m = await demanderRemarque(context, titre: tr('Refuser la demande ?'), texte: tr('Le membre lira votre raison et ses points lui sont rendus.'), oui: tr('Refuser'), libelle: tr('Raison du refus'));
                if (m != null && context.mounted) await agir(context, ref, (api) => api.post(_decision(v), {'payer': false, 'motif': m}), dit: tr('Demande refusée : les points sont rendus.'), fait: (api) => _traitee(api, v));
              }),
            ],
          ]),
      ];

  String _decision(Json v) => '${racineGestion}conversions/${v['reference']}/decision/';
  Future<bool> _traitee(Api api, Json v) async => !liste(await api.get(cheminDemandes)).any((x) => x['reference'] == v['reference']);
}

class _FormulaireSeance extends ConsumerWidget {
  const _FormulaireSeance(this.l);
  final List<Json> l;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Map<String, String> choix(String chemin, String date, bool Function(Json) garder) => {for (final x in liste(ref.watch(gestionProvider(chemin)).value)) if (garder(x)) '${x['id']}': joint([isole(texte(x['titre'])), jour(lireDate(x[date]))])};
    bool est(Json v, String k, String x) => v[k] == x;
    bool paquet(Json v) => est(v, 'mode_echange', 'PAQUET');
    return FormulaireGestion(
        titre: tr('Nouvel échange'),
        initial: {'mode_echange': 'PAQUET', 'min_points': 10, 'paquet_points': 2, 'paquets_max': 1, 'au_siege': true, 'en_ligne': true, 'lieu': tr('Siège'), 'beneficiaires': 'TOUS'},
        oui: tr('Créer'),
        dit: tr('Échange créé : proposez-le au conseil.'),
        envoi: (api, c) => api.post(cheminSeances, {...c, for (final k in const ['mission', 'evenement']) if (c.containsKey(k)) k: int.tryParse('${c[k]}')}),
        fait: dansLaListe(cheminSeances, l),
        resume: (v) {
          final p = int.tryParse('${v['paquet_points']}'), m = int.tryParse('${v['paquet_montant']}'), t = int.tryParse('${v['taux']}');
          if (paquet(v)) return p == null || m == null ? null : '${tr('Le membre verra :')} ${tr('{n} point(s) contre {m}', {'n': p, 'm': francs(m)})}';
          return t == null ? null : tr('Exemple : 10 points = {m}.', {'m': francs(10 * t)});
        },
        cases: [
          Case('titre', tr('Titre'), max: 150),
          Case('mode_echange', tr('Échange proposé'), sorte: Sorte.segments, choix: {'PAQUET': tr('Par paquet (N points contre un montant)'), 'TAUX': tr('Montant par point')}),
          Case('paquet_points', tr('Points du paquet'), sorte: Sorte.nombre, si: paquet),
          Case('paquet_montant', tr('Contre (FC)'), sorte: Sorte.nombre, si: paquet),
          Case('paquets_max', tr('Nombre de fois par personne'), sorte: Sorte.nombre, si: paquet),
          Case('taux', tr('Montant pour un point (FC)'), sorte: Sorte.nombre, si: (v) => !paquet(v)),
          Case('min_points', tr('Minimum de points'), sorte: Sorte.nombre, si: (v) => !paquet(v)),
          Case('max_points', tr('Maximum par personne'), sorte: Sorte.nombre, facultatif: true, si: (v) => !paquet(v)),
          Case('budget', tr('Enveloppe totale (FC)'), sorte: Sorte.nombre),
          Case('beneficiaires', tr('Qui peut échanger'), sorte: Sorte.liste, choix: {'TOUS': tr('Tous les étudiants'), 'MISSION': tr('Les présents d’une mission'), 'EVENEMENT': tr('Les présents d’un événement'), 'DESIGNES': tr('Personnes désignées')}),
          Case('mission', tr('La mission qui paye'), sorte: Sorte.liste, choix: choix(cheminMissionsG, 'date_debut', (x) => nombre(x['notes']) > 0), si: (v) => est(v, 'beneficiaires', 'MISSION')),
          Case('evenement', tr('L’événement qui paye'), sorte: Sorte.liste, choix: choix(cheminEvenementsG, 'date_evt', (x) => x['type'] == 'PRESENCE' && nombre(x['presents']) > 0), si: (v) => est(v, 'beneficiaires', 'EVENEMENT')),
          Case.note(tr('Chaque présent peut échanger au plus les points gagnés là.'), si: (v) => est(v, 'beneficiaires', 'MISSION') || est(v, 'beneficiaires', 'EVENEMENT')),
          caseUniversite(si: (v) => est(v, 'beneficiaires', 'TOUS') || est(v, 'beneficiaires', 'DESIGNES')),
          Case('motif_designation', tr('Pour quelle action'), facultatif: true, max: 300, aide: tr('Vu par les personnes désignées.'), si: (v) => est(v, 'beneficiaires', 'DESIGNES')),
          Case('au_siege', tr('Payer au siège'), sorte: Sorte.coche),
          Case('en_ligne', tr('Payer en ligne (Mobile Money)'), sorte: Sorte.coche),
          Case('lieu', tr('Lieu'), facultatif: true, max: 200),
          Case('date_debut', tr('Du'), sorte: Sorte.date, facultatif: true),
          Case('date_fin', tr('Au'), sorte: Sorte.date, facultatif: true),
        ]);
  }
}

/// Personnes désignées pour un échange : à compléter avant l'accord du conseil.
class _Designes extends ConsumerStatefulWidget {
  const _Designes(this.s);
  final Json s;
  @override
  ConsumerState<_Designes> createState() => _DesignesState();
}

class _DesignesState extends ConsumerState<_Designes> {
  final _t = TextEditingController();
  String? _resultat;
  String get _chemin => '$cheminSeances${widget.s['id']}/beneficiaires/';

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _ajouter(Json corps) async {
    FocusManager.instance.primaryFocus?.unfocus();
    String? r;
    final passe = await agir(context, ref, (api) => api.post(_chemin, corps), resultat: (x) {
      final inconnus = [for (final m in objet(x)['inconnus'] as List? ?? const []) '$m'];
      return r = '${tr('{n} personne(s) ajoutée(s)', {'n': nombre(objet(x)['ajoutes'])})}${inconnus.isEmpty ? '' : '\n${tr('Introuvables ou non validés : {x}', {'x': sens(inconnus.join(', '))})}'}';
    });
    if (!mounted) return;
    setState(() => _resultat = r);
    if (passe && corps.containsKey('matricules')) _t.clear();
  }

  @override
  Widget build(BuildContext context) => PageGestion(
      titre: tr('Personnes désignées'),
      chemin: _chemin,
      enfants: (g, d) {
        final l = liste(d);
        ChampListe source(String libelle, String cle, String chemin) => ChampListe(libelle, valeur: '', indice: tr('Choisir…'), choix: [for (final x in liste(ref.watch(gestionProvider(chemin)).value)) Choix('${x['id']}', isole(texte(x['titre'])))], change: (x) => _ajouter({cle: int.parse(x.valeur)}));
        return [
          TitreEcran(isole(texte(widget.s['titre'])), texte: tr('Seules ces personnes verront l’échange. Complétez la liste avant de le proposer au conseil.')),
          Champ(tr('Matricules'), controle: _t, lignes: 3, indice: 'ETU-…', aide: tr('Un par ligne, ou séparés par des virgules.'), capitales: TextCapitalization.characters, change: (_) => setState(() {})),
          Bouton(tr('Ajouter ces matricules'), genre: Genre.secondaire, action: _t.text.trim().isEmpty ? null : () => _ajouter({'matricules': [for (final m in _t.text.toUpperCase().split(RegExp(r'[\s,;]+'))) if (m.isNotEmpty) m]})),
          source(tr('Ajouter les retenus d’une mission'), 'mission', cheminMissionsG),
          source(tr('Ajouter les présents à un événement'), 'evenement', cheminEvenementsG),
          if (_resultat != null) Alerte(_resultat!),
          TitrePartie(tr('Liste : {n}', {'n': l.length})),
          if (l.isEmpty) corpsTexte(context, tr('Personne n’est encore désigné.')),
          for (final x in l)
            Bloc(key: ValueKey('b${x['membre_id']}'), marge: const EdgeInsetsDirectional.only(start: 12), enfants: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(isole(texte(x['nom'])), style: Textes.bodyStrong.copyWith(color: context.c.ink)), petitTexte(context, joint([sens(texte(x['matricule'])), switch (x['origine']) { 'MISSION' => tr('par une mission'), 'ACTIVITE' => tr('par un événement'), _ => tr('par matricule') }, jour(lireDate(x['ajoute_le']))]))])),
                BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': texte(x['nom'])}), couleur: context.c.ink3, action: () => agir(context, ref, (api) => api.supprimer('$_chemin${x['membre_id']}/'))),
              ]),
            ]),
        ];
      });
}

/// Le membre se présente avec sa carte ou son matricule : vérifier la photo, puis payer.
class _Guichet extends ConsumerStatefulWidget {
  const _Guichet(this.seances, this.g);
  final List<Json> seances;
  final Agent g;
  @override
  ConsumerState<_Guichet> createState() => _GuichetState();
}

class _GuichetState extends ConsumerState<_Guichet> {
  final _n = TextEditingController();
  late int? _id = widget.seances.length == 1 ? nombre(widget.seances.first['id']) : null;
  Json? _p;
  (String, Ton)? _message;

  @override
  void dispose() {
    _n.dispose();
    super.dispose();
  }

  Future<Json> _lire(Api api, String m) async => objet(await api.get(cheminGuichet, q: {'matricule': m}));

  Future<void> _chercher(String m) async {
    setState(() { _p = null; _message = null; });
    try {
      final p = await _lire(ref.read(apiProvider), m);
      if (mounted) setState(() => _p = p);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _message = (messageErreur(e), Ton.erreur));
    }
  }

  Future<void> _payer(Seance s, Json p, int n) async {
    final points = s.points(n), somme = francs(s.montantDe(n));
    if (!await confirmer(context, titre: tr('Payer {m} ?', {'m': somme}), texte: tr('À {x}, contre {n} point(s). Vérifiez la photo avant de donner l’argent.', {'x': isole(texte(p['nom'])), 'n': points}), oui: tr('Payer')) || !mounted) return;
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);
    try {
      Json? r;
      await envoyer(() async => r = objet(await api.post(cheminGuichet, {'membre': p['id'], 'seance': s.id, s.paquet ? 'paquets' : 'points': n})), fait: () async => nombre((await _lire(api, texte(p['matricule'])))['solde']) == nombre(p['solde']) - points);
      if (!mounted) return;
      _n.clear();
      setState(() {
        _p = null;
        _message = (r == null ? tr('Paiement enregistré : {m} contre {n} point(s).', {'m': somme, 'n': points}) : tr('Reçu {r} : {m} payés contre {n} point(s). Nouveau solde : {s}.', {'r': sens(texte(r!['reference'])), 'm': francs(r!['montant']), 'n': points, 's': nombre(r!['solde'])}), Ton.ok);
      });
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _message = (messageEnvoi(e), Ton.erreur));
    }
    k.invalidate(gestionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.seances.where((x) => nombre(x['id']) == _id).firstOrNull, s = j == null ? null : Seance(j), p = _p, n = int.tryParse(_n.text.trim()) ?? 0;
    if (!widget.g.gerer) return EtatVide(icone: 'lock', titre: tr('Consultation seule'), texte: tr('Vos tâches ne permettent pas de payer au guichet.'));
    if (widget.seances.isEmpty) return EtatVide(icone: 'share', titre: tr('Aucun échange ouvert au siège'), texte: tr('Créez un échange payé au siège, puis validez-le en conseil.'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      corpsTexte(context, tr('Le membre se présente avec sa carte ou son matricule. Vérifiez la photo, puis payez.')),
      ChampListe(tr('Échange'), valeur: s == null ? '' : '${s.titre} · ${s.offre}', choix: [for (final x in widget.seances) Choix('${x['id']}', texte(x['titre']), detail: Seance(x).offre)], change: (x) => setState(() => _id = int.parse(x.valeur))),
      if (s != null) ChercheMatricule(chercher: _chercher, oui: tr('Chercher')),
      if (_message case (final t, final ton)) Alerte(t, ton: ton),
      if (p != null && s != null)
        Bloc(enfants: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
            PhotoMembre(p),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              TitrePartie(isole(texte(p['nom'])), petit: true),
              petitTexte(context, sens(texte(p['matricule']))),
              Text('${tr('Solde')} : ${nombre(p['solde'])}', style: Textes.bodyStrong.copyWith(color: context.c.ink)),
              if (nombre(p['reserve']) > 0) petitTexte(context, tr('{n} point(s) en réserve', {'n': nombre(p['reserve'])})),
            ])),
          ]),
          if (p['statut'] != 'VALIDE')
            Alerte(tr('Compte non validé ou suspendu.'), ton: Ton.erreur)
          else ...[
            Champ(s.paquet ? tr('Nombre d’échanges') : tr('Points à payer'), controle: _n, clavier: TextInputType.number, aide: s.conditionsGuichet, change: (_) => setState(() {})),
            if (n > 0) Recu([(tr('Montant'), francs(s.montantDe(n))), (tr('Points retirés'), '${s.points(n)}')]),
            Bouton(tr('Payer'), icone: 'check', action: n <= 0 || s.points(n) > nombre(p['solde']) ? null : () => _payer(s, p, n)),
          ],
        ]),
    ]);
  }
}
