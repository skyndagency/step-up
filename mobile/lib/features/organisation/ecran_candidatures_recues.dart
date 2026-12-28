import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart' show isole;
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../agenda/carte_rdv.dart';
import '../coordination/candidatures.dart' show CandidatureRecue, controles;
import '../cv/ecran_apercu.dart';
import '../emplois/emplois.dart';
import '../messages/ecran_ecrire.dart';
import '../points/gestion/gestion.dart' show ouvrirPage;
import '../stage/lettre.dart';
import '../stage/stage.dart';
import 'ecran_planifier.dart';
import 'organisation.dart';

/// Candidatures vérifiées par la Coordination et transmises à l'entreprise.
class EcranCandidaturesRecues extends ConsumerStatefulWidget {
  const EcranCandidaturesRecues({super.key, this.offre = '', this.onglet = false});
  final String offre;
  final bool onglet;
  @override
  ConsumerState<EcranCandidaturesRecues> createState() => _EcranCandidaturesRecuesState();
}

class _EcranCandidaturesRecuesState extends ConsumerState<EcranCandidaturesRecues> {
  static const _pas = 25;
  final _q = TextEditingController();
  String _filtre = '';
  int _montrees = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Candidatures reçues'),
        ecart: 12,
        retour: widget.onglet ? null : () => Navigator.pop(context),
        recharger: () => ref.refresh(emploisProvider.future),
        enfants: (e) {
          final toutes = [for (final a in recues(e)) if (widget.offre.isEmpty || a.offreId == widget.offre) a], mots = normaliser(_q.text).split(' ');
          final l = [
            for (final a in toutes)
              if ((_filtre.isEmpty || !a.retiree && a.suivi == _filtre) && mots.every(normaliser('${a.nom} ${a.matricule} ${a.reference} ${e.offre(a.offreId)?.titre ?? ''}').contains)) a
          ];
          return [
            Text(tr('Profils vérifiés par la Coordination STEP-Up.'), style: context.corps.copyWith(color: context.c.ink2)),
            if (toutes.isNotEmpty) ...[
              Champ(tr('Rechercher un candidat'), controle: _q, icone: 'search', indice: tr('Nom, matricule ou offre'), action: TextInputAction.search, change: (_) => setState(() => _montrees = _pas)),
              Filtres(options: {'': tr('Toutes'), for (final s in suivis().entries) s.key: '${s.value.$1} (${toutes.where((a) => !a.retiree && a.suivi == s.key).length})'}, valeur: _filtre, change: (v) => setState(() {
                    _filtre = v;
                    _montrees = _pas;
                  })),
            ],
            if (l.isEmpty) EtatVide(icone: 'inbox', titre: toutes.isEmpty ? tr('Aucune candidature pour l’instant') : tr('Aucun résultat'), texte: toutes.isEmpty ? tr('Les candidatures à vos offres arrivent ici après la vérification de la Coordination.') : tr('Essayez un autre mot ou un autre filtre.')),
            for (final a in l.take(_montrees))
              () {
                final (s, ton) = a.retiree ? (tr('Retirée'), Ton.info) : suivis()[a.suivi] ?? suivis()['nouvelle']!;
                return Bloc(key: ValueKey(a.id), ecart: 8, enfants: [
                  Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(s, ton: ton)),
                  Rangee(icone: 'user', titre: a.nom, detail: [e.offre(a.offreId)?.titre ?? '', tr('reçue le {x}', {'x': jour(a.traiteeLe ?? a.recueLe)})].where((x) => x.isNotEmpty).join(' · '), action: () => ouvrirPage(context, EcranDossierRecu(a.id))),
                ]);
              }(),
            if (l.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
          ];
        });
  }
}

/// Le dossier d'un candidat et la décision de l'entreprise.
class EcranDossierRecu extends ConsumerStatefulWidget {
  const EcranDossierRecu(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranDossierRecu> createState() => _EcranDossierRecuState();
}

class _EcranDossierRecuState extends ConsumerState<EcranDossierRecu> {
  final _note = TextEditingController();
  bool _lue = false, _modifiee = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _statut(CandidatureRecue a, String statut, String dit, [String message = '']) =>
      agirEmploi(context, ref, (api) => api.post('/jobs/candidatures/${a.srv}/', {'action': 'ent', 'status': statut, 'message': message}), dit: dit);

  Future<void> _refuser(CandidatureRecue a) async {
    final m = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => _EcranRetour(a.nom)));
    if (m != null && mounted) await _statut(a, 'non_retenue', tr('Décision envoyée au candidat.'), m);
  }

  Future<void> _noter(CandidatureRecue a) async {
    if (await agirEmploi(context, ref, (api) => api.post('/jobs/candidatures/${a.srv}/', {'action': 'ent', 'note': _note.text.trim()}), dit: tr('Note enregistrée')) && mounted) setState(() => _modifiee = false);
  }

  List<Widget> _actions(CandidatureRecue a, Offre? o, Utilisateur u) {
    void planifier(bool convocation) => ouvrirPage(context, EcranPlanifier(a, o?.titre ?? '', convocation: convocation));
    if (a.retiree || MediaQuery.viewInsetsOf(context).bottom > 0) return const [];
    final trier = u.peut('ent.cand.triage'), s = a.suivi;
    if (s == 'retenue') return const [];
    return [
      if (s == 'nouvelle' && trier) Bouton(tr('Mettre en examen'), icone: 'eye', action: () => _statut(a, 'examen', tr('Candidature en examen.'))),
      if (s != 'entretien' && s != 'non_retenue' && u.peut('ent.cand.interview')) Bouton(tr('Convoquer à un entretien'), genre: s == 'nouvelle' && trier ? Genre.secondaire : Genre.principal, icone: 'clock', action: () => planifier(false)),
      if (s != 'nouvelle' && s != 'non_retenue' && u.peut('ent.cand.hire')) Bouton(tr('Retenir ce candidat'), genre: s == 'entretien' ? Genre.principal : Genre.secondaire, icone: 'check', action: () => planifier(true)),
      if (s != 'non_retenue' && trier) Bouton(tr('Ne pas retenir'), genre: Genre.discret, action: () => _refuser(a)),
      if (s == 'non_retenue' && trier) Bouton(tr('Reprendre l’examen'), genre: Genre.secondaire, action: () => _statut(a, 'examen', tr('Candidature en examen.'))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    CandidatureRecue? trouver(Emplois e) => recues(e).where((a) => a.id == widget.id).firstOrNull;
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Candidature'),
        retour: () async {
          if (_modifiee && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Votre note n’est pas encore enregistrée.'), oui: tr('Quitter'), danger: true)) return;
          if (context.mounted) Navigator.pop(context);
        },
        recharger: () => ref.refresh(emploisProvider.future),
        pied: (e) {
          final a = trouver(e);
          return a == null ? const [] : _actions(a, e.offre(a.offreId), u);
        },
        enfants: (e) {
          final a = trouver(e);
          if (a == null) return [EtatVide(icone: 'inbox', titre: tr('Candidature introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
          if (!_lue) {
            _lue = true;
            _note.text = texte(objet(a.j['ent'])['note']);
          }
          final c = context.c, o = e.offre(a.offreId), cv = a.cv, rdv = e.rendezVousDe(a), entretien = texte(a.entretien['recap']);
          final (s, ton) = a.retiree ? (tr('Retirée'), Ton.info) : suivis()[a.suivi] ?? suivis()['nouvelle']!;
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Etiquette(s, ton: ton),
              Semantics(header: true, child: Text(a.nom, style: Textes.titleLg.copyWith(color: c.ink))),
              if (a.universite.isNotEmpty) Text(a.universite, style: context.corps.copyWith(color: c.ink2)),
              Text('\u2066${[a.matricule, a.reference].where((x) => x.isNotEmpty).join(' · ')}\u2069', style: Textes.caption.copyWith(color: c.ink3)),
              if (a.email.isNotEmpty) Lien(tr('Écrire au candidat'), action: () => ouvrirPage(context, EcranEcrire(a: {a.email: a.nom}, sujet: tr('Votre candidature {r}', {'r': a.reference})))),
            ]),
            if (a.retiree) Alerte(a.cloturee ? tr('Une autre structure accueille cet étudiant : cette candidature est close.') : tr('Le candidat a retiré sa candidature.')),
            if (!a.retiree && const {'entretien', 'retenue'}.contains(a.suivi)) ...[
              if (rdv != null)
                CarteRdv(rdv, coordination: true)
              else if (entretien.isNotEmpty)
                Bloc(accent: true, enfants: [TitrePartie(a.suivi == 'retenue' ? tr('Convocation') : tr('Entretien'), petit: true), Text(entretien, style: context.corps.copyWith(color: c.ink2))]),
              if (u.peut(a.suivi == 'retenue' ? 'ent.cand.hire' : 'ent.cand.interview')) Bouton(tr('Modifier le rendez-vous'), genre: Genre.secondaire, petit: true, icone: 'pen', action: () => ouvrirPage(context, EcranPlanifier(a, o?.titre ?? '', convocation: a.suivi == 'retenue', actuel: rdv))),
            ],
            if (o != null) Recu([(tr('Offre'), o.titre), (tr('Contrat'), o.nomContrat), if (o.ville.isNotEmpty) (tr('Lieu'), o.ville)]),
            if (a.codeStage.isNotEmpty) Alerte(tr('Stage académique autorisé, code {x}. Retenir ce candidat valide son admission : le code se verrouille et ses autres candidatures se ferment.', {'x': '\u2066${a.codeStage}\u2069'}), icone: 'key'),
            if (a.mot.isNotEmpty) Bloc(accent: true, enfants: [TitrePartie(tr('Mot de la Coordination'), petit: true), Text(a.mot, style: context.corps.copyWith(color: c.ink2))]),
            Bloc(enfants: [TitrePartie(tr('Lettre de motivation'), petit: true), Text(a.lettre.isEmpty ? '—' : a.lettre, style: context.corps.copyWith(color: c.ink2))]),
            if (cv != null) Rangee(icone: 'book', titre: tr('CV joint'), action: () => ouvrirPage(context, EcranApercuCv(cv, titre: tr('CV du candidat')))) else Alerte(tr('Le candidat n’a pas encore rempli son CV en ligne.'), ton: Ton.attente),
            Bloc(ecart: 8, enfants: [
              TitrePartie(tr('Vérifié par la Coordination'), petit: true),
              for (final x in controles().entries)
                MergeSemantics(child: Row(spacing: 12, children: [
                  Semantics(label: a.grille[x.key]! ? tr('Validé') : tr('Non validé'), child: Icone(a.grille[x.key]! ? 'check' : 'x', taille: 20, couleur: a.grille[x.key]! ? c.ok : c.ink3)),
                  Expanded(child: Text(x.value, style: context.corps.copyWith(color: c.ink))),
                ])),
            ]),
            if (u.peut('ent.cand.note')) ...[
              Champ(tr('Note privée'), controle: _note, facultatif: true, lignes: 3, max: 4000, capitales: TextCapitalization.sentences, aide: tr('Visible par votre entreprise seulement.'), change: (_) => setState(() => _modifiee = true)),
              if (_modifiee) Bouton(tr('Enregistrer la note'), genre: Genre.secondaire, action: () => _noter(a)),
            ],
            if (a.historique.isNotEmpty) Historique(a.historique, auteurs: true),
          ];
        });
  }
}

/// Retour facultatif au candidat non retenu.
class _EcranRetour extends StatefulWidget {
  const _EcranRetour(this.nom);
  final String nom;
  @override
  State<_EcranRetour> createState() => _EcranRetourState();
}

class _EcranRetourState extends State<_EcranRetour> {
  final _t = TextEditingController();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Ecran(barre: Barre(tr('Ne pas retenir'), retour: () => Navigator.pop(context)), ecart: 16, pied: [
        Bouton(tr('Confirmer et prévenir'), genre: Genre.danger, action: () => Navigator.pop(context, _t.text.trim())),
        Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(context)),
      ], enfants: [
        TitreEcran(tr('Ne pas retenir {x} ?', {'x': isole(widget.nom)}), texte: tr('Le candidat est prévenu avec bienveillance. Vous pouvez ajouter un retour.')),
        Champ(tr('Retour au candidat'), controle: _t, facultatif: true, lignes: 4, max: 1000, capitales: TextCapitalization.sentences),
      ]);
}

/// Lettre de stage d'un code, en PDF.
void ouvrirLettre(BuildContext context, CodeStage k) =>
    ouvrirPage(context, EcranPdf(titre: tr('Lettre de stage'), fichier: 'Lettre de stage - ${k.code}', faire: () async => (octets: await construireLettre(k), avis: '')));
