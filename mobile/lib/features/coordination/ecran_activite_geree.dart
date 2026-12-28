import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import '../scanner/ecran_scanner.dart';
import 'activites_gestion.dart';
import 'affiche_activite.dart';
import 'ecran_activite_form.dart';
import 'ecran_coordination.dart' show Chiffre;
import 'ecran_paiement_recu.dart';
import 'equipe.dart';

/// Une activité : fiche, inscrits et paiements, réglages.
class EcranActiviteGeree extends ConsumerStatefulWidget {
  const EcranActiviteGeree(this.code, {super.key});
  final String code;
  @override
  ConsumerState<EcranActiviteGeree> createState() => _EcranActiviteGereeState();
}

class _EcranActiviteGereeState extends ConsumerState<EcranActiviteGeree> {
  static const _pas = 40;
  final _q = TextEditingController(), _email = TextEditingController();
  String _vue = 'fiche', _filtre = 'tous';
  int _montrees = _pas;
  bool _envoi = false;

  @override
  void dispose() {
    _q.dispose();
    _email.dispose();
    super.dispose();
  }

  void _retour() => context.canPop() ? context.pop() : context.go(R.activitesGestion);

  /// Une action à la fois ; la fiche est relue ensuite.
  Future<bool> _faire(ActiviteGeree a, Future<dynamic> Function(Api api) envoi, {required bool Function(ActiviteGeree) fait, String? dit, String? doute}) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() => _envoi = true);
    try {
      await agir(api, a.id, () => envoi(api), fait);
      actualiserGestion(k, a.id);
      if (mounted && dit != null) dire(context, dit);
      return true;
    } on ErreurApi catch (e) {
      if (e.code == 404 || e.code == 409) actualiserGestion(k, a.id);
      if (mounted) dire(context, doute != null && (e.reseau || e.code >= 500) ? doute : messageErreur(e));
      return false;
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _etat(ActiviteGeree a, String etat) async {
    if (etat == 'cancelled' && !await confirmer(context, titre: tr('Annuler cette activité ?'), texte: tr('Elle disparaît des annonces et l’entrée est bloquée. Les inscrits ne sont ni prévenus ni remboursés automatiquement : écrivez-leur, et annulez les paiements un par un.'), oui: tr('Annuler l’activité'), danger: true)) return;
    if (!mounted) return;
    await _faire(a, (api) => api.patch('/paiements/admin/${a.id}/', {'state': etat}), fait: (x) => x.etat == etat, dit: switch (etat) { 'closed' => tr('Inscriptions fermées.'), 'cancelled' => tr('Activité annulée.'), _ => tr('Inscriptions ouvertes.') });
  }

  /// Fiche relue juste avant un envoi qui ne se défait pas : la comparaison d'après une coupure part d'un état récent.
  Future<ActiviteGeree?> _fraiche(ActiviteGeree a) async {
    setState(() => _envoi = true);
    try {
      return ActiviteGeree(await ref.read(apiProvider).get('/paiements/admin/${a.id}/') as Json);
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
      return null;
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _rappeler(ActiviteGeree a) async {
    if (!await confirmer(context, titre: tr('Envoyer un rappel maintenant ?'), texte: tr('Une notification part aux personnes visées qui ne sont pas encore inscrites.'), oui: tr('Envoyer le rappel')) || !mounted) return;
    final avant = await _fraiche(a);
    if (avant == null || !mounted) return;
    int? n;
    final fait = await _faire(a, (api) async => n = nombre(((await api.post('/paiements/admin/${a.id}/rappel/')) as Json)['sent']), fait: (x) => x.dernierRappel != avant.dernierRappel, doute: tr('Pas de réponse. Actualisez la fiche et regardez l’heure du dernier envoi avant de recommencer.'));
    if (mounted && fait) dire(context, n == null ? tr('Rappel envoyé.') : tr('Rappel envoyé à {n} personne(s).', {'n': n!}));
  }

  Future<void> _cloturer(ActiviteGeree a) async {
    if (!await confirmer(context, titre: tr('Clôturer la formation ?'), texte: tr('Chaque participant entré avec son QR code reçoit la proposition d’ajouter cette formation à son CV. Vous pourrez recommencer pour des entrées plus tardives.'), oui: tr('Clôturer et proposer')) || !mounted) return;
    final avant = await _fraiche(a);
    if (avant == null || !mounted) return;
    int? n;
    final fait = await _faire(a, (api) async => n = nombre(((await api.post('/paiements/admin/${a.id}/cloturer-formation/')) as Json)['proposed']), fait: (x) => x.clotureeLe != avant.clotureeLe || x.cvProposes != avant.cvProposes);
    if (mounted && fait) dire(context, n == null ? tr('Formation clôturée.') : tr('Ajout au CV proposé à {n} participant(s).', {'n': n!}));
  }

  /// Plusieurs photos d'un coup, avec une légende commune. Une photo refusée n'arrête pas l'envoi des autres.
  Future<void> _photos(ActiviteGeree a) async {
    final r = await Navigator.of(context).push<(List<Fichier>, String)>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EcranPhotos(reste: 40 - a.photos.length)));
    if (r == null || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    final (photos, legende) = r;
    setState(() => _envoi = true);
    var n = 0, connues = a.photos.length;
    String? erreur;
    for (final f in photos) {
      try {
        await agir(api, a.id, () => api.televerser('/paiements/admin/${a.id}/photos/', f, champs: {if (legende.isNotEmpty) 'caption': legende}), (x) => x.photos.length > connues);
        n++;
        connues++;
      } on ErreurApi catch (e) {
        erreur = messageErreur(e);
        if (e.reseau) break;
      }
    }
    actualiserGestion(k, a.id);
    if (!mounted) return;
    setState(() => _envoi = false);
    dire(context, [if (n > 0) tr('{n} photo(s) ajoutée(s).', {'n': n}), ?erreur].join(' '));
  }

  Future<void> _nouvelleAffiche(ActiviteGeree a) async {
    final Fichier? f;
    try {
      f = await demanderFichier(context, titre: tr('Affiche de l’activité'), pdf: false, cote: coteEcran);
    } on ErreurFichier catch (e) {
      if (mounted) dire(context, tr(e.message));
      return;
    }
    if (f == null || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    await _faire(a, (api) => api.televerser('/paiements/admin/${a.id}/affiche/', f), fait: (x) => !a.affiche && x.affiche, dit: tr('Affiche enregistrée.'));
    imageChangee(k, _cheminAffiche(a));
  }

  Future<void> _supprimerImage(ActiviteGeree a, {int? photo}) async {
    if (!await confirmer(context, titre: photo == null ? tr('Supprimer l’affiche ?') : tr('Supprimer la photo ?'), texte: tr('Elle disparaît de la fiche de l’activité.'), oui: tr('Supprimer'), danger: true) || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    await _faire(a, (api) => api.supprimer('/paiements/admin/${a.id}/${photo == null ? 'affiche' : 'photos/$photo'}/'), fait: (x) => photo == null ? !x.affiche : !x.photos.any((p) => nombre(p['id']) == photo));
    if (photo == null) imageChangee(k, _cheminAffiche(a));
  }

  Future<void> _accueil(ActiviteGeree a, String email, {bool retirer = false}) async {
    bool present(ActiviteGeree x) => x.accueil.any((s) => texte(s['email']).toLowerCase() == email.toLowerCase());
    if (await _faire(a, (api) => api.post('/paiements/admin/${a.id}/scanners/', {'email': email, if (retirer) 'remove': true}), fait: (x) => present(x) != retirer, dit: retirer ? tr('Accès retiré.') : tr('Cette personne peut scanner les entrées. Elle est prévenue.')) && !retirer) _email.clear();
  }

  static String _cheminAffiche(Activite a) => '/paiements/media/${a.code}/affiche/';

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), titre = tr('Activité'), liste_ = ref.watch(gestionProvider);
    final id = liste_.value?.activites.where((a) => a.code == widget.code).firstOrNull?.id;
    if (u == null) return const Scaffold();
    if (id == null) {
      return EcranCharge<GestionActivites>(
          // Juste après une création, l'ancienne liste ne contient pas encore l'activité.
          etat: liste_.isLoading ? const AsyncLoading() : liste_.hasError ? AsyncError(liste_.error!, liste_.stackTrace ?? StackTrace.empty) : liste_,
          titre: titre,
          retour: _retour,
          recharger: () => ref.refresh(gestionProvider.future),
          enfants: (_) => [EtatVide(icone: 'ticket', titre: tr('Activité introuvable'), texte: tr('Elle a peut-être été supprimée.'))]);
    }
    final gere = u.peut('coord.pay.manage'), scanne = u.peut('coord.pay.scan');
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<ActiviteGeree>(
                etat: ref.watch(activiteGereeProvider(id)),
                titre: titre,
                retour: _retour,
                recharger: () {
                  ref.invalidate(gestionProvider);
                  return ref.refresh(activiteGereeProvider(id).future);
                },
                pied: (a) => [if (scanne && !a.annulee && !a.carte && _vue == 'fiche') Bouton(tr('Scanner les entrées'), icone: 'scan', action: () => scannerActivite(context, a.id))],
                enfants: (a) => [
                      _entete(a),
                      ChoixSegments(options: {'fiche': tr('Fiche'), 'inscrits': tr('Inscrits ({n})', {'n': a.participants})}, valeur: _vue, change: (v) => setState(() => _vue = v)),
                      if (_envoi) const LinearProgressIndicator(minHeight: 2),
                      ...(_vue == 'fiche' ? _fiche(a, gere) : _inscrits(a, gere)),
                    ])));
  }

  Widget _entete(ActiviteGeree a) {
    final c = context.c;
    final (etat, ton) = a.etatLu;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(etat, ton: ton), Etiquette(a.nature), Etiquette(a.prix)]),
      Semantics(header: true, child: Text(a.titre, style: Textes.titleLg.copyWith(color: c.ink))),
      Text([quand(a.debut), if (a.lieu.isNotEmpty) isole(a.lieu)].join(' · '), style: context.corps.copyWith(color: c.ink2)),
    ]);
  }

  List<Widget> _fiche(ActiviteGeree a, bool gere) {
    final c = context.c, corps = context.corps.copyWith(color: c.ink2), lien = '$siteUrl/p/${a.code}';
    final ou = <String>[if (a.diffusion['actualites'] == true) tr('Actualités'), if (a.diffusion['publique'] == true) tr('e-Valve publique'), ...a.universites, for (final x in ref.read(gestionProvider).value?.auditoires ?? const []) if (a.auditoires.contains(x.id)) x.nom];
    return [
      IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
        Expanded(child: Chiffre('${a.participants}', tr('Inscrits'))),
        Expanded(child: Chiffre('${a.entres}', tr('Entrés'))),
      ])),
      if (!a.gratuite) Recu([(tr('Encaissé'), a.encaisse), (tr('Paiements confirmés'), '${a.payes}'), (tr('Paiements en attente'), '${a.enAttente}')]),
      Text(placesDe(a), style: corps),
      if (a.partages > 0) Text([tr('{n} partage(s)', {'n': a.partages}), if (a.partagesPar.isNotEmpty) a.partagesPar].join(' : '), style: corps),
      if (a.retablies.isNotEmpty) Text(tr('Le paiement rétablit : {x}.', {'x': [for (final t in a.retablies) tachesEtudiant()[t] ?? t].join(', ')}), style: corps),
      if (gere && !a.annulee)
        Wrap(spacing: 8, runSpacing: 8, children: [
          Bouton(tr('Modifier'), icone: 'pen', petit: true, genre: Genre.secondaire, action: () async {
            // Lue à l'instant : les auditoires et la fiche peuvent avoir changé.
            final g = ref.read(gestionProvider).value;
            await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => EcranActiviteForm(a: a, auditoires: g?.auditoires ?? const [], retablissables: g?.retablissables ?? const [])));
          }),
          if (a.etat == 'open') Bouton(tr('Fermer les inscriptions'), petit: true, genre: Genre.secondaire, action: () => _etat(a, 'closed')) else Bouton(tr('Rouvrir les inscriptions'), petit: true, genre: Genre.secondaire, action: () => _etat(a, 'open')),
        ]),
      if (a.annulee && gere) Bouton(tr('Rétablir l’activité'), genre: Genre.secondaire, action: () => _etat(a, 'open')),
      if (!a.annulee && !a.carte) ...[
        TitrePartie(tr('Lien et QR code')),
        Bloc(enfants: [
          Center(child: CodeQr(lien, taille: 180)),
          Text(a.code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(color: c.ink)),
          Bouton(tr('Partager le lien'), icone: 'share', petit: true, action: () async {
            try {
              await SharePlus.instance.share(ShareParams(text: '${a.titre}\n$lien', subject: a.titre));
            } catch (_) {
              if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
            }
          }),
          Bouton(tr('Affiche à imprimer (PDF)'), icone: 'dl', petit: true, genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Affiche'), fichier: 'Affiche ${a.code}', faire: () async => (octets: await afficheActivitePdf(a), avis: ''))))),
          Bouton(tr('Copier le lien'), petit: true, genre: Genre.discret, action: () async {
            await Clipboard.setData(ClipboardData(text: lien));
            if (mounted) dire(context, tr('Lien copié'));
          }),
        ]),
        TitrePartie(tr('Annonce et rappels')),
        Text(ou.isEmpty ? tr('Cette activité n’est annoncée nulle part : seul son lien permet de s’inscrire.') : tr('Annoncée : {x}.', {'x': ou.map(isole).join(', ')}), style: corps),
        if (a.diffusee) ...[
          Text([a.rappel == 0 ? tr('Aucun rappel automatique') : tr('Rappel toutes les {n} h', {'n': a.rappel}), if (a.dernierRappel.isNotEmpty) tr('dernier envoi : {x}', {'x': moment(a.dernierRappel)})].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
          if (gere && a.ouverte) Bouton(tr('Envoyer un rappel maintenant'), icone: 'bell', genre: Genre.secondaire, action: () => _rappeler(a)),
        ],
      ],
      if (a.academique) ...[
        TitrePartie(tr('Clôture de la formation')),
        Text(a.clotureeLe.isEmpty ? tr('La clôture est automatique à la fin prévue : les participants entrés avec leur QR code peuvent alors ajouter la formation à leur CV. Vous pouvez aussi la faire maintenant.') : tr('Clôturée le {x}. Ajout au CV proposé : {p}, accepté : {n}.', {'x': moment(a.clotureeLe), 'p': a.cvProposes, 'n': a.cvAcceptes}), style: corps),
        if (gere && !a.annulee) Bouton(a.clotureeLe.isEmpty ? tr('Clôturer la formation') : tr('Proposer aux nouveaux entrés'), icone: 'cv', genre: Genre.secondaire, action: a.entres == 0 ? null : () => _cloturer(a)),
        if (gere && a.entres == 0) Text(tr('Possible dès la première entrée scannée.'), style: Textes.caption.copyWith(color: c.ink3)),
      ],
      if (!a.carte) ...[
        TitrePartie(tr('Personnes à l’accueil')),
        Text(tr('Elles peuvent scanner les entrées de cette activité avec leur propre téléphone.'), style: corps),
        for (final s in a.accueil)
          Bloc(marge: const EdgeInsetsDirectional.only(start: 12), enfants: [
            Row(children: [
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(texte(s['name']), style: Textes.bodyStrong.copyWith(color: c.ink)), Text(texte(s['email']), style: Textes.caption.copyWith(color: c.ink3))]))),
              if (gere) BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': texte(s['name'])}), couleur: c.ink3, action: () => _accueil(a, texte(s['email']), retirer: true)),
            ])
          ]),
        if (gere && !a.annulee) ...[
          Champ(tr('Ajouter une personne'), controle: _email, clavier: TextInputType.emailAddress, indice: tr('E-mail de son compte STEP-Up'), change: (_) => setState(() {})),
          Bouton(tr('Donner l’accès au scanner'), icone: 'plus', petit: true, genre: Genre.secondaire, action: _email.text.contains('@') ? () => _accueil(a, _email.text.trim()) : null),
        ],
        TitrePartie(tr('Affiche et photos')),
        if (a.affiche)
          Semantics(
              button: true,
              label: tr('Agrandir l’affiche'),
              child: InkWell(onTap: () => ouvrirFichier(context, ref, chemin: _cheminAffiche(a), titre: a.titre, nom: 'affiche-${a.code}.jpg', pdf: false), child: ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: ImageServeur(_cheminAffiche(a), defaut: ColoredBox(color: c.wash)))))),
        if (gere)
          Wrap(spacing: 8, runSpacing: 8, children: [
            Bouton(a.affiche ? tr('Remplacer l’affiche') : tr('Ajouter l’affiche'), icone: 'image', petit: true, genre: Genre.secondaire, action: () => _nouvelleAffiche(a)),
            if (a.affiche) Bouton(tr('Supprimer l’affiche'), petit: true, genre: Genre.discret, action: () => _supprimerImage(a)),
            if (a.photos.length < 40) Bouton(tr('Ajouter des photos'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => _photos(a)),
          ]),
        if (a.photos.isNotEmpty)
          GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, children: [
            for (final p in a.photos)
              () {
                final chemin = '/paiements/media/${a.code}/photo/${nombre(p['id'])}/';
                return Stack(fit: StackFit.expand, children: [
                  InkWell(onTap: () => ouvrirFichier(context, ref, chemin: chemin, titre: tr('Photo de l’activité'), nom: 'photo-${nombre(p['id'])}.jpg', pdf: false), child: ClipRRect(borderRadius: rayon, child: ImageServeur(chemin, largeur: 400, libelle: texte(p['caption']).isEmpty ? tr('Photo de l’activité') : texte(p['caption']), defaut: ColoredBox(color: c.wash)))),
                  if (gere) PositionedDirectional(top: 0, end: 0, child: Material(color: c.surface, shape: const CircleBorder(), child: BoutonIcone('x', libelle: tr('Supprimer la photo'), action: () => _supprimerImage(a, photo: nombre(p['id']))))),
                ]);
              }(),
          ]),
        if (gere && !a.annulee) Bouton(tr('Annuler l’activité'), genre: Genre.discret, action: () => _etat(a, 'cancelled')),
      ],
    ];
  }

  List<Widget> _inscrits(ActiviteGeree a, bool gere) {
    final c = context.c, q = _q.text.trim(), tous = a.paiements;
    bool dans(PaiementRecu p, String f) => switch (f) { 'confirmer' => p.aConfirmer && p.statut == 'pending', 'confirmes' => p.statut == 'confirmed', 'attente' => p.statut == 'pending' && !p.aConfirmer, 'echoues' => p.statut == 'failed' || p.statut == 'expired', 'annules' => p.statut == 'refunded' || p.statut == 'cancelled', _ => true };
    String compte(String nom, String f) => '$nom (${tous.where((p) => dans(p, f)).length})';
    final l = [for (final p in tous) if (dans(p, _filtre) && trouve(q, [p.nom, p.email, p.universite], [p.reference, p.billet])) p];
    return [
      if (tous.isEmpty)
        EtatVide(icone: 'users', titre: tr('Aucun inscrit pour l’instant'), texte: tr('Partagez le lien de l’activité ou envoyez un rappel.'))
      else ...[
        Filtres(options: {'tous': compte(tr('Tous'), 'tous'), 'confirmer': compte(tr('Virements à confirmer'), 'confirmer'), 'confirmes': compte(tr('Confirmés'), 'confirmes'), 'attente': compte(tr('En attente'), 'attente'), 'echoues': compte(tr('Non aboutis'), 'echoues'), 'annules': compte(tr('Annulés'), 'annules')}, valeur: _filtre, change: (v) => setState(() {
              _filtre = v;
              _montrees = _pas;
            })),
        Champ(tr('Rechercher un inscrit'), controle: _q, indice: tr('Nom, e-mail ou référence'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montrees = _pas)),
        if (l.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun inscrit ne correspond dans cette liste.')),
      ],
      for (final p in l.take(_montrees))
        Semantics(
            key: ValueKey(p.id),
            button: true,
            child: Material(
                color: c.surface,
                shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
                child: InkWell(
                    borderRadius: rayon,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPaiementRecu(a.id, p.id))),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(spacing: 8, children: [
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                            Text(p.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                            Text([p.gratuit ? p.prix : '${sens(p.prix)} · ${p.moyen}', moment(p.creeLe)].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                            Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(p.statutLu.$1, ton: p.statutLu.$2), if (p.entreLe.isNotEmpty) Etiquette(tr('Entré'), ton: Ton.ok)]),
                          ])),
                          const Chevron(),
                        ]))))),
      if (l.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
    ];
  }
}
