import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/qr_image.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../coordination/ecran_coordination.dart' show Chiffre;
import 'campagnes_gestion.dart';
import 'ecran_presentation.dart';

/// Campagnes d'inscription (administrateur).
class EcranCampagnes extends ConsumerWidget {
  const EcranCampagnes({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.coord);
    if (ref.watch(moiProvider)?.role != 'superadmin') {
      return Ecran(barre: Barre(tr('Campagnes d’inscription'), retour: retour), enfants: [EtatVide(icone: 'shield', titre: tr('Réservé à l’administrateur'), texte: tr('Les campagnes d’inscription sont créées par l’administrateur de STEP-Up.'))]);
    }
    void ouvrir(int id) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranCampagneGeree(id)));
    return EcranCharge<List<Campagne>>(
        etat: ref.watch(campagnesProvider),
        titre: tr('Campagnes d’inscription'),
        retour: retour,
        ecart: 12,
        recharger: () => ref.refresh(campagnesProvider.future),
        pied: (_) => [
              Bouton(tr('Nouvelle campagne'), icone: 'plus', action: () async {
                final id = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => const EcranCampagneForm()));
                if (id != null && context.mounted) ouvrir(id);
              })
            ],
        enfants: (l) => [
              if (l.isEmpty) EtatVide(icone: 'share', titre: tr('Aucune campagne'), texte: tr('Une campagne donne un QR code à montrer dans une salle ou à imprimer. L’étudiant qui le scanne s’inscrit et reçoit aussitôt son matricule.')),
              if (l.length > 1)
                IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                  Expanded(child: Chiffre('${l.where((k) => k.etat == 'open').length}', tr('Campagnes ouvertes'))),
                  Expanded(child: Chiffre('${l.fold(0, (n, k) => n + k.inscrits)}', tr('Inscrits en tout'))),
                ])),
              for (final k in l)
                Semantics(
                    key: ValueKey(k.id),
                    button: true,
                    child: Material(
                        color: context.c.surface,
                        shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: context.c.line)),
                        child: InkWell(
                            borderRadius: rayon,
                            onTap: () => ouvrir(k.id),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(spacing: 8, children: [
                                  Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                                    Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(k.etatLu.$1, ton: k.etatLu.$2), Etiquette(publicsCampagne()[k.public] ?? k.public)]),
                                    Text(k.nom, style: Textes.bodyStrong.copyWith(color: context.c.ink)),
                                    Text([tr('{n} inscrit(s)', {'n': k.inscrits}), k.periode].join(' · '), style: Textes.caption.copyWith(color: context.c.ink3)),
                                  ])),
                                  const Chevron(),
                                ]))))),
            ]);
  }
}

/// Une campagne : présenter, partager, imprimer, suivre, mettre en pause.
class EcranCampagneGeree extends ConsumerStatefulWidget {
  const EcranCampagneGeree(this.id, {super.key});
  final int id;
  @override
  ConsumerState<EcranCampagneGeree> createState() => _EcranCampagneGereeState();
}

class _EcranCampagneGereeState extends ConsumerState<EcranCampagneGeree> {
  static const _pas = 30;
  final _q = TextEditingController();
  int _montrees = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _relire(ProviderContainer k) {
    k.invalidate(campagnesProvider);
    k.invalidate(campagneGereeProvider(widget.id));
  }

  Future<void> _presenter(Campagne c) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
        builder: (_) => EcranPresentation(
            titre: c.nom,
            lien: c.lien,
            code: c.code,
            depart: c.inscrits,
            // La liste est plus légère que la fiche, qui contient jusqu'à 500 inscrits.
            lire: () async {
              final x = (await lireCampagnes(api)).where((x) => x.id == c.id).firstOrNull;
              return (inscrits: x?.inscrits ?? c.inscrits, ouverte: x?.etat == 'open');
            })));
    _relire(k);
  }

  Future<void> _activer(Campagne c, bool oui) async {
    if (!oui && !await confirmer(context, titre: tr('Mettre en pause la campagne ?'), texte: tr('Le QR code et l’affiche n’acceptent plus d’inscription jusqu’à la reprise.'), oui: tr('Mettre en pause'))) return;
    if (!mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(apiProvider).patch('/campagnes/admin/${c.id}/', {'active': oui});
      if (mounted) dire(context, oui ? tr('Campagne reprise.') : tr('Campagne en pause.'));
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    _relire(k);
  }

  Future<void> _supprimer(Campagne c) async {
    if (!await confirmer(context, titre: tr('Supprimer cette campagne ?'), texte: tr('Le QR code et les affiches déjà imprimées ne fonctionneront plus. Les comptes créés ({n}) restent. Cette suppression est définitive.', {'n': c.inscrits}), oui: tr('Supprimer la campagne'), danger: true)) return;
    if (!mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(apiProvider).supprimer('/campagnes/admin/${c.id}/');
    } on ErreurApi catch (e) {
      // 404 : déjà supprimée, par exemple par un premier envoi resté sans réponse.
      if (e.code != 404) {
        if (mounted) dire(context, messageErreur(e));
        return;
      }
    }
    k.invalidate(campagnesProvider);
    if (!mounted) return;
    dire(context, tr('Campagne supprimée.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final co = context.c;
    return EcranCharge<Campagne>(
        etat: ref.watch(campagneGereeProvider(widget.id)),
        titre: tr('Campagne'),
        retour: () => Navigator.maybePop(context),
        recharger: () => ref.refresh(campagneGereeProvider(widget.id).future),
        pied: (c) => [Bouton(tr('Présenter le QR code'), icone: 'scan', action: () => _presenter(c))],
        enfants: (c) {
          final q = _q.text.trim(), l = [for (final p in c.personnes) if (trouve(q, [texte(p['name']), texte(p['email']), texte(p['university'])])) p];
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(c.etatLu.$1, ton: c.etatLu.$2), Etiquette(publicsCampagne()[c.public] ?? c.public)]),
              Semantics(header: true, child: Text(c.nom, style: Textes.titleLg.copyWith(color: co.ink))),
              if (c.description.isNotEmpty) Text(c.description, style: context.corps.copyWith(color: co.ink2)),
              Text(c.periode, style: Textes.caption.copyWith(color: co.ink3)),
            ]),
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
              Expanded(child: Chiffre(c.maximum == null ? '${c.inscrits}' : sens('${c.inscrits} / ${c.maximum}'), tr('Inscrits'))),
              Expanded(child: Chiffre('${c.nouveaux}', tr('Nouveaux comptes'))),
            ])),
            Bloc(enfants: [
              Center(child: CodeQr(c.lien, taille: 180)),
              Text(c.code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(color: co.ink)),
              Bouton(tr('Partager le lien'), icone: 'share', genre: Genre.secondaire, action: () async {
                try {
                  await SharePlus.instance.share(ShareParams(text: '${c.nom}\n${c.lien}', subject: c.nom));
                } catch (_) {
                  if (context.mounted) dire(context, tr('Le partage n’a pas abouti.'));
                }
              }),
              Bouton(tr('Image du QR code'), icone: 'image', genre: Genre.secondaire, action: () => partagerQr(context, c.lien, 'Campagne ${c.code}')),
              Bouton(tr('Affiche à imprimer (PDF)'), icone: 'dl', genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Affiche'), fichier: 'Campagne ${c.code}', faire: () async => (octets: await affichePdf(c), avis: ''))))),
              Bouton(tr('Copier le lien'), petit: true, genre: Genre.discret, action: () async {
                await Clipboard.setData(ClipboardData(text: c.lien));
                if (context.mounted) dire(context, tr('Lien copié'));
              }),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Bouton(tr('Modifier'), icone: 'pen', petit: true, genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<int>(builder: (_) => EcranCampagneForm(c: c)))),
              Bouton(c.active ? tr('Mettre en pause') : tr('Reprendre'), icone: c.active ? 'pause' : 'play', petit: true, genre: Genre.secondaire, action: () => _activer(c, !c.active)),
              Bouton(tr('Supprimer'), icone: 'trash', petit: true, genre: Genre.discret, action: () => _supprimer(c)),
            ]),
            if (c.parUniversite.isNotEmpty) ...[
              TitrePartie(tr('Par université')),
              Bloc(enfants: [for (final (nom, n) in c.parUniversite.take(10)) Jauge(libelle: nom == 'Non renseignée' ? tr('Non renseignée') : nom, valeur: '$n', part: c.inscrits == 0 ? 0 : n / c.inscrits)]),
            ],
            TitrePartie(tr('Inscrits')),
            if (c.personnes.isEmpty)
              Text(tr('Personne pour l’instant : présentez le QR code ou partagez le lien.'), style: context.corps.copyWith(color: co.ink2))
            else ...[
              Champ(tr('Rechercher un inscrit'), controle: _q, indice: tr('Nom, e-mail ou université'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montrees = _pas)),
              if (l.isEmpty) Text(tr('Aucun inscrit ne correspond dans cette liste.'), style: context.corps.copyWith(color: co.ink2)),
              for (final p in l.take(_montrees))
                Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
                  Text(texte(p['name']).isEmpty ? texte(p['email']) : texte(p['name']), style: Textes.bodyStrong.copyWith(color: co.ink)),
                  if (texte(p['name']).isNotEmpty && texte(p['email']).isNotEmpty) Text(sens(texte(p['email'])), style: Textes.caption.copyWith(color: co.ink3)),
                  Text([texte(p['university']), texte(p['filiere']), texte(p['niveau'])].where((x) => x.isNotEmpty).map(isole).join(' · '), style: context.corps.copyWith(color: co.ink2)),
                  Text([p['new_account'] == true ? tr('Nouveau compte') : tr('Compte existant'), moment(p['at']), if (texte(p['birth_date']).isNotEmpty) tr('Né(e) le {x}', {'x': jour(lireDate(p['birth_date']))})].join(' · '), style: Textes.caption.copyWith(color: co.ink3)),
                ]),
              if (l.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
              if (c.inscrits > c.personnes.length) Text(tr('Les {n} derniers inscrits sont affichés.', {'n': c.personnes.length}), style: Textes.caption.copyWith(color: co.ink3)),
            ],
          ];
        });
  }
}

/// Créer une campagne, ou modifier [c]. Se ferme avec l'identifiant de la campagne créée.
class EcranCampagneForm extends ConsumerStatefulWidget {
  const EcranCampagneForm({super.key, this.c});
  final Campagne? c;
  @override
  ConsumerState<EcranCampagneForm> createState() => _EcranCampagneFormState();
}

class _EcranCampagneFormState extends ConsumerState<EcranCampagneForm> {
  late final Campagne? _c = widget.c;
  late final _nom = TextEditingController(text: _c?.nom), _description = TextEditingController(text: _c?.description), _max = TextEditingController(text: _c?.maximum?.toString());
  late String _public = _c?.public ?? 'etudiant';
  late DateTime? _debut = _c?.debut, _fin = _c?.fin;
  bool _envoi = false, _tente = false;

  /// Création restée sans réponse : recherchée avant tout nouvel envoi.
  (Set<int>, Json)? _perdue;
  String? _erreur;
  late final String _initial;

  @override
  void initState() {
    super.initState();
    _initial = '${_corps()}';
  }

  @override
  void dispose() {
    _nom.dispose();
    _description.dispose();
    _max.dispose();
    super.dispose();
  }

  Json _corps() => {
        'name': _nom.text.trim(),
        'description': _description.text.trim(),
        if (_c == null) 'audience': _public,
        'starts_at': _debut?.toUtc().toIso8601String(),
        'ends_at': _fin?.toUtc().toIso8601String(),
        'max_signups': int.tryParse(_max.text.trim()),
      };

  Map<String, String> get _fautes => {
        if (_nom.text.trim().isEmpty) 'nom': tr('Donnez un nom à la campagne.'),
        if (_fin != null && !_fin!.isAfter(_debut ?? DateTime.now()) && _fin != _c?.fin) 'fin': _debut == null ? tr('La fin est déjà passée.') : tr('La fin doit être après le début.'),
        if (_debut != null && _fin != null && !_fin!.isAfter(_debut!)) 'fin': tr('La fin doit être après le début.'),
        if (_max.text.trim().isNotEmpty && (int.tryParse(_max.text.trim()) ?? 0) < 1) 'max': tr('Indiquez un nombre entier.'),
      };

  Future<int?> _retrouver(Api api) async {
    final (avant, envoye) = _perdue!;
    return (await lireCampagnes(api)).where((x) => !avant.contains(x.id) && x.nom == envoye['name'] && x.public == envoye['audience']).firstOrNull?.id;
  }

  Future<void> _enregistrer() async {
    setState(() {
      _tente = true;
      _erreur = _fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), corps = _corps(), c = _c;
    setState(() => _envoi = true);
    int? id = c?.id;
    var poste = false;
    try {
      if (c != null) {
        await api.patch('/campagnes/admin/${c.id}/', corps);
      } else {
        if (_perdue != null) id = await _retrouver(api);
        if (id == null) {
          _perdue = ({for (final x in await lireCampagnes(api)) x.id}, corps);
          poste = true;
          id = nombre((await api.post('/campagnes/admin/', corps) as Json)['id']);
        }
      }
    } on ErreurApi catch (e) {
      id = null;
      // Sans réponse à la création : la campagne existe peut-être déjà.
      if (poste && (e.reseau || e.code >= 500)) {
        try {
          id = await _retrouver(api);
        } on ErreurApi {
          // Toujours pas de réponse : la saisie reste en place, et la recherche reprendra au prochain essai.
        }
      } else if (poste) {
        _perdue = null;
      }
      if (id == null) {
        if (mounted) {
          setState(() {
            _envoi = false;
            _erreur = messageErreur(e);
          });
        }
        return;
      }
    }
    k.invalidate(campagnesProvider);
    if (c != null) k.invalidate(campagneGereeProvider(c.id));
    if (!mounted) return;
    dire(context, c == null ? tr('Campagne créée.') : tr('Modifications enregistrées.'));
    Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final f = _tente ? _fautes : const <String, String>{};
    Future<void> quitter() async {
      if ('${_corps()}' != _initial && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Ce que vous avez saisi sera perdu.'), oui: tr('Quitter'), danger: true)) return;
      if (mounted) fermer(this.context);
    }

    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && !_envoi) quitter();
        },
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
                barre: Barre(_c == null ? tr('Nouvelle campagne') : tr('Modifier la campagne'), retour: quitter),
                ecart: 16,
                pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(_c == null ? tr('Créer la campagne') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
                enfants: [
                  if (_c == null) ...[
                    ChoixSegments(libelle: tr('Pour qui ?'), options: publicsCampagne(), valeur: _public, colonnes: 3, change: (v) => setState(() => _public = v)),
                    if (_public == 'etudiant') Alerte(tr('L’étudiant inscrit par une campagne reçoit son matricule aussitôt, sans validation de la Coordination.')),
                  ],
                  Champ(tr('Nom de la campagne'), controle: _nom, max: 120, erreur: f['nom'], capitales: TextCapitalization.sentences, indice: tr('Rentrée 2027, auditoire L1'), change: (_) => setState(() {})),
                  Champ(tr('Description'), controle: _description, facultatif: true, lignes: 2, max: 400, capitales: TextCapitalization.sentences),
                  ChampMoment(tr('Ouverture'), valeur: _debut, facultatif: true, change: (d) => setState(() => _debut = d)),
                  ChampMoment(tr('Fin'), valeur: _fin, facultatif: true, erreur: f['fin'], change: (d) => setState(() => _fin = d)),
                  Champ(tr('Nombre maximal d’inscriptions'), controle: _max, facultatif: true, clavier: TextInputType.number, erreur: f['max'], change: (_) => setState(() {})),
                ])));
  }
}
