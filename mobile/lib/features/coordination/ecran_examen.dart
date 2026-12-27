import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../cv/ecran_apercu.dart';
import '../messages/ecran_ecrire.dart';
import 'candidatures.dart';
import 'coordination.dart';
import 'motif.dart';

/// Examen d'une candidature : offre, lettre, CV, grille et note interne ; puis transmettre, demander un complément ou refuser.
class EcranExamen extends ConsumerStatefulWidget {
  const EcranExamen(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranExamen> createState() => _EcranExamenState();
}

class _EcranExamenState extends ConsumerState<EcranExamen> {
  final _note = TextEditingController(), _mot = TextEditingController();
  Map<String, bool> _grille = {};
  bool _lu = false, _modifie = false, _envoi = false;
  String? _erreur;

  /// Dernier motif saisi par décision : repris si l'envoi échoue.
  final _motifs = <String, String>{};
  bool get _aPerdre => _modifie || _mot.text.trim().isNotEmpty;

  @override
  void dispose() {
    _note.dispose();
    _mot.dispose();
    super.dispose();
  }

  void _reprendre(CandidatureRecue a) {
    if (_lu && _modifie) return;
    _lu = true;
    _grille = {...a.grille};
    if (_note.text.trim() != a.note) _note.text = a.note;
  }

  Future<bool> _envoyer(Future<void> Function(Api) f) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await f(api);
      _modifie = false;
      k.invalidate(candidaturesProvider);
      return true;
    } on ErreurApi catch (e) {
      k.invalidate(candidaturesProvider); // un autre membre a pu décider avant, ou l'étudiant se retirer
      if (mounted) {
        setState(() => _erreur = messageErreur(e));
        dire(context, messageErreur(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _annoter(CandidatureRecue a) async {
    final n = _note.text.trim(), g = {..._grille};
    final fait = await _envoyer((api) async {
      await annoter(api, a, n, g);
      a.j['coord'] = {...objet(a.j['coord']), 'note': n, 'checklist': g};
    });
    if (fait && mounted) dire(context, tr('Grille et note enregistrées.'));
  }

  Future<void> _decider(CandidatureRecue a, String decision) async {
    var motif = '';
    if (decision == 'validee') {
      final entiere = _grille.values.every((v) => v);
      if (!await confirmer(context, titre: entiere ? tr('Transmettre à {x} ?', {'x': isole(a.entreprise)}) : tr('Grille incomplète'), texte: entiere ? tr('L’entreprise reçoit le dossier et le CV. L’étudiant est prévenu. Une candidature transmise ne se reprend pas.') : tr('Tous les points ne sont pas cochés. Transmettre quand même à {x} ? Une candidature transmise ne se reprend pas.', {'x': isole(a.entreprise)}), oui: tr('Transmettre'))) return;
    } else {
      final refus = decision == 'refusee';
      motif = await demanderMotif(context, initial: _motifs[decision] ?? '', danger: refus, titre: refus ? tr('Ne pas transmettre ?') : tr('Demander un complément'), texte: refus ? tr('La candidature s’arrête ici. L’étudiant reçoit votre motif.') : tr('L’étudiant reçoit votre demande, corrige sa lettre ou son CV, puis renvoie sa candidature.'), oui: refus ? tr('Refuser et prévenir') : tr('Envoyer la demande'), modeles: [
            tr('Lettre de motivation trop courte ou trop générale.'),
            tr('CV en ligne incomplet : ajoutez vos expériences et compétences.'),
            tr('Le profil ne correspond pas aux prérequis de l’offre.'),
            tr('Pièces justificatives manquantes.'),
          ]) ??
          '';
      if (motif.isEmpty) return;
      _motifs[decision] = motif;
    }
    if (!mounted || !await _envoyer((api) => examiner(api, a, decision, grille: _modifie ? {..._grille} : null, note: _modifie ? _note.text.trim() : null, motif: motif, mot: decision == 'validee' ? _mot.text.trim() : '')) || !mounted) return;
    dire(context, switch (decision) { 'validee' => tr('Candidature transmise. L’étudiant est prévenu.'), 'complement' => tr('Complément demandé. L’étudiant est prévenu.'), _ => tr('Candidature non transmise. L’étudiant est prévenu.') });
    _mot.clear();
    fermer(context);
  }

  Future<void> _quitter() async {
    if (_aPerdre && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Ce que vous avez écrit ou coché n’est pas encore enregistré.'), oui: tr('Quitter'), danger: true)) return;
    if (mounted) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return PopScope(
        canPop: !_envoi && !_aPerdre,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && !_envoi) _quitter();
        },
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<Recrutement>(
                etat: ref.watch(candidaturesProvider),
                titre: tr('Examen de la candidature'),
                retour: () => Navigator.maybePop(context),
                recharger: () => ref.refresh(candidaturesProvider.future),
                pied: (r) {
                  final a = r.recue(widget.id);
                  // Clavier ouvert : les boutons laissent la place au texte.
                  if (a == null || !a.aExaminer || MediaQuery.viewInsetsOf(context).bottom > 0) return const [];
                  return [
                    if (u.peut('coord.cand.validate')) Bouton(tr('Valider et transmettre'), icone: 'check', action: () => _decider(a, 'validee')),
                    if (u.peut('coord.cand.complement')) Bouton(tr('Demander un complément'), genre: Genre.secondaire, action: () => _decider(a, 'complement')),
                    if (u.peut('coord.cand.refuse')) Bouton(tr('Ne pas transmettre'), genre: Genre.discret, action: () => _decider(a, 'refusee')),
                  ];
                },
                enfants: (r) {
                  final a = r.recue(widget.id);
                  if (a == null) return [EtatVide(icone: 'inbox', titre: tr('Candidature introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
                  _reprendre(a);
                  final (etape, ton) = a.verificationLue;
                  final c = context.c, o = r.offre(a.offreId), note = a.aExaminer && u.peut('coord.cand.note'), entretien = texte(a.entretien['recap']), cv = a.cv;
                  final par = [if (a.traiteeLe != null) jour(a.traiteeLe), if (a.traiteePar.isNotEmpty) isole(a.traiteePar)].join(' · ');
                  return [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(etape, ton: ton), if (a.suiviLu.isNotEmpty) Etiquette(a.suiviLu)]),
                      Semantics(header: true, child: Text(a.nom, style: Textes.titleLg.copyWith(color: c.ink))),
                      if (a.universite.isNotEmpty) Text(a.universite, style: context.corps.copyWith(color: c.ink2)),
                      if (a.matricule.isNotEmpty) Text(a.matricule, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 13, letterSpacing: .3, color: c.ink2)),
                      Text(tr('{r} · reçue le {d}', {'r': '\u2066${a.reference}\u2069', 'd': jour(a.recueLe)}), style: Textes.caption.copyWith(color: c.ink3)),
                      if (a.email.isNotEmpty) Lien(tr('Écrire à l’étudiant'), action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranEcrire(a: {a.email: a.nom}, sujet: tr('Votre candidature {r}', {'r': a.reference}))))),
                    ]),
                    if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                    if (a.retiree) Alerte(a.cloturee ? tr('Une autre entreprise a validé le stage académique de l’étudiant : cette candidature est close.') : tr('L’étudiant a retiré cette candidature.')),
                    if (!a.retiree && a.verification == 'validee') Alerte([tr('Transmise à {x}', {'x': isole(a.entreprise)}), if (par.isNotEmpty) par, if (a.mot.isNotEmpty) tr('« {x} »', {'x': isole(a.mot)})].join('\n'), ton: Ton.ok),
                    if (!a.retiree && a.verification == 'complement') Alerte([tr('Complément demandé, en attente de l’étudiant.'), if (par.isNotEmpty) par, if (a.motif.isNotEmpty) tr('Motif : {x}', {'x': isole(a.motif)})].join('\n'), ton: Ton.attente),
                    if (!a.retiree && a.verification == 'refusee') Alerte([tr('Non transmise à l’entreprise.'), if (par.isNotEmpty) par, if (a.motif.isNotEmpty) tr('Motif : {x}', {'x': isole(a.motif)})].join('\n'), ton: Ton.erreur),
                    if (o != null)
                      Recu([
                        (tr('Offre'), o.titre),
                        (tr('Entreprise'), a.entreprise),
                        (tr('Contrat'), o.nomContrat),
                        if (o.ville.isNotEmpty) (tr('Lieu'), o.ville),
                        if (o.limite.isNotEmpty) (tr('Date limite'), jour(DateTime.tryParse(o.limite))),
                      ]),
                    if (o != null && o.profil.isNotEmpty) Bloc(enfants: [TitrePartie(tr('Profil recherché'), petit: true), Text(o.profil, style: context.corps.copyWith(color: c.ink2))]),
                    Bloc(enfants: [TitrePartie(tr('Lettre de motivation'), petit: true), Text(a.lettre.isEmpty ? '—' : a.lettre, style: context.corps.copyWith(color: c.ink2))]),
                    if (cv != null)
                      Rangee(icone: 'book', titre: tr('CV joint'), detail: lireDate(cv['updated_at']) == null ? null : tr('Mis à jour le {d}', {'d': jour(lireDate(cv['updated_at']))}), action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranApercuCv(cv, titre: tr('CV du candidat')))))
                    else
                      Alerte(tr('L’étudiant n’a pas encore rempli son CV en ligne.'), ton: Ton.attente),
                    if (entretien.isNotEmpty && a.verification == 'validee') Bloc(accent: true, enfants: [TitrePartie(a.entretien['kind'] == 'convocation' ? tr('Convocation') : tr('Entretien'), petit: true), Text(entretien, style: context.corps.copyWith(color: c.ink2))]),
                    Bloc(ecart: 8, enfants: [
                      TitrePartie(tr('Grille de vérification'), petit: true),
                      for (final e in controles().entries)
                        note
                            ? Coche(e.value, valeur: _grille[e.key] ?? false, change: (v) => setState(() {
                                  _modifie = true;
                                  _grille[e.key] = v;
                                }))
                            : MergeSemantics(
                                child: Row(spacing: 12, children: [
                                Semantics(label: _grille[e.key] == true ? tr('Validé') : tr('Non validé'), child: Icone(_grille[e.key] == true ? 'check' : 'x', taille: 20, couleur: _grille[e.key] == true ? c.ok : c.ink3)),
                                Expanded(child: Text(e.value, style: context.corps.copyWith(color: c.ink))),
                              ])),
                      if (note)
                        Champ(tr('Note interne'), controle: _note, facultatif: true, lignes: 3, max: 4000, capitales: TextCapitalization.sentences, aide: tr('Visible par la Coordination seulement.'), change: (_) => setState(() => _modifie = true))
                      else if (a.note.isNotEmpty)
                        Text(tr('Note interne : {x}', {'x': isole(a.note)}), style: context.corps.copyWith(color: c.ink2)),
                      if (note && _modifie) Bouton(tr('Enregistrer la grille et la note'), genre: Genre.secondaire, action: () => _annoter(a)),
                    ]),
                    if (a.aExaminer && u.peut('coord.cand.validate')) Champ(tr('Mot pour l’entreprise'), controle: _mot, change: (_) => setState(() {}), facultatif: true, lignes: 2, max: 1000, capitales: TextCapitalization.sentences, indice: tr('Profil solide, recommandé pour un entretien.'), aide: tr('Envoyé seulement si vous transmettez la candidature.')),
                    if (a.historique.isNotEmpty) Historique(a.historique, auteurs: true),
                  ];
                })));
  }
}
