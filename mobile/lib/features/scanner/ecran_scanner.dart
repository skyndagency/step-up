import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../coordination/activites_gestion.dart';
import 'appareil.dart';
import 'sans_reseau.dart';
import 'scanner.dart';

/// Ouvre le contrôle des entrées d'une activité.
Future<void> scannerActivite(BuildContext context, int id) async {
  final k = ProviderScope.containerOf(context, listen: false);
  await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => EcranControle(id)));
  // Les compteurs d'entrées ont changé.
  actualiserGestion(k, id);
}

/// Choix de l'activité à contrôler. [onglet] : dans l'espace Coordination, sans flèche de retour.
class EcranScanner extends ConsumerWidget {
  const EcranScanner({super.key, this.onglet = false});
  final bool onglet;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final local = ref.watch(entreesLocalesProvider);
    ref.watch(preparationProvider);
    return EcranCharge<List<Entree>>(
        etat: ref.watch(entreesProvider),
        titre: tr('Scanner les entrées'),
        ecart: 12,
        retour: onglet ? null : () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(entreesProvider.future),
        enfants: (l) => [
              ..._suivi(context, ref, local, l),
              if (l.isEmpty)
                EtatVide(icone: 'scan', titre: tr('Aucune activité à contrôler'), texte: tr('La Coordination vous donne l’accès au scanner depuis la fiche de l’activité.'))
              else
                Text(tr('Choisissez l’activité, puis présentez le QR code du billet ou de la carte de membre devant l’appareil photo.'), style: context.corps.copyWith(color: context.c.ink2)),
              for (final e in l)
                Rangee(
                    icone: 'scan',
                    titre: e.titre,
                    detail: [quand(e.debut), if (e.lieu.isNotEmpty) isole(e.lieu), tr('{n} entrés sur {t}', {'n': e.entres, 't': e.inscrits}), if (local.pretes[e.id] case final le?) tr('Prêt sans réseau : liste de {h}', {'h': _dateListe(le)})].join(' · '),
                    action: () => scannerActivite(context, e.id)),
            ]);
  }

  /// Entrées à envoyer, refusées par le serveur, ou acceptées ici alors que le billet avait servi ailleurs.
  List<Widget> _suivi(BuildContext context, WidgetRef ref, EtatEntrees local, List<Entree> l) {
    final n = ref.read(entreesLocalesProvider.notifier), refusees = local.attente.where((e) => e.erreur.isNotEmpty).toList(), reste = local.attente.length - refusees.length;
    String activite(Object? id) => isole(l.where((e) => e.id == id).firstOrNull?.titre ?? tr('Activité'));
    return [
      if (reste > 0) Alerte(tr('{n} entrée(s) faites sans réseau, à envoyer. L’envoi part tout seul au retour de la connexion.', {'n': reste}), ton: Ton.attente),
      if (refusees.isNotEmpty)
        Bloc(enfants: [
          Alerte('${tr('{n} entrée(s) refusée(s) par le serveur.', {'n': refusees.length})}\n${tr(refusees.first.erreur)}', ton: Ton.erreur),
          Bouton(tr('Envoyer de nouveau'), genre: Genre.secondaire, petit: true, action: n.relancer),
          Bouton(tr('Effacer ces entrées'), genre: Genre.discret, petit: true, action: n.oublierRefusees),
        ]),
      if (local.soucis.isNotEmpty)
        Bloc(enfants: [
          Semantics(header: true, child: Text(tr('À vérifier : {n}', {'n': local.soucis.length}), style: Textes.bodyStrong.copyWith(color: context.c.ink))),
          Text(tr('Ces personnes ont été acceptées sans réseau, mais le serveur ne le confirme pas.'), style: context.corps.copyWith(color: context.c.ink2)),
          for (final s in local.soucis)
            Text([
              '${isole(texte(s['name']).isEmpty ? tr('Billet inconnu') : texte(s['name']))} · ${activite(s['activite'])}',
              switch (s['result']) {
                'double' => tr('Billet déjà utilisé ailleurs : {x}.', {'x': moment(s['at'])}),
                'cancelled' => tr('Participation annulée par la Coordination.'),
                _ => tr('Billet introuvable sur le serveur.'),
              },
            ].join('\n'), style: context.corps.copyWith(color: context.c.ink)),
          Bouton(tr('J’ai vu'), genre: Genre.secondaire, petit: true, action: n.soucisLus),
        ]),
    ];
  }
}

/// « 14:05 », ou la date en plus si la liste n'est pas du jour.
String _dateListe(DateTime d) => DateUtils.isSameDay(d, DateTime.now()) ? sens(heure(d)) : '${jour(d)} ${sens(heure(d))}';

/// Rangée d'accueil d'un étudiant chargé de l'entrée d'une activité. Rien pour les autres.
/// Cette personne contrôle-t-elle des entrées, ou lui en reste-t-il à vérifier ?
bool controleDesEntrees(WidgetRef ref) =>
    (ref.watch(entreesProvider).value ?? const []).isNotEmpty || ref.watch(entreesLocalesProvider.select((e) => e.attente.isNotEmpty || e.soucis.isNotEmpty));

class RangeeScanner extends ConsumerWidget {
  const RangeeScanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(entreesProvider).value ?? const [];
    ref.watch(preparationProvider);
    // Accès retiré ou activité annulée : ce qui reste à voir ou à envoyer doit rester accessible.
    if (!controleDesEntrees(ref)) return const SizedBox.shrink();
    return Rangee(icone: 'scan', titre: tr('Scanner les entrées'), detail: l.isEmpty ? tr('Entrées à vérifier') : l.length == 1 ? l.first.titre : tr('Activités confiées : {n}', {'n': l.length}), action: () => context.push(R.scanner));
  }
}

/// Contrôle des entrées : appareil photo, saisie à la main, puis résultat en plein écran.
class EcranControle extends ConsumerStatefulWidget {
  const EcranControle(this.id, {super.key});
  final int id;
  @override
  ConsumerState<EcranControle> createState() => _EcranControleState();
}

class _EcranControleState extends ConsumerState<EcranControle> {
  final _filtre = Filtre();
  Controle? _r;
  bool _envoi = false, _saisie = false;
  int? _entres, _inscrits;
  String? _panne;

  /// Codes dont la réponse s'est perdue : s'ils reviennent « déjà entré », c'est sans doute notre propre essai.
  final _perdus = <String, DateTime>{};

  /// Après une panne, le code encore devant l'appareil n'est renvoyé qu'après une courte attente.
  DateTime _reprise = DateTime(0);
  bool _repris = false;
  Timer? _suite, _veille;

  /// Attente du serveur avant de se fier à la liste du téléphone : la file ne doit pas s'arrêter.
  static const _patience = Duration(seconds: 6);
  EntreesLocales get _locales => ref.read(entreesLocalesProvider.notifier);

  @override
  void initState() {
    super.initState();
    garderAllume(true);
    Future(_rafraichir);
    _veille = Timer.periodic(const Duration(seconds: 30), (_) => _rafraichir());
  }

  /// Liste gardée récente, entrées envoyées, retour du réseau guetté.
  void _rafraichir() {
    if (!mounted) return;
    if (ref.read(reseauProvider).coupe) {
      _locales.listeDe(widget.id);
      ref.read(reseauProvider.notifier).verifier();
      return;
    }
    if (_locales.vieille(widget.id)) _locales.charger(widget.id);
    if (ref.read(entreesLocalesProvider).attente.isNotEmpty) _locales.partir();
  }

  @override
  void dispose() {
    _suite?.cancel();
    _veille?.cancel();
    garderAllume(false);
    super.dispose();
  }

  void _lu(String code) {
    final t = DateTime.now();
    if (_envoi || _r != null || _saisie) return _filtre.prolonger(code, t);
    if (t.isBefore(_reprise) || !_filtre.prendre(code, t)) return;
    _controler(code);
  }

  Future<void> _controler(String code) async {
    final depart = DateTime.now();
    setState(() {
      _envoi = true;
      _panne = null;
    });
    try {
      final r = await _reponse(code, depart);
      if (!mounted) return;
      // Entrée plus ancienne que notre essai : le billet avait vraiment déjà servi. Deux minutes d'écart sont admises entre les horloges.
      final essai = r.local && (r.issue == Issue.inconnue || r.issue == Issue.refusee) ? _perdus[code] : _perdus.remove(code), entree = r.quand;
      _repris = r.issue == Issue.dejaEntre && essai != null && entree != null && entree.isAfter(essai.subtract(const Duration(minutes: 2)));
      switch (r.issue) {
        case Issue.acceptee:
          HapticFeedback.mediumImpact().ignore();
          // Une entrée acceptée laisse la place à la personne suivante sans rien toucher.
          _suite = Timer(const Duration(seconds: 3), _suivant);
        case _:
          HapticFeedback.vibrate().ignore();
          SystemSound.play(SystemSoundType.alert).ignore();
      }
      setState(() {
        _r = r;
        _entres = r.entres ?? _entres;
        _inscrits = r.inscrits ?? _inscrits;
      });
    } on ErreurApi catch (e) {
      if (!mounted) return;
      if (e.reseau || e.code >= 500) _perdus.putIfAbsent(code, () => depart);
      _filtre.oublier();
      _reprise = DateTime.now().add(const Duration(seconds: 3));
      HapticFeedback.vibrate().ignore();
      setState(() => _panne = e.reseau ? tr('Pas de réponse du serveur. Vérifiez la connexion, puis présentez de nouveau le code.') : messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  /// Le serveur d'abord. Sans lui, la liste gardée décide, et l'entrée est envoyée plus tard.
  Future<Controle> _reponse(String code, DateTime depart) async {
    final api = ref.read(apiProvider), locales = _locales, liste = await locales.listeDe(widget.id);
    if (!mounted) throw const ErreurApi('Session terminée.', code: 401);
    if (locales.dejaEntre(widget.id, code) case final r?) return r;
    if (liste != null && api.coupe) {
      ref.read(reseauProvider.notifier).verifier();
      return await locales.controler(widget.id, code) ?? (throw const ErreurApi('Session terminée.', code: 401));
    }
    try {
      final envoi = api.post('/paiements/scan/', {'activity': widget.id, 'code': code});
      final r = Controle(await (liste == null ? envoi : envoi.timeout(_patience)) as Json);
      locales.marquer(widget.id, code, r);
      return r;
    } on TimeoutException {
      _perdus.putIfAbsent(code, () => depart);
    } on ErreurApi catch (e) {
      if (liste == null || !e.reseau && e.code < 500) rethrow;
      _perdus.putIfAbsent(code, () => depart);
    }
    // Accès retiré ou session finie pendant l'attente : la liste a disparu.
    return await locales.controler(widget.id, code, perdue: true) ?? (throw const ErreurApi('Serveur injoignable : vérifiez votre connexion, puis réessayez.'));
  }

  void _suivant() {
    _suite?.cancel();
    if (mounted) setState(() => _r = null);
  }

  Future<void> _saisir() async {
    setState(() => _saisie = true);
    final code = await showModalBottomSheet<String>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _Saisie());
    if (!mounted) return;
    setState(() => _saisie = false);
    if (code != null) await _controler(code);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final e = ref.watch(entreesProvider).value?.where((x) => x.id == widget.id).firstOrNull;
    final entres = _entres ?? e?.entres, inscrits = _inscrits ?? e?.inscrits, r = _r, local = ref.watch(entreesLocalesProvider), coupe = ref.watch(reseauProvider).coupe;
    final attente = local.attente.where((x) => x.activite == widget.id).length, liste = local.pretes[widget.id];
    return PopScope(
        canPop: r == null && !_envoi,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && r != null) _suivant();
        },
        child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(fit: StackFit.expand, children: [
              ExcludeSemantics(
                  excluding: r != null,
                  child: SafeArea(
                      child: Column(children: [
                    Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
                        child: Row(children: [
                          BoutonIcone('back', libelle: tr('Retour'), couleur: Colors.white, action: () => Navigator.maybePop(context)),
                          Expanded(child: Text(e?.titre ?? tr('Contrôle des entrées'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Textes.bodyStrong.copyWith(color: Colors.white))),
                          const SizedBox(width: 12),
                          if (entres != null && inscrits != null)
                            Semantics(
                                label: tr('{n} entrés sur {t}', {'n': entres, 't': inscrits}),
                                excludeSemantics: true,
                                child: Text(sens('$entres / $inscrits'), style: Textes.titleLg.copyWith(color: Colors.white))),
                        ])),
                    Expanded(child: ClipRect(child: ref.watch(appareilProvider)(_lu))),
                    if (_envoi) const LinearProgressIndicator(minHeight: 3) else const SizedBox(height: 3),
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                          if (_panne != null) Alerte(_panne!, ton: Ton.erreur) else Text(_envoi ? tr('Vérification…') : tr('Placez le QR code du billet ou de la carte dans le cadre.'), textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: Colors.white)),
                          if (coupe || attente > 0)
                            Text(
                                [
                                  if (coupe) liste == null ? tr('Sans réseau, et la liste des billets n’a pas été chargée : le contrôle est impossible.') : tr('Sans réseau : contrôle avec la liste de {h}', {'h': _dateListe(liste)}),
                                  if (!coupe) tr('{n} entrée(s) à envoyer', {'n': attente}),
                                ].join(' · '),
                                textAlign: TextAlign.center,
                                style: Textes.label.copyWith(color: const Color(0xffffc83d))),
                          Bouton(tr('Saisir le code à la main'), genre: Genre.secondaire, action: _envoi ? null : _saisir),
                        ])),
                  ]))),
              if (r != null) _Resultat(r, repris: _repris, suivant: _suivant),
            ])));
  }
}

class _Resultat extends ConsumerWidget {
  const _Resultat(this.r, {required this.repris, required this.suivant});
  final Controle r;
  final bool repris;
  final VoidCallback suivant;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Couleurs fixes, de jour comme de nuit : le résultat se lit à distance. Icône et mot disent la même chose que la couleur.
    final (fond, encre, icone, titre) = switch (r.issue) {
      Issue.acceptee => (const Color(0xff0b6b3a), Colors.white, 'check', tr('Entrée acceptée')),
      Issue.dejaEntre => (const Color(0xffffc83d), Couleurs.clair.ink, 'clock', tr('Déjà entré')),
      Issue.inconnue => (const Color(0xffffc83d), Couleurs.clair.ink, 'search', tr('Billet introuvable')),
      Issue.refusee => (const Color(0xffb3172b), Colors.white, 'x', tr('Entrée refusée')),
    };
    final h = r.quand, qui = [r.universite, if (r.promotion.isNotEmpty) tr(ref.watch(referenceProvider).value?.nomPromotion(r.promotion) ?? r.promotion)].where((x) => x.isNotEmpty).join(' · ');
    return Semantics(
        liveRegion: true,
        button: true,
        child: Material(
            color: fond,
            child: InkWell(
                onTap: suivant,
                child: SafeArea(
                    child: Center(
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                              Container(width: 112, height: 112, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: encre, width: 4)), child: Icone(icone, taille: 64, couleur: encre)),
                              Text(titre, textAlign: TextAlign.center, style: Textes.display.copyWith(color: encre, fontWeight: FontWeight.w500)),
                              if (r.nom.isNotEmpty) Text(r.nom, textAlign: TextAlign.center, style: Textes.titleLg.copyWith(color: encre)),
                              if (qui.isNotEmpty) Text(qui, textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: encre)),
                              if (r.issue == Issue.inconnue) Text(tr('Ce code n’est pas dans la liste du téléphone ({h}). Le billet a pu être pris depuis : vérifiez dès que le réseau revient.', {'h': r.liste == null ? '' : _dateListe(r.liste!)}), textAlign: TextAlign.center, style: Textes.subtitle.copyWith(color: encre)),
                              if (r.local && r.issue == Issue.acceptee) Text(tr('Contrôlé sans réseau. L’entrée sera envoyée au retour de la connexion.'), textAlign: TextAlign.center, style: Textes.label.copyWith(color: encre)),
                              if (r.issue == Issue.refusee) Text(r.raisonLue, textAlign: TextAlign.center, style: Textes.subtitle.copyWith(color: encre)),
                              if (r.issue == Issue.dejaEntre && h != null)
                                Text(repris ? tr('Entrée enregistrée à {h} : c’est sans doute votre essai précédent, resté sans réponse.', {'h': sens(heure(h))}) : tr('Ce billet a déjà servi à {h}, le {d}.', {'h': sens(heure(h)), 'd': jour(h)}), textAlign: TextAlign.center, style: Textes.subtitle.copyWith(color: encre)),
                              const SizedBox(height: 12),
                              Text(tr('Touchez l’écran pour continuer'), textAlign: TextAlign.center, style: Textes.label.copyWith(color: encre)),
                            ])))))));
  }
}

class _Saisie extends StatefulWidget {
  const _Saisie();
  @override
  State<_Saisie> createState() => _SaisieState();
}

class _SaisieState extends State<_Saisie> {
  final _t = TextEditingController();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _t.text.trim();
    void valider() {
      if (code.isNotEmpty) Navigator.pop(context, code.toUpperCase());
    }

    return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  Semantics(header: true, child: Text(tr('Saisir le code'), style: Textes.title.copyWith(color: context.c.ink))),
                  Champ(tr('Code du billet ou matricule'), controle: _t, focusInitial: true, capitales: TextCapitalization.characters, clavier: TextInputType.visiblePassword, indice: 'K-…', action: TextInputAction.done, valider: valider, change: (_) => setState(() {})),
                  Bouton(tr('Vérifier'), action: code.isEmpty ? null : valider),
                  Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(context)),
                ]))));
  }
}
