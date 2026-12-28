import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart';
import 'candidature.dart';
import 'cohorte.dart';
import 'etape_pieces.dart';
import 'resume.dart';
import 'sections.dart';

/// Formulaire de candidature : sommaire des sections, puis une section à la fois.
class EcranFormulaire extends ConsumerStatefulWidget {
  const EcranFormulaire(this.dossier, this.reference, {super.key});
  final Dossier dossier;
  final Reference reference;
  @override
  ConsumerState<EcranFormulaire> createState() => _EcranFormulaireState();
}

class _EcranFormulaireState extends ConsumerState<EcranFormulaire> {
  late Candidature _k = _ouvrir(widget.dossier);
  Candidature _ouvrir(Dossier d) => Candidature(ref.read(apiProvider), d, widget.reference, ref.read(moiProvider))..addListener(_maj);
  bool _sortie = false;
  late final AppLifecycleListener _vie;

  /// null : sommaire.
  String? _section;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    // L'application passe derrière une autre : on enregistre sans attendre.
    _vie = AppLifecycleListener(onHide: _cacher, onResume: () => _relire().ignore());
    _reprendre();
  }

  Future<void> _reprendre() async {
    if (await _k.reprendreSecours() && mounted) dire(context, tr('Votre dernière saisie non envoyée a été retrouvée.'));
  }

  void _cacher() {
    if (_k.sauvegarde.enAttente) _k.garderSecours().ignore();
    _vider();
  }

  /// Au retour dans l'application : le dossier a pu être modifié sur le site. Une saisie en attente passe avant.
  Future<void> _relire() async {
    final k = _k, n = k.sauvegarde.compteur;
    if (k.sauvegarde.enAttente) return;
    final j = (await ref.read(apiProvider).get('/cohorte/sync/') as Json)['mine'] as Json?;
    if (!mounted || _k != k || k.sauvegarde.enAttente || k.sauvegarde.compteur != n) return;
    if (j == null || j['status'] != 'brouillon') return ref.invalidate(cohorteProvider);
    if ('${j['updated_at']}' == k.majServeur) return;
    setState(() => _k = _ouvrir(Dossier(j)));
    k.dispose();
  }

  void _vider() {
    if (_k.sauvegarde.enAttente) _k.sauvegarde.vider();
  }

  @override
  void dispose() {
    _vie.dispose();
    _k.dispose();
    super.dispose();
  }

  void _maj() => setState(() {});

  List<String> get _visibles => [for (final s in sections().keys) if (s != 'E' || aLEtranger(_k.f)) s];

  void _aller(String? s) {
    FocusManager.instance.primaryFocus?.unfocus();
    _vider();
    setState(() {
      _section = s;
      _erreur = null;
    });
  }

  Future<void> _quitter() async {
    if (_sortie) return;
    _sortie = true;
    try {
      final s = _k.sauvegarde;
      if (s.occupe) {
        if (!await confirmer(context, titre: tr('Quitter pendant l’envoi ?'), texte: tr('Un fichier est en cours d’envoi. Si vous quittez maintenant, il ne sera pas joint.'), oui: tr('Quitter'), danger: true)) return;
        // L'envoi s'est peut-être terminé pendant la question.
        if (s.occupe) {
          await _k.garderSecours();
          s.oublier();
        }
      }
      if (s.enAttente && !s.occupe && !await s.vider() && mounted) {
        if (!await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Vos dernières modifications ne sont pas encore envoyées. Elles restent sur ce téléphone et seront reprises à la prochaine ouverture.'), oui: tr('Quitter'))) return;
        s.oublier();
      }
      if (mounted) context.canPop() ? context.pop() : context.go(R.accueil);
    } finally {
      _sortie = false;
    }
  }

  Future<void> _deposer() async {
    setState(() => _erreur = null);
    if (!await confirmer(context, titre: tr('Déposer votre dossier ?'), texte: tr('Il sera transmis au comité de sélection et ne pourra plus être modifié.'), oui: tr('Déposer'))) return;
    try {
      await _k.deposer();
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = [tr(e.message), ...e.manques.map((m) => '· ${libelleManque(m)}')].join('\n'));
      return;
    }
    if (!mounted) return;
    dire(context, tr('Dossier déposé · accusé de réception envoyé'));
    // Le dépôt crée la carte de membre et met à jour le profil.
    ref.invalidate(carteProvider);
    ref.read(sessionProvider.notifier).actualiser().ignore();
    ref.invalidate(cohorteProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final s = _section;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (parti, _) {
        if (!parti) s == null ? _quitter() : _aller(null);
      },
      child: s == null ? _sommaire(context) : _une(context, s),
    );
  }

  Widget _sommaire(BuildContext context) {
    final c = context.c, m = _k.manque, noms = sections(), d = widget.dossier, fin = lireDate(d.cohorte?['apply_close']), aFaire = _visibles.where((s) => s != 'R').toList();
    final faites = aFaire.where((s) => !m.any((x) => sectionDe(x) == s)).length;
    return Ecran(
      key: const ValueKey('sommaire'),
      barre: Barre(tr('Dossier Cohorte'), retour: _quitter),
      ecart: 20,
      enfants: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          Text([d.nomCohorte, '${d.cohorte?['year'] ?? ''}'].where((x) => x.isNotEmpty).join(' · ').toUpperCase(), style: Textes.overline.copyWith(color: c.ink3)),
          Semantics(header: true, child: Text(tr('Formulaire de candidature'), style: Textes.titleLg.copyWith(color: c.ink))),
          if (fin != null) Text(tr('À déposer avant le {x}.', {'x': jour(fin)}), style: context.corps.copyWith(color: c.ink2)),
          EtatEnregistrement(_k.sauvegarde),
        ]),
        if (d.repris) Alerte(tr('Votre formulaire précédent a été repris. Vérifiez chaque section, joignez à nouveau vos pièces et signez la nouvelle déclaration.')),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Text(tr('{n} sections complètes sur {t}', {'n': faites, 't': aFaire.length}), style: Textes.label.copyWith(color: c.ink2)),
          ExcludeSemantics(child: LinearProgressIndicator(value: faites / aFaire.length, minHeight: 6, borderRadius: rayon, backgroundColor: c.line, color: c.brandIndigo)),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          for (final s in aFaire) () {
            final n = m.where((x) => sectionDe(x) == s).length;
            return Rangee(icone: n == 0 ? 'check' : s == 'P' ? 'inbox' : 'pen', titre: s == 'P' ? noms[s]! : '$s · ${noms[s]}', detail: n == 0 ? tr('Complète') : tr('{n} à compléter', {'n': n}), action: () => _aller(s));
          }(),
        ]),
      ],
      pied: [Bouton(m.isEmpty ? tr('Vérifier et déposer') : tr('Continuer mon dossier'), action: () => _aller(m.isEmpty ? 'R' : sectionDe(m.first)))],
    );
  }

  Widget _une(BuildContext context, String s) {
    final c = context.c, l = _visibles, i = l.indexOf(s), noms = sections(), m = _k.manque, ici = [for (final x in m) if (sectionDe(x) == s) x];
    final suivante = i + 1 < l.length ? l[i + 1] : null;
    return Ecran(
      key: ValueKey('section-$s'),
      barre: Barre(noms[s], retour: () => _aller(null), interne: true),
      ecart: 20,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      enfants: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Text(tr('Étape {n} sur {t}', {'n': i + 1, 't': l.length}), style: Textes.caption.copyWith(color: c.ink3)),
          EtatEnregistrement(_k.sauvegarde),
        ]),
        if (s == 'P')
          EtapePieces(_k)
        else if (s == 'R') ...[
          if (m.isEmpty)
            Alerte(tr('Dossier complet. Vérifiez le récapitulatif puis déposez-le.'), ton: Ton.ok)
          else ...[
            Alerte(tr('Avant de déposer, complétez les points ci-dessous.'), ton: Ton.attente),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final x in m) Rangee(icone: 'pen', titre: libelleManque(x), detail: noms[sectionDe(x)], action: () => _aller(sectionDe(x)))]),
          ],
          ResumeFormulaire(_k.f, _k.ref),
          Text(tr('Après le dépôt, le dossier n’est plus modifiable. Étapes : présélection, entretien et test pratique, délibération.'), style: context.corps.copyWith(color: c.ink2)),
        ] else
          SectionFormulaire(s, _k),
        if (s != 'R' && ici.isNotEmpty) Text(tr('Reste à compléter : {x}.', {'x': ici.map(libelleManque).join(', ')}), style: Textes.caption.copyWith(color: c.ink3)),
      ],
      pied: [
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        if (suivante != null) Bouton(tr('Continuer : {x}', {'x': noms[suivante]}), action: () => _aller(suivante)) else Bouton(tr('Déposer mon dossier'), icone: 'send', action: m.isEmpty && _k.pieceEnCours == null ? _deposer : null),
      ],
    );
  }
}
