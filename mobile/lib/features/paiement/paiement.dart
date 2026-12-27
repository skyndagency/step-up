import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../activites/activites.dart';
import '../carte/carte_face.dart';

/// Ce qui est à payer : `GET /paiements/a/{code}/` (backend/paiements/views.py, activity_public).
class APayer {
  APayer(Json d)
      : code = '${d['code']}',
        titre = '${d['title'] ?? ''}',
        prix = '${d['price'] ?? '0'}',
        devise = '${d['currency'] ?? 'CDF'}',
        carte = d['kind'] == 'carte',
        ouvert = d['state'] == 'open',
        complet = d['remaining'] == 0,
        gratuit = d['free'] == true,
        modeTest = d['test_mode'] == true,
        moyens = [for (final m in (d['methods'] as Map? ?? const {}).keys) if (m == 'mobile_money' || m == 'virement') '$m'],
        operateurs = (d['operators'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        regle = (d['mine'] as Map?)?['ticket'] != null,
        dernier = switch ((d['mine'] as Map?)?['last_payment']) { final Json p => Paiement.fromJson(p), _ => null };
  final String code, titre, prix, devise;
  final bool carte, ouvert, complet, gratuit, modeTest;

  /// Vrai si le serveur a délivré le ticket : c'est payé.
  final bool regle;
  final List<String> moyens;
  final Map<String, String> operateurs;
  final Paiement? dernier;
}

enum EtapePaiement { chargement, panne, ferme, moyen, mobile, attente, confirme, refuse }

class EtatPaiement {
  const EtatPaiement({this.etape = EtapePaiement.chargement, this.objet, this.moyen = '', this.operateur = '', this.paiement, this.envoi = false, this.horsLigne = false, this.erreur, this.sansOperateur = false, this.numeroIncomplet = false});
  final EtapePaiement etape;
  final APayer? objet;
  final String moyen, operateur;

  /// Dernier paiement connu, tel que renvoyé par le serveur.
  final Paiement? paiement;

  /// Un envoi est en cours : aucun autre ne part.
  final bool envoi;

  /// La dernière vérification n'a pas abouti ; la suivante est déjà prévue.
  final bool horsLigne;

  /// Message en français, passé à `tr` par l'écran. Effacé à chaque changement, comme les erreurs du formulaire.
  final String? erreur;
  final bool sansOperateur, numeroIncomplet;

  /// Un paiement est encore en attente alors qu'on en prépare un autre : le serveur annulera le premier.
  bool get remplace => paiement?.statut == 'pending' && (etape == EtapePaiement.moyen || etape == EtapePaiement.mobile);
  bool get simulation => etape == EtapePaiement.attente && objet!.modeTest && paiement!.modeTest;

  EtatPaiement avec({EtapePaiement? etape, APayer? objet, String? moyen, String? operateur, Paiement? paiement, bool? envoi, bool? horsLigne, String? erreur, bool sansOperateur = false, bool numeroIncomplet = false}) => EtatPaiement(
      etape: etape ?? this.etape, objet: objet ?? this.objet, moyen: moyen ?? this.moyen, operateur: operateur ?? this.operateur, paiement: paiement ?? this.paiement, envoi: envoi ?? this.envoi, horsLigne: horsLigne ?? this.horsLigne, erreur: erreur, sansOperateur: sansOperateur, numeroIncomplet: numeroIncomplet);
}

/// Paiement d'une activité (la carte de membre), de l'ouverture à la réponse. Seul le serveur confirme.
class PaiementNotifier extends Notifier<EtatPaiement> {
  PaiementNotifier(this.code);
  final String code;

  static const _pas = Duration(seconds: 3), _maximum = Duration(seconds: 30);
  Timer? _minuteur;
  bool _premierPlan = true, _verification = false;
  Duration _delai = _pas;

  /// Le dernier envoi est resté sans réponse : le serveur l'a peut-être reçu.
  bool _incertain = false;

  Api get _api => ref.read(apiProvider);

  @override
  EtatPaiement build() {
    final vie = AppLifecycleListener(onHide: suspendre, onResume: reprendre);
    ref.onDispose(() {
      vie.dispose();
      _minuteur?.cancel();
    });
    Future.microtask(charger);
    return const EtatPaiement();
  }

  static String _texte(Object e) => e is ErreurApi ? e.message : 'La demande n’a pas abouti.';

  Future<APayer> _lireObjet() async => APayer(await _api.get('/paiements/a/${Uri.encodeComponent(code)}/') as Json);

  Future<void> charger() async {
    if (!ref.mounted) return;
    state = state.avec(etape: EtapePaiement.chargement);
    try {
      final o = await _lireObjet();
      if (ref.mounted) _situer(o);
    } catch (e) {
      if (ref.mounted) state = state.avec(etape: EtapePaiement.panne, erreur: _texte(e));
    }
  }

  /// Place l'écran d'après le serveur : déjà payé, paiement en attente à reprendre, fermé, ou choix du moyen.
  void _situer(APayer o) {
    final d = o.dernier, voulu = d?.statut == 'pending' ? d!.moyen : state.moyen;
    final moyen = o.moyens.contains(voulu) ? voulu : o.moyens.firstOrNull ?? '';
    EtatPaiement e(EtapePaiement x, [Paiement? p]) => EtatPaiement(etape: x, objet: o, moyen: moyen, operateur: state.operateur, paiement: p);
    if (o.regle) {
      state = e(EtapePaiement.confirme, d?.statut == 'confirmed' ? d : null);
      _regle();
    } else if (d?.statut == 'pending') {
      state = e(EtapePaiement.attente, d);
      // Complète les instructions (lignes du virement, mode test), absentes du récapitulatif.
      _delai = _pas;
      _verifier();
    } else {
      state = e(!o.ouvert || o.complet || o.gratuit || o.moyens.isEmpty ? EtapePaiement.ferme : EtapePaiement.moyen);
    }
  }

  void choisirMoyen(String m) => state = state.avec(moyen: m);
  void choisirOperateur(String o) => state = state.avec(operateur: o);

  /// Du choix du moyen vers le formulaire Mobile Money, ou directement vers les lignes du virement.
  Future<void> continuer() async => state.moyen == 'virement' ? _envoyer({'method': 'virement'}) : state = state.avec(etape: EtapePaiement.mobile);

  /// Retour au formulaire (rien reçu, refus) ou au choix du moyen.
  void revenir({bool auMoyen = false}) {
    if (state.envoi) return;
    _minuteur?.cancel();
    state = state.avec(etape: auMoyen || state.moyen == 'virement' ? EtapePaiement.moyen : EtapePaiement.mobile, horsLigne: false);
  }

  Future<void> payer(String numero) async {
    final n = chiffresCd(numero), op = state.objet!.operateurs.containsKey(state.operateur);
    if (!op || n.length != 9) {
      state = state.avec(sansOperateur: !op, numeroIncomplet: n.length != 9);
      return;
    }
    await _envoyer({'method': 'mobile_money', 'operator': state.operateur, 'phone': '+243$n'});
  }

  Future<void> _envoyer(Json corps) async {
    if (state.envoi) return;
    state = state.avec(envoi: true);
    try {
      if (_incertain) {
        // L'envoi précédent a peut-être abouti : on le retrouve au lieu d'en créer un second.
        final o = await _lireObjet();
        if (!ref.mounted) return;
        _incertain = false;
        if (o.regle || o.dernier?.statut == 'pending' && o.dernier!.reference != state.paiement?.reference) return _situer(o);
      }
      final p = Paiement.fromJson(await _api.post('/paiements/a/${Uri.encodeComponent(code)}/pay/', corps) as Json);
      if (!ref.mounted) return;
      _delai = _pas;
      _recevoir(p);
    } catch (e) {
      if (!ref.mounted) return;
      final http = e is ErreurApi ? e.code : 0;
      if (http == 0 || http >= 500) _incertain = true;
      state = state.avec(envoi: false, erreur: _texte(e));
      // Conflit : déjà payé entre-temps, ou paiements fermés. Le serveur dit où on en est.
      if (http == 409) await _relire();
    }
  }

  Future<void> _relire() async {
    try {
      final o = await _lireObjet();
      if (ref.mounted && (o.regle || !o.ouvert || o.complet)) _situer(o);
    } catch (_) {
      // Le message du refus reste affiché.
    }
  }

  /// Mode test seulement : le serveur simule la réponse de l'opérateur, et refuse la demande hors mode test.
  Future<void> simuler({required bool reussi}) async {
    if (!state.simulation || state.envoi) return;
    state = state.avec(envoi: true);
    try {
      final p = Paiement.fromJson(await _api.post('/paiements/p/${state.paiement!.reference}/test/', {'outcome': reussi ? 'success' : 'fail'}) as Json);
      if (ref.mounted) _recevoir(p);
    } catch (e) {
      if (ref.mounted) state = state.avec(envoi: false, erreur: _texte(e));
    }
  }

  void suspendre() {
    _premierPlan = false;
    _minuteur?.cancel();
  }

  void reprendre() {
    _premierPlan = true;
    _delai = _pas;
    _verifier();
  }

  void _prevoir() {
    _minuteur?.cancel();
    if (ref.mounted && _premierPlan && state.etape == EtapePaiement.attente) _minuteur = Timer(_delai, _verifier);
  }

  /// Demande l'état du paiement ; jamais deux demandes à la fois.
  Future<void> _verifier() async {
    if (_verification || !ref.mounted || state.etape != EtapePaiement.attente) return;
    _verification = true;
    final r = state.paiement!.reference;
    bool perime() => !ref.mounted || state.etape != EtapePaiement.attente || state.paiement!.reference != r;
    try {
      final p = Paiement.fromJson(await _api.get('/paiements/p/$r/') as Json);
      _delai = _pas;
      if (!perime()) _recevoir(p);
    } catch (_) {
      _delai = _delai * 2 > _maximum ? _maximum : _delai * 2;
      if (!perime()) state = state.avec(horsLigne: true, erreur: state.erreur);
    } finally {
      _verification = false;
      _prevoir();
    }
  }

  /// Payé : la carte, l'activité et les billets affichés ailleurs sont à relire.
  void _regle() {
    ref.invalidate(carteProvider);
    ref.invalidate(activiteProvider);
    ref.invalidate(diffusionProvider);
    ref.invalidate(billetsProvider);
  }

  /// Applique une réponse du serveur, seule source de l'état du paiement.
  void _recevoir(Paiement p) {
    switch (p.statut) {
      case 'pending':
        // Une vérification ne débloque pas un envoi en cours.
        final nouveau = p.reference != state.paiement?.reference;
        state = state.avec(etape: EtapePaiement.attente, paiement: p, envoi: nouveau ? false : state.envoi, horsLigne: false, erreur: nouveau ? null : state.erreur);
        _prevoir();
      case 'confirmed':
        state = state.avec(etape: EtapePaiement.confirme, paiement: p, envoi: false, horsLigne: false);
        _regle();
      case 'cancelled':
        // Remplacé par un paiement ouvert ailleurs : on reprend celui-ci.
        state = state.avec(envoi: false);
        charger();
      default:
        state = state.avec(etape: EtapePaiement.refuse, paiement: p, envoi: false, horsLigne: false);
    }
  }
}

final paiementProvider = NotifierProvider.autoDispose.family<PaiementNotifier, EtatPaiement, String>(PaiementNotifier.new);
