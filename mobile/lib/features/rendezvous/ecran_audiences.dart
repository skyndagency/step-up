import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import 'creneau.dart';
import 'jeton.dart';
import 'rendezvous.dart';

/// L'étudiant demande un rendez-vous à la coordination, suit sa demande, puis reçoit son jeton.
class EcranAudiences extends ConsumerStatefulWidget {
  const EcranAudiences({super.key});
  @override
  ConsumerState<EcranAudiences> createState() => _EcranAudiencesState();
}

class _EcranAudiencesState extends ConsumerState<EcranAudiences> {
  final _motif = TextEditingController();
  Personne? _qui;
  Instant? _quand;
  String? _erreur;

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<MesAudiences> _relu() async => MesAudiences(await ref.read(apiProvider).get('/rendez-vous/') as Json);

  Future<void> _demander() async {
    final q = _quand, p = _qui;
    if (p == null) return;
    if (q == null) return setState(() => _erreur = tr('Choisissez un jour et une heure.'));
    if (_motif.text.trim().length < 5) return setState(() => _erreur = tr('Écrivez le motif de votre rendez-vous.'));
    setState(() => _erreur = null);
    try {
      await envoyer(() => ref.read(apiProvider).post('/rendez-vous/', {'responsable': p.id, 'motif': _motif.text.trim(), 'jour': q.jour, 'heure': q.heure}), fait: () async => (await _relu()).enCours != null);
    } catch (e) {
      if (mounted) setState(() => _erreur = e is ErreurApi ? messageEnvoi(e) : messageErreur(e));
      return;
    }
    if (!mounted) return;
    dire(context, tr('Demande envoyée.'));
    setState(() {
      _qui = null;
      _quand = null;
      _motif.clear();
    });
    await ref.refresh(audiencesProvider.future).then<void>((_) {}, onError: (_) {});
  }

  Future<void> _annuler(Audience a) async {
    if (!await confirmer(context, titre: tr('Annuler ce rendez-vous ?'), texte: tr('La place sera donnée à un autre étudiant.'), oui: tr('Annuler le rendez-vous'), danger: true)) return;
    try {
      await envoyer(() => ref.read(apiProvider).post('/rendez-vous/${a.id}/annuler/'), fait: () async => (await _relu()).enCours == null);
      if (mounted) dire(context, tr('Rendez-vous annulé.'));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) await ref.refresh(audiencesProvider.future).then<void>((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<MesAudiences>(
        etat: ref.watch(audiencesProvider),
        titre: tr('Prendre rendez-vous'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(jetonProvider);
          return ref.refresh(audiencesProvider.future);
        },
        enfants: (m) {
          final cours = m.enCours, passees = [for (final x in m.miennes) if (x.id != cours?.id) x];
          return [
            if (cours != null)
              ..._suivi(cours)
            else if (m.personnes.isEmpty)
              EtatVide(icone: 'clock', titre: tr('Rendez-vous pas encore ouverts'), texte: tr('Dès que votre coordination publie ses horaires, vous pourrez choisir un jour ici.'))
            else
              ..._formulaire(m),
            if (passees.isNotEmpty) ...[
              const SizedBox(height: 8),
              TitrePartie(tr('Mes demandes précédentes')),
              for (final x in passees) CarteAudience(x),
            ],
          ];
        });
  }

  List<Widget> _formulaire(MesAudiences m) {
    final c = context.c, q = _quand;
    return [
      TitreEcran(tr('Rencontrer la coordination'), texte: tr('Choisissez la personne, le jour et l’heure. Après son accord, vous recevez un jeton avec votre numéro.')),
      _Etape(1, tr('Qui voulez-vous rencontrer ?')),
      for (final p in m.personnes)
        Semantics(
            inMutuallyExclusiveGroup: true,
            checked: _qui?.id == p.id,
            button: true,
            child: Material(
                color: _qui?.id == p.id ? c.wash : c.surface,
                shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: _qui?.id == p.id ? c.brandIndigo : c.line, width: _qui?.id == p.id ? 2 : 1)),
                child: InkWell(
                    borderRadius: rayon,
                    onTap: () => setState(() {
                          if (_qui?.id != p.id) _quand = null;
                          _qui = p;
                          _erreur = null;
                        }),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(spacing: 12, children: [
                          Portrait(p.photo, nom: p.nom, taille: 64, accent: _qui?.id == p.id),
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                            Text(isole(p.nom), style: Textes.bodyStrong.copyWith(color: c.ink)),
                            Text(p.fonction, style: Textes.label.copyWith(color: c.action)),
                            Text(p.bureau, style: Textes.caption.copyWith(color: c.ink2)),
                          ])),
                          if (_qui?.id == p.id) Icone('check', couleur: c.action),
                        ]))))),
      if (_qui case final p?) ...[
        _Etape(2, tr('Quel jour et à quelle heure ?')),
        ChoixCreneau(p.id, key: ValueKey(p.id), valeur: _quand, change: (v) => setState(() => _quand = v)),
        _Etape(3, tr('Pour quelle raison ?')),
        Champ(tr('Motif du rendez-vous'), controle: _motif, lignes: 3, max: 500, indice: tr('Ex. Retrait de mon relevé de notes de L1.'), action: TextInputAction.newline, capitales: TextCapitalization.sentences),
        if (m.copie.isNotEmpty) Alerte(tr('Votre CP reçoit une copie de cette demande, avec le motif : {x}', {'x': isole(m.copie)}), icone: 'users'),
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        if (q != null) Text('${jourDit(q.jour)} · ${sens(q.heure)}', textAlign: TextAlign.center, style: Textes.subtitle.copyWith(color: c.action)),
        Bouton(tr('Demander ce rendez-vous'), icone: 'send', action: _demander),
      ],
    ];
  }

  List<Widget> _suivi(Audience a) {
    final c = context.c, ok = a.etat == 'valide';
    final (nom, ton) = etatAudience(a.etat);
    return [
      Bloc(accent: true, enfants: [
        Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(nom, ton: ton)),
        Text(jourDit(a.jour), style: Textes.titleLg.copyWith(color: c.ink)),
        Text(sens(a.heure), style: Textes.display.copyWith(color: c.action)),
        Text('${isole(a.nom)} · ${a.fonction}', style: Textes.bodyStrong.copyWith(color: c.ink)),
        Text(a.lieu.isEmpty ? a.bureau : a.lieu, style: Textes.label.copyWith(color: c.ink2)),
        Text('« ${a.motif} »', style: context.corps.copyWith(color: c.ink2)),
        LigneEtape(1, tr('Demande envoyée'), fait: true),
        LigneEtape(2, tr('Accord de la coordination'), fait: ok, ici: !ok),
        LigneEtape(3, tr('Jeton reçu'), fait: ok),
        if (!ok) Text(tr('Votre place est gardée. Votre jeton arrive ici dès que la coordination accepte.'), style: Textes.label.copyWith(color: c.ink2)),
      ]),
      if (ok) Jeton(a.id, key: ValueKey(a.cle)),
      Bouton(tr('Annuler le rendez-vous'), genre: Genre.discret, action: () => _annuler(a)),
    ];
  }
}

class _Etape extends StatelessWidget {
  const _Etape(this.n, this.nom);
  final int n;
  final String nom;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(spacing: 12, children: [
        Container(width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: context.c.brandIndigo), child: Text('$n', textScaler: TextScaler.noScaling, style: Textes.label.copyWith(color: context.c.onBrand))),
        Expanded(child: TitrePartie(nom.replaceAll(' ?', '\u00a0?'))),
      ]));
}

/// Un rendez-vous dans une liste. [etudiant] : vue du CP et du bureau, le nom et le matricule d'abord.
class CarteAudience extends StatelessWidget {
  const CarteAudience(this.a, {super.key, this.etudiant = false, this.personne = true, this.actions = const [], this.appeler});
  final Audience a;
  final bool etudiant, personne;
  final List<Widget> actions;
  final VoidCallback? appeler;
  @override
  Widget build(BuildContext context) {
    final (nom, ton) = etatAudience(a.etat);
    final c = context.c, fin = Textes.caption.copyWith(color: c.ink2);
    return Bloc(marge: const EdgeInsets.all(12), ecart: 8, enfants: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(color: c.wash, borderRadius: rayon),
            child: Column(children: [
              FittedBox(child: Text(a.heure, textDirection: TextDirection.ltr, style: Textes.subtitle.copyWith(color: c.action))),
              FittedBox(child: Text(a.numero > 0 && a.etat != 'refuse' ? 'n° ${numeroJeton(a.numero)}' : '${a.duree} min', textDirection: TextDirection.ltr, style: fin)),
            ])),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text(isole(etudiant ? a.etudiant : a.nom), style: Textes.bodyStrong.copyWith(color: c.ink)),
          if (etudiant) Text(sens(a.matricule), style: Textes.matricule.copyWith(fontSize: 12, height: 16 / 12, color: c.ink2)),
          Text(jourDit(a.jour), style: fin),
          if (a.motif.isNotEmpty) Text(a.motif, style: Textes.label.copyWith(color: c.ink)),
          if (etudiant && a.promotion.isNotEmpty) Text(a.promotion, style: fin),
          if (etudiant && personne) Text(tr('Avec {x}', {'x': '${isole(a.nom)} · ${a.fonction}'}), style: fin),
          if (a.raison.isNotEmpty) Text(tr('Raison : {x}', {'x': isole(a.raison)}), style: fin),
        ])),
      ]),
      Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [Etiquette(nom, ton: ton), if (appeler != null) Lien(sens(a.telephone), action: appeler)]),
      ...actions,
    ]);
  }
}
