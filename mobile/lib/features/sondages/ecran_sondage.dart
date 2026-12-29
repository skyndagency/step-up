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
import '../../design/protection.dart';
import '../../design/theme.dart';
import '../points/points.dart' show pointsProvider, pts;
import 'ecran_sondages.dart' show EtiquettesSondage;
import 'resultats.dart';
import 'sondages.dart';

/// Un sondage : répondre une seule fois à toutes les questions, puis les résultats quand ils sont ouverts.
/// Les réponses ne quittent la mémoire de cet écran que pour l'envoi au serveur.
class EcranSondage extends ConsumerStatefulWidget {
  const EcranSondage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranSondage> createState() => _EcranSondageState();
}

class _EcranSondageState extends ConsumerState<EcranSondage> {
  final _r = Reponses();
  final _textes = <int, TextEditingController>{};
  final _cles = <int, GlobalKey>{};
  String? _erreur, _merci;
  bool _tente = false, _envoi = false;

  /// Un envoi est resté sans réponse : lui seul peut expliquer une participation déjà enregistrée.
  bool _incertain = false;

  @override
  void dispose() {
    for (final t in _textes.values) {
      t.dispose();
    }
    super.dispose();
  }

  TextEditingController _champ(Question q) => _textes[q.id] ??= TextEditingController();

  void _oublier() {
    _r.effacer();
    for (final t in _textes.values) {
      t.clear();
    }
    _tente = false;
  }

  void _changer(void Function() f) => setState(() {
        f();
        _erreur = null;
      });

  Future<void> _envoyer(Sondage s) async {
    if (_envoi) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final manque = s.questions.where((q) => _r.faute(q) != null).firstOrNull;
    setState(() {
      _tente = true;
      _erreur = manque == null ? null : tr('Répondez à toutes les questions.');
      _envoi = manque == null;
    });
    if (manque != null) {
      final x = _cles[manque.id]?.currentContext;
      if (x != null) await Scrollable.ensureVisible(x, alignment: .1, duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250));
      return;
    }
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    try {
      final d = objet(await api.post('/sondages/${s.id}/repondre/', _r.corps(s))), gagnes = nombre(d['points']), attente = nombre(d['points_en_attente']);
      _finir(k, gagnes > 0 ? tr('Merci ! {x} de plus sur votre compte.', {'x': pts(gagnes)}) : attente > 0 ? tr('Merci ! {x} en attente du budget.', {'x': pts(attente)}) : tr('Merci pour vos réponses.'));
    } on ErreurApi catch (e) {
      // Réponse perdue : la liste des participants dit si l'envoi est passé, sans dire ce qui a été répondu.
      var passe = false;
      if (incertain(e)) _incertain = true;
      if (_incertain && (incertain(e) || e.code == 409)) {
        try {
          passe = Sondage(await api.get('/sondages/${s.id}/') as Json).repondu;
        } on ErreurApi {
          // On ne sait pas encore : la personne peut réessayer, le serveur refuse une seconde participation.
        }
      }
      if (passe) return _finir(k, tr('Merci pour vos réponses.'));
      // Clos entre-temps, ou déjà rempli ailleurs : ces réponses ne serviront plus.
      final perdu = e.code == 409 || e.code == 404;
      if (perdu) _relire(k);
      if (!mounted) return;
      setState(() {
        if (perdu) _oublier();
        _erreur = messageErreur(e);
      });
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  void _relire(ProviderContainer k) {
    k.invalidate(sondageProvider(widget.id));
    k.invalidate(sondagesProvider);
  }

  void _finir(ProviderContainer k, String merci) {
    _relire(k);
    k.invalidate(pointsProvider);
    if (!mounted) return;
    setState(() {
      _oublier();
      _erreur = null;
      _merci = merci;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final etat = ref.watch(sondageProvider(widget.id)), lu = etat.value;
    final repond = lu != null && lu.etat == EtatSondage.ouvert && !lu.repondu && _merci == null;
    Future<void> quitter() async {
      if (_envoi) return;
      if (repond && !_r.vide && !await confirmer(context, titre: tr('Quitter sans envoyer ?'), texte: tr('Vos réponses ne sont pas gardées sur le téléphone : il faudra recommencer.'), oui: tr('Quitter'), danger: true)) return;
      if (context.mounted) Navigator.of(context).canPop() ? fermer(context) : context.go(R.sondages);
    }

    return PopScope(
        canPop: !_envoi && (!repond || _r.vide),
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) quitter();
        },
        child: Protege(
            actif: repond,
            child: AbsorbPointer(
                absorbing: _envoi,
                child: EcranCharge<Sondage>(
                    etat: etat,
                    titre: tr('Sondage'),
                    retour: quitter,
                    recharger: () => ref.refresh(sondageProvider(widget.id).future),
                    pied: (s) => [
                          if (repond) ...[
                            if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                            Text(tr('{a} sur {b} · Vous ne répondez qu’une seule fois.', {'a': s.questions.where((q) => _r.faute(q) == null).length, 'b': s.questions.length}), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: context.c.ink3)),
                            Bouton(tr('Envoyer mes réponses'), icone: 'send', action: () => _envoyer(s)),
                          ],
                        ],
                    enfants: (s) => [
                          EnteteSondage(s),
                          if (!repond && _erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                          if (s.repondu || _merci != null) Alerte([_merci ?? tr('Vos réponses sont enregistrées.'), if (!s.resultatsVisibles) tr('Les résultats seront publiés à la clôture.')].join(' '), ton: Ton.ok),
                          if (s.resultatsVisibles)
                            ResultatsSondage(s)
                          else if (repond) ...[
                            Alerte(tr('Vos réponses sont anonymes : STEP-Up sait que vous avez répondu, jamais ce que vous avez répondu.')),
                            for (final (i, q) in s.questions.indexed) _question(s, i, q),
                          ] else if (s.etat == EtatSondage.aVenir)
                            EtatVide(icone: 'clock', titre: tr('Ce sondage n’est pas encore ouvert.'), texte: s.periode),
                        ]))));
  }

  Widget _question(Sondage s, int i, Question q) {
    final c = context.c, faute = _tente ? _r.faute(q) : null, autre = _r.autreChoisi(q);
    return KeyedSubtree(
        key: _cles[q.id] ??= GlobalKey(),
        child: Bloc(ecart: 8, enfants: [
          Text(sens('${i + 1} / ${s.questions.length}'), style: Textes.caption.copyWith(color: c.ink3)),
          TitrePartie(isole(q.enonce), petit: true),
          Text(q.multiple ? tr('Plusieurs réponses possibles') : tr('Une seule réponse'), style: Textes.caption.copyWith(color: c.ink3)),
          for (final x in q.choix) _Option(x.texte, multiple: q.multiple, choisie: _r.choisi(q, x.id), action: () => _changer(() {
                _r.basculer(q, x.id);
                if (!_r.autreChoisi(q)) _textes[q.id]?.clear();
              })),
          if (q.autre) _Option(tr('Autre'), multiple: q.multiple, choisie: autre, action: () => _changer(() {
                _r.basculerAutre(q);
                _textes[q.id]?.clear();
              })),
          if (autre) Champ(tr('Votre réponse'), controle: _champ(q), max: 300, lignes: 2, erreur: faute, focusInitial: true, capitales: TextCapitalization.sentences, aide: tr('N’écrivez pas votre nom : la Coordination lit ce texte sans savoir de qui il vient.'), change: (t) => _changer(() => _r.ecrire(q, t))),
          if (faute != null && !autre) Alerte(faute, ton: Ton.erreur),
        ]));
  }
}

/// Titre, présentation, public et dates d'un sondage.
class EnteteSondage extends StatelessWidget {
  const EnteteSondage(this.s, {super.key, this.auConseil = false});
  final Sondage s;
  final bool auConseil;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        EtiquettesSondage(s, auConseil: auConseil),
        TitreEcran(isole(s.titre), texte: s.description.isEmpty ? null : s.description),
        Text([isole(tr(s.public)), if (s.periode.isNotEmpty) s.periode].join(' · '), style: Textes.caption.copyWith(color: context.c.ink3)),
      ]);
}

/// Une réponse à cocher : ronde pour un choix unique, carrée pour plusieurs.
class _Option extends StatelessWidget {
  const _Option(this.libelle, {required this.multiple, required this.choisie, required this.action});
  final String libelle;
  final bool multiple, choisie;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: true,
        checked: choisie,
        inMutuallyExclusiveGroup: multiple ? null : true,
        child: Material(
            color: choisie ? c.wash : c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: choisie ? c.brandIndigo : c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(spacing: 12, children: [
                          Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: choisie ? c.brandIndigo : null, borderRadius: BorderRadius.circular(multiple ? 3 : 11), border: Border.all(color: choisie ? c.brandIndigo : c.lineControl, width: 1.5)),
                              child: choisie ? Icone('check', taille: 16, couleur: c.onBrand) : null),
                          Expanded(child: Text(libelle, style: Textes.bodyStrong.copyWith(color: c.ink))),
                        ]))))));
  }
}
