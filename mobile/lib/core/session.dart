import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show GlobalKey, ScaffoldMessengerState, SnackBar, Text;

import 'api.dart';
import 'coffre.dart';
import 'config.dart';
import 'langue.dart';
import 'memoire.dart';
import 'memoire_web.dart' if (dart.library.io) 'memoire_fichiers.dart';
import 'modeles.dart';
import 'reseau.dart';

final coffreProvider = Provider<Coffre>((_) => CoffreTelephone());
final memoireProvider = Provider<Memoire>((_) => ouvrirMemoire());
final apiProvider = Provider<Api>((ref) => Api(base: apiUrl, coffre: ref.watch(coffreProvider), memoire: ref.watch(memoireProvider)));

/// Messages brefs envoyés hors d'un écran.
final messager = GlobalKey<ScaffoldMessengerState>();

/// Session de l'application. `data(null)` : personne n'est connecté. `error` : serveur injoignable au démarrage.
class SessionNotifier extends AsyncNotifier<Utilisateur?> {
  Api get _api => ref.read(apiProvider);

  @override
  Future<Utilisateur?> build() async {
    final api = ref.watch(apiProvider);
    api.onFin = () => state = const AsyncData(null);
    api.onExpiree = () => messager.currentState?.showSnackBar(SnackBar(content: Text(tr('Session expirée : reconnectez-vous.'))));
    api.onReprise = _entrer;
    // Démarrage sans réseau et sans compte gardé : le retour de la connexion rouvre la session.
    ref.listen(retourProvider, (_, _) {
      if (state.hasError && !state.isLoading) ref.invalidateSelf();
    });
    final u = await api.reprendre();
    if (u == null) return null;
    api.garderCompte(u);
    return Utilisateur.fromJson(u);
  }

  Future<void> connecter(String email, String motDePasse, {bool garder = true}) async =>
      _entrer(await _api.ouvrir('/auth/login/', {'email': email.trim(), 'password': motDePasse}, garder: garder));

  /// [jeton] : jeton d'identité donné par Google, vérifié par le serveur. Un nouveau compte est ensuite à compléter.
  Future<void> connecterGoogle(String jeton, {bool garder = true}) async => _entrer(await _api.ouvrir('/auth/google/', {'credential': jeton}, garder: garder));

  /// [champs] : noms du serveur (RegisterSerializer), sans le rôle.
  Future<void> inscrire(Json champs) async => _entrer(await _api.ouvrir('/auth/register/', {...champs, 'role': 'etudiant'}));

  /// Entreprise ou établissement. Vrai : le compte attend la validation de STEP-Up, personne n'est connecté.
  Future<bool> inscrireOrganisation(Json champs) async {
    if (champs['role'] == 'entreprise') {
      await _api.post('/auth/register/', champs);
      return true;
    }
    _entrer(await _api.ouvrir('/auth/register/', champs));
    return false;
  }

  /// Crée le compte du membre invité et l'ouvre.
  Future<void> accepterInvitation(String jeton, String motDePasse) async => _entrer(await _api.ouvrir('/auth/invitation/$jeton/', {'password': motDePasse, 'password_confirm': motDePasse}));

  Future<void> completer(Json champs) async => _remplacer((await _api.post('/auth/complete-profile/', champs))['user'] as Json);

  /// Corrige le profil après un refus, puis redemande l'examen de l'inscription.
  Future<void> corriger(Json champs) async {
    await _api.patch('/auth/me/', champs);
    _remplacer((await _api.post('/auth/inscription/reexamen/'))['user'] as Json);
  }

  /// Nom, téléphone et adresse : le serveur renvoie le compte à jour.
  Future<void> modifierProfil(Json champs) async => _remplacer(await _api.patch('/auth/me/', champs) as Json);

  /// La session reste ouverte. Le compte est relu ensuite : il peut avoir reçu son premier mot de passe.
  Future<void> changerMotDePasse(Json champs) async {
    await _api.post('/auth/password/', champs);
    await actualiser().then<void>((_) {}, onError: (_) {});
  }

  Future<void> actualiser() async => _remplacer(await _api.get('/auth/me/') as Json);

  /// Met à jour le compte connecté. Une réponse arrivée après une déconnexion ou un changement de compte est ignorée.
  void _remplacer(Json u) {
    if (state.value?.id == u['id']) _entrer(u);
  }

  Future<void> deconnecter() async {
    // L'écran se ferme tout de suite, même si le réseau est lent.
    state = const AsyncData(null);
    await _api.fermer();
  }

  void _entrer(Json u) {
    _api.garderCompte(u);
    state = AsyncData(Utilisateur.fromJson(u));
  }
}

/// Pas de nouvelle tentative automatique : l'écran d'accueil propose « Réessayer ».
final sessionProvider = AsyncNotifierProvider<SessionNotifier, Utilisateur?>(SessionNotifier.new, retry: (_, _) => null);

/// Utilisateur connecté (à lire seulement dans les écrans protégés).
final moiProvider = Provider<Utilisateur?>((ref) => ref.watch(sessionProvider).value);
