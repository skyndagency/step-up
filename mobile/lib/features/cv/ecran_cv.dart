import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart' show photoCarte;
import 'cadrage.dart';
import 'champs_cv.dart';
import 'cv.dart';
import 'ecran_apercu.dart';
import 'ecran_couleur.dart';
import 'ecran_partage.dart';
import 'ecran_rubrique.dart';
import 'editeur.dart';
import 'pdf.dart' show moisCv;

/// Message si la photo est trop petite pour une impression nette, sinon null.
String? refusPhoto(ImagePrete p) => p.largeur < photoMinL || p.hauteur < photoMinH ? tr('Image trop petite ({l} × {h} px) : 300 × 400 px minimum pour une impression nette.', {'l': p.largeur, 'h': p.hauteur}) : null;

/// Mon CV : tout s'enregistre au fil de la saisie.
class EcranCv extends ConsumerStatefulWidget {
  const EcranCv({super.key});
  @override
  ConsumerState<EcranCv> createState() => _EcranCvState();
}

class _EcranCvState extends ConsumerState<EcranCv> {
  EditeurCv? _ed;
  Object? _erreur;
  List<Json> _propositions = const [];
  String? _erreurPhoto;
  late final AppLifecycleListener _vie;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onHide: _cacher, onResume: () => _ed?.relire().ignore());
    _charger();
  }

  @override
  void dispose() {
    _vie.dispose();
    _ed?.dispose();
    super.dispose();
  }

  void _cacher() {
    final ed = _ed;
    if (ed == null) return;
    if (ed.sauvegarde.enAttente) ed.garderSecours().ignore();
    ed.sauvegarde.vider().ignore();
  }

  Future<void> _charger() async {
    if (_erreur != null) setState(() => _erreur = null);
    final api = ref.read(apiProvider);
    try {
      final cv = lireCv(await api.get('/cv/me/'));
      if (!mounted) return;
      final ed = EditeurCv(api, cv, compte: ref.read(moiProvider)?.id), repris = await ed.reprendreSecours();
      if (!mounted) return ed.dispose();
      setState(() => _ed = ed);
      if (repris) dire(context, tr('Votre dernière saisie non envoyée a été retrouvée.'));
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = e);
      return;
    }
    try {
      final p = await _ed!.propositions();
      if (mounted) setState(() => _propositions = p);
    } on ErreurApi {
      // Les propositions reviendront à la prochaine ouverture.
    }
  }

  void _quitter() {
    ref.invalidate(cvProvider); // la Cohorte et l'accueil relisent le CV à jour
    context.canPop() ? context.pop() : context.go(R.accueil);
  }

  /// Retour : on enregistre d'abord. Si c'est impossible, la personne choisit de rester ou de partir : sa saisie reste sur le téléphone.
  Future<void> _retour() async {
    if (_sortie) return;
    _sortie = true;
    try {
      await _sortir();
    } finally {
      _sortie = false;
    }
  }

  bool _sortie = false;
  Future<void> _sortir() async {
    final ed = _ed;
    if (ed != null && ed.sauvegarde.occupe) {
      if (!await confirmer(context, titre: tr('Quitter pendant l’envoi ?'), texte: tr('Un fichier est en cours d’envoi. Si vous quittez maintenant, il ne sera pas joint.'), oui: tr('Quitter'), danger: true)) return;
      if (ed.sauvegarde.occupe) {
        await ed.garderSecours();
        ed.sauvegarde.oublier();
        if (mounted) _quitter();
        return;
      }
    }
    if (ed == null || await ed.sauvegarde.vider()) {
      if (mounted) _quitter();
      return;
    }
    if (mounted && await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Vos dernières modifications ne sont pas encore envoyées. Elles restent sur ce téléphone et seront reprises à la prochaine ouverture.'), oui: tr('Quitter'))) {
      ed.sauvegarde.oublier();
      if (mounted) _quitter();
    }
  }

  void _ouvrir(Widget e) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => e));

  Future<void> _repondre(Json p, bool oui) async {
    try {
      await _ed!.repondre(p, oui: oui);
      if (!mounted) return;
      setState(() => _propositions = [for (final x in _propositions) if (x['id'] != p['id']) x]);
      dire(context, oui ? tr('Ajouté à votre CV') : tr('Bien noté : rien n’est ajouté à votre CV'));
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  Future<void> _choisirPhoto() async {
    setState(() => _erreurPhoto = null);
    try {
      final f = await demanderFichier(context, titre: tr('Photo passeport'), pdf: false);
      if (f == null) return;
      final p = await preparerImage(f.octets, cote: 1400), refus = refusPhoto(p);
      if (!mounted) return;
      if (refus != null) return setState(() => _erreurPhoto = refus);
      final k = await Navigator.push(context, MaterialPageRoute<Cadrage>(builder: (_) => EcranCadrage(image: MemoryImage(p.octets), depart: Cadrage(p.largeur, p.hauteur, cy: p.hauteur / p.largeur > 1.4 ? .4 : .5))));
      if (k == null) return;
      await _ed!.poserPhoto(p, k);
      if (mounted) dire(context, tr('Photo passeport ajoutée'));
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreurPhoto = tr(e.message));
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreurPhoto = messageErreur(e));
    }
  }

  Future<void> _recadrer(ImageProvider i, Cadrage k) async {
    final n = await Navigator.push(context, MaterialPageRoute<Cadrage>(builder: (_) => EcranCadrage(image: i, depart: k)));
    if (n != null) _ed!.modifier((c) => c['passport_crop_data'] = n.json());
  }

  Future<void> _supprimerPhoto() async {
    if (await confirmer(context, titre: tr('Supprimer la photo passeport ?'), texte: tr('Elle sera retirée du CV. Pour la cacher sans la supprimer, décochez plutôt « Afficher la photo ».'), oui: tr('Supprimer'), danger: true)) _ed!.retirerPhoto();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final ed = _ed;
    return PopScope(
      canPop: ed == null,
      onPopInvokedWithResult: (fait, _) {
        if (!fait) _retour();
      },
      child: ed == null
          ? Ecran(barre: Barre(tr('Mon CV'), retour: _quitter), enfants: [
              if (_erreur != null) Bloc(enfants: [Alerte(messageErreur(_erreur!), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: _charger)]) else ...const [Squelette(hauteur: 160), Squelette(hauteur: 280)],
            ])
          : ListenableBuilder(listenable: ed, builder: (context, _) => _page(context, ed)),
    );
  }

  Widget _page(BuildContext context, EditeurCv ed) {
    final c = context.c, titre = '${ed.perso['title'] ?? ''}'.trim();
    return Ecran(
      ecart: 20,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      barre: Barre(tr('Mon CV'), retour: _retour),
      pied: [
        Bouton(tr('Voir mon CV'), icone: 'eye', action: () => _ouvrir(EcranApercuCv(ed.cv))),
        Bouton(tr('Partager mon CV'), icone: 'send', genre: Genre.discret, action: () => _ouvrir(EcranPartageCv(ed))),
      ],
      enfants: [
        EtatEnregistrement(ed.sauvegarde),
        for (final p in _propositions) _Proposition(p, repondre: (oui) => _repondre(p, oui)),
        if (!cvPret(ed.cv)) Alerte(tr('Ajoutez votre titre professionnel : le CV pourra alors être joint à votre dossier Cohorte.'), ton: Ton.attente, icone: 'pen'),
        _photo(context, ed),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Rangee(icone: 'user', titre: tr('Informations générales'), detail: titre.isEmpty ? tr('Titre professionnel à compléter') : titre, action: () => _ouvrir(_EcranInfos(ed))),
          for (final s in ed.sections)
            if (rubriques[s['key']] case final r?)
              Rangee(
                  icone: s['visible'] == false ? 'x' : _icone[s['key']] ?? 'cv',
                  titre: tr(r.titre),
                  detail: [
                    (s['items'] as List).isEmpty ? tr('Vide') : tr('Entrées : {n}', {'n': (s['items'] as List).length}),
                    if (s['visible'] == false) tr('Masquée'),
                  ].join(' · '),
                  action: () => _ouvrir(EcranRubrique(ed, s['key'] as String))),
        ]),
        Bloc(enfants: [
          ChoixSegments(libelle: tr('Modèle'), colonnes: 1, options: {for (final m in modelesCv.entries) m.key: tr(m.value)}, valeur: modelesCv.containsKey(ed.cv['template']) ? ed.cv['template'] as String : 'moderne', change: (m) => ed.modifier((c) => c['template'] = m)),
          Text(tr('Couleur'), style: Textes.label.copyWith(color: c.ink2)),
          _Couleurs(ed),
        ]),
        Rangee(icone: 'clock', titre: tr('Versions du CV'), detail: ed.versions.isEmpty ? tr('Aucune version pour l’instant.') : tr('Dernière : version {n}', {'n': ed.versions.first['version'] ?? '?'}), action: () => _ouvrir(EcranVersionsCv(ed))),
      ],
    );
  }

  static const _icone = {'experience': 'bag', 'education': 'book', 'skills': 'sliders', 'languages': 'globe', 'projects': 'grid', 'references': 'users'};

  Widget _photo(BuildContext context, EditeurCv ed) {
    final c = context.c, i = photoCarte(ed.cv['passport_photo_url'] as String?), k = ed.cadrage, visible = ed.cv['show_passport_photo'] == true, arrondi = ed.cv['photo_frame'] == 'rounded';
    return Bloc(enfants: [
      Semantics(header: true, child: Text(tr('Photo passeport'), style: Textes.title.copyWith(color: c.ink))),
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
        SizedBox(
            width: 96,
            child: i != null && k != null
                ? Opacity(opacity: visible ? 1 : .4, child: PhotoCadree(i, k, rayonCadre: arrondi ? rayonGrand : BorderRadius.zero))
                : AspectRatio(aspectRatio: ratioPhoto, child: Container(alignment: Alignment.center, decoration: BoxDecoration(color: c.surfaceMuted, border: Border.all(color: c.line)), child: Icone('user', taille: 32, couleur: c.ink3)))),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Bouton(i == null || k == null ? tr('Importer une photo') : tr('Remplacer'), genre: Genre.secondaire, petit: true, icone: 'image', action: _choisirPhoto),
          if (i != null && k != null) ...[
            Bouton(tr('Recadrer'), genre: Genre.secondaire, petit: true, action: () {
              _recadrer(i, k);
            }),
            Bouton(tr('Supprimer'), genre: Genre.discret, petit: true, action: () {
              _supprimerPhoto();
            }),
          ],
        ])),
      ]),
      if (_erreurPhoto != null) Alerte(_erreurPhoto!, ton: Ton.erreur),
      if (i == null) Text(tr('Fond clair, visage de face. 300 × 400 px au moins.'), style: Textes.caption.copyWith(color: c.ink3)),
      if (i != null) ...[
        Coche(tr('Afficher la photo sur le CV'), valeur: visible, change: (v) => ed.modifier((c) => c['show_passport_photo'] = v)),
        ChoixSegments(options: {'rect': tr('Rectangulaire'), 'rounded': tr('Coins arrondis')}, valeur: arrondi ? 'rounded' : 'rect', change: (v) => ed.modifier((c) => c['photo_frame'] = v)),
      ],
    ]);
  }
}

/// Couleur du CV : ce sont des données du CV, pas des couleurs de l'application.
class _Couleurs extends StatelessWidget {
  const _Couleurs(this.ed);
  final EditeurCv ed;
  @override
  Widget build(BuildContext context) {
    final actuelle = '${ed.cv['color']}'.toLowerCase();
    return Wrap(spacing: 4, runSpacing: 4, children: [
      for (final h in [...couleursCv, if (!couleursCv.contains(actuelle) && RegExp(r'^#[0-9a-f]{6}$').hasMatch(actuelle)) actuelle])
        Semantics(
          button: true,
          checked: h == actuelle,
          inMutuallyExclusiveGroup: true,
          label: tr('Couleur {x}', {'x': h}),
          child: InkResponse(
            radius: 24,
            onTap: () => ed.modifier((c) => c['color'] = h),
            child: SizedBox.square(
                dimension: 48,
                child: Center(
                    child: Container(
                        width: 36,
                        height: 36,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: h == actuelle ? context.c.ink : context.c.line, width: h == actuelle ? 2 : 1)),
                        child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Color(int.parse('ff${h.substring(1)}', radix: 16))))))),
          ),
        ),
      BoutonIcone('plus', libelle: tr('Autre couleur'), action: () async {
        final h = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => EcranCouleur(lireCouleur(actuelle) ?? const Color(0xff533afd))));
        if (h != null) ed.modifier((c) => c['color'] = h);
      }),
    ]);
  }
}

/// Formation suivie que la Coordination propose d'ajouter au CV.
class _Proposition extends StatelessWidget {
  const _Proposition(this.p, {required this.repondre});
  final Json p;
  final Future<void> Function(bool oui) repondre;
  @override
  Widget build(BuildContext context) {
    final c = context.c, e = (p['item'] as Map? ?? const {}), d = moisCv(e['start']), f = moisCv(e['end']);
    String v(String k) => '${e[k] ?? ''}'.trim();
    final lieu = [v('company'), v('city')].where((s) => s.isNotEmpty).join(' · ');
    return Bloc(accent: true, enfants: [
      Semantics(header: true, child: Text(tr('Ajouter cette activité à votre CV ?'), style: Textes.title.copyWith(color: c.ink))),
      Text(tr('Vous y avez participé. L’expérience est déjà remplie :'), style: context.corps.copyWith(color: c.ink2)),
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(v('role'), style: Textes.bodyStrong.copyWith(color: c.ink)),
        if (lieu.isNotEmpty) Text(lieu, style: Textes.caption.copyWith(color: c.ink2)),
        if (d.isNotEmpty) Text(f.isEmpty || f == d ? d : '$d – $f', style: Textes.caption.copyWith(color: c.ink3)),
        if (v('description').isNotEmpty) Text(v('description'), style: context.corps.copyWith(color: c.ink2)),
      ]),
      Bouton(tr('Oui, l’ajouter'), icone: 'check', action: () => repondre(true)),
      Bouton(tr('Non merci'), genre: Genre.discret, action: () => repondre(false)),
    ]);
  }
}

/// Nom, titre, résumé et contacts.
class _EcranInfos extends StatelessWidget {
  const _EcranInfos(this.ed);
  final EditeurCv ed;
  @override
  Widget build(BuildContext context) {
    Widget champ(String cle, String nom, {int lignes = 1, int max = 200, TextInputType? clavier, TextCapitalization capitales = TextCapitalization.sentences, String indice = ''}) =>
        ChampCvTexte(nom, valeur: '${ed.perso[cle] ?? ''}', lignes: lignes, max: max, clavier: clavier, capitales: capitales, indice: indice, change: (v) => ed.modifier((_) => ed.perso[cle] = v));
    const lien = TextInputType.url, sans = TextCapitalization.none;
    return Ecran(
      ecart: 16,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      barre: Barre(tr('Informations générales'), retour: () => Navigator.pop(context)),
      pied: [Bouton(tr('Terminé'), action: () => Navigator.pop(context))],
      enfants: [
        EtatEnregistrement(ed.sauvegarde),
        champ('full_name', tr('Nom complet'), capitales: TextCapitalization.words),
        champ('title', tr('Titre professionnel')),
        champ('summary', tr('Profil / résumé'), lignes: 4, max: 2000),
        champ('phone', tr('Téléphone'), clavier: TextInputType.phone),
        champ('email', tr('E-mail'), clavier: TextInputType.emailAddress, capitales: sans),
        champ('city', tr('Ville')),
        champ('country', tr('Pays')),
        champ('linkedin', 'LinkedIn', clavier: lien, capitales: sans, indice: 'https://'),
        champ('github', 'GitHub', clavier: lien, capitales: sans, indice: 'https://'),
        champ('portfolio', 'Portfolio', clavier: lien, capitales: sans, indice: 'https://'),
      ],
    );
  }
}
