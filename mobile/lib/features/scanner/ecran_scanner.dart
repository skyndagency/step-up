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
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../coordination/activites_gestion.dart';
import 'appareil.dart';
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
    return EcranCharge<List<Entree>>(
        etat: ref.watch(entreesProvider),
        titre: tr('Scanner les entrées'),
        ecart: 12,
        retour: onglet ? null : () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(entreesProvider.future),
        enfants: (l) => [
              if (l.isEmpty)
                EtatVide(icone: 'scan', titre: tr('Aucune activité à contrôler'), texte: tr('La Coordination vous donne l’accès au scanner depuis la fiche de l’activité.'))
              else
                Text(tr('Choisissez l’activité, puis présentez le QR code du billet ou de la carte de membre devant l’appareil photo.'), style: context.corps.copyWith(color: context.c.ink2)),
              for (final e in l)
                Rangee(
                    icone: 'scan',
                    titre: e.titre,
                    detail: [quand(e.debut), if (e.lieu.isNotEmpty) isole(e.lieu), tr('{n} entrés sur {t}', {'n': e.entres, 't': e.inscrits})].join(' · '),
                    action: () => scannerActivite(context, e.id)),
            ]);
  }
}

/// Rangée d'accueil d'un étudiant chargé de l'entrée d'une activité. Rien pour les autres.
class RangeeScanner extends ConsumerWidget {
  const RangeeScanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(entreesProvider).value ?? const [];
    if (l.isEmpty) return const SizedBox.shrink();
    return Rangee(icone: 'scan', titre: tr('Scanner les entrées'), detail: l.length == 1 ? l.first.titre : tr('Activités confiées : {n}', {'n': l.length}), action: () => context.push(R.scanner));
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
  Timer? _suite;

  @override
  void initState() {
    super.initState();
    garderAllume(true);
  }

  @override
  void dispose() {
    _suite?.cancel();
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
      final r = Controle(await ref.read(apiProvider).post('/paiements/scan/', {'activity': widget.id, 'code': code}) as Json);
      if (!mounted) return;
      // Entrée plus ancienne que notre essai : le billet avait vraiment déjà servi. Deux minutes d'écart sont admises entre les horloges.
      final essai = _perdus.remove(code), entree = r.quand;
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
    final entres = _entres ?? e?.entres, inscrits = _inscrits ?? e?.inscrits, r = _r;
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
