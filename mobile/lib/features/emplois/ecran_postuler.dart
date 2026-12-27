import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/coffre.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../cohorte/cohorte.dart' show longueur;
import '../cv/cv.dart';
import '../stage/stage.dart';
import 'emplois.dart';

const lettreMin = 100, lettreMax = 6000;

/// Lettre de motivation et envoi d'une candidature, ou réponse à un complément demandé par la Coordination.
/// La lettre en cours est gardée, chiffrée, sur ce téléphone jusqu'à son envoi.
class EcranPostuler extends ConsumerStatefulWidget {
  const EcranPostuler(this.offre, {super.key, this.complement});
  final Offre offre;
  final Candidature? complement;
  @override
  ConsumerState<EcranPostuler> createState() => _EcranPostulerState();
}

class _EcranPostulerState extends ConsumerState<EcranPostuler> {
  late final _lettre = TextEditingController(text: widget.complement?.lettre ?? '');
  late final Coffre _coffre = ref.read(coffreProvider);
  late final Api _api = ref.read(apiProvider);
  late final int _session = _api.session;
  late final String _cle = 'lettre_${ref.read(moiProvider)?.id}_${widget.offre.id}${widget.complement == null ? '' : '_c'}';
  late final AppLifecycleListener _vie;
  Timer? _minuterie;
  bool _accord = false, _envoyee = false, _modifiee = false;
  String? _erreurLettre, _erreur;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onHide: _garder);
    _coffre.lireSecours(_cle).then((s) {
      if (mounted && !_modifiee && s != null && s.isNotEmpty) setState(() => _lettre.text = s);
    });
  }

  @override
  void dispose() {
    _garder();
    _minuterie?.cancel();
    _vie.dispose();
    _lettre.dispose();
    super.dispose();
  }

  /// Après une déconnexion, plus rien n'est écrit : le coffre vient d'être vidé.
  void _garder() {
    _minuterie?.cancel();
    if (!_modifiee || _envoyee || _api.session != _session) return;
    _coffre.ecrireSecours(_cle, _lettre.text.trim().isEmpty ? null : _lettre.text);
  }

  void _change(String _) {
    _modifiee = true;
    _minuterie?.cancel();
    _minuterie = Timer(const Duration(milliseconds: 800), _garder);
    setState(() => _erreurLettre = _erreur = null);
  }

  Future<void> _envoyer(CodeStage? code) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final fix = widget.complement, lettre = _lettre.text.trim();
    if (longueur(lettre) < lettreMin) return setState(() => _erreurLettre = tr('Votre lettre doit contenir au moins 100 caractères.'));
    if (fix == null && !_accord) return setState(() => _erreur = tr('Cochez l’autorisation de transmission.'));
    setState(() => _erreur = null);
    final boite = ProviderScope.containerOf(context, listen: false);
    try {
      if (fix != null) {
        await _api.post('/jobs/candidatures/${fix.srv}/', {'action': 'resubmit', 'letter': lettre});
      } else {
        await _api.post('/jobs/candidatures/', {'offer': widget.offre.id, 'letter': lettre, 'code': code?.code ?? ''});
      }
    } on ErreurApi catch (e) {
      // Réponse perdue en route, maintenant ou à l'essai précédent (« déjà postulé ») : la candidature est peut-être déjà enregistrée.
      if (!await _dejaRecue(lettre)) {
        boite.invalidate(emploisProvider);
        if (mounted) setState(() => _erreur = messageErreur(e));
        return;
      }
    }
    _envoyee = true;
    _minuterie?.cancel();
    await _coffre.ecrireSecours(_cle, null);
    boite.invalidate(emploisProvider);
    if (code != null) boite.invalidate(stageProvider);
    if (!mounted) return;
    dire(context, fix != null ? tr('Complément envoyé à la Coordination') : code != null ? tr('Code accepté : candidature transmise à l’entreprise') : tr('Candidature envoyée : la Coordination la vérifie'));
    Navigator.pop(context);
  }

  Future<bool> _dejaRecue(String lettre) async {
    try {
      final e = Emplois(await _api.get('/jobs/sync/') as Json), a = e.pour(widget.offre.id);
      return a != null && a.lettre == lettre && (widget.complement == null || !a.aCompleter);
    } on ErreurApi {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, o = widget.offre, fix = widget.complement, n = longueur(_lettre.text), cv = ref.watch(cvProvider);
    final acad = fix == null && o.stageAcademique;
    final choix = acad ? codePour(o, ref.watch(stageProvider).value?.codes ?? const [], ref.watch(emploisProvider).value?.candidatures ?? const []) : null, code = choix?.code;
    final pret = cv.hasValue && cvPret(cv.requireValue);
    return Ecran(
      ecart: 20,
      barre: Barre(fix == null ? tr('Postuler') : tr('Compléter ma candidature'), retour: () => Navigator.pop(context)),
      pied: [
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        Bouton(fix == null ? tr('Envoyer ma candidature') : tr('Renvoyer à la Coordination'), icone: 'send', action: acad && code == null ? null : () => _envoyer(code)),
      ],
      enfants: [
        Bloc(enfants: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            Text(o.titre, style: Textes.subtitle.copyWith(color: c.ink)),
            Text([o.entreprise, o.nomContrat, if (o.ville.isNotEmpty) o.ville].join(' · '), style: context.corps.copyWith(color: c.ink2)),
          ]),
        ]),
        if (fix != null && fix.motif.isNotEmpty) Alerte(tr('La Coordination vous demande un complément : {x}', {'x': fix.motif}), ton: Ton.attente, icone: 'pen'),
        Champ(tr('Lettre de motivation'),
            controle: _lettre,
            lignes: 8,
            // Une lettre plus longue écrite sur le site n'est pas coupée.
            max: math.max(lettreMax, fix?.lettre.length ?? 0),
            capitales: TextCapitalization.sentences,
            indice: tr('Votre motivation et vos atouts pour ce poste.'),
            erreur: _erreurLettre,
            aide: n < lettreMin ? tr('{n} sur {t} caractères minimum', {'n': n, 't': lettreMin}) : tr('{n} caractères', {'n': n}),
            change: _change),
        Rangee(
            icone: 'cv',
            titre: tr('Votre CV STEP-Up sera joint'),
            detail: cv.isLoading && !cv.hasValue
                ? tr('Chargement…')
                : !cv.hasValue
                    ? tr('Vérifiez qu’il est à jour avant l’envoi.')
                    : pret
                        ? tr('Sa version la plus récente est toujours transmise.')
                        : tr('CV incomplet : la Coordination risque de demander un complément.'),
            action: () => context.push(R.cv).then((_) => mounted ? ref.invalidate(cvProvider) : null)),
        if (acad)
          if (code != null)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
              Recu([(tr('Code de stage'), code.code)], mono: {tr('Code de stage')}),
              Text(tr('Votre code est joint automatiquement. Il vaut lettre de stage : la candidature part directement à l’entreprise.'), style: Textes.caption.copyWith(color: c.ink3)),
            ])
          else
            Alerte(choix!.raison, ton: Ton.attente, icone: 'key'),
        if (fix == null)
          Coche(acad ? tr('J’accepte que ma candidature, mon CV et mon code de stage soient transmis à l’entreprise.') : tr('J’accepte que la Coordination STEP-Up vérifie ma candidature et la transmette à l’entreprise avec mon CV.'),
              valeur: _accord, change: (v) => setState(() {
                    _accord = v;
                    _erreur = null;
                  })),
      ],
    );
  }
}
