import 'api.dart';
import 'langue.dart';

/// Vrai si l'on ne sait pas ce que le serveur a fait : pas de réponse, ou réponse d'erreur interne.
bool incertain(ErreurApi e) => e.reseau || e.code >= 500;

/// Message d'un envoi manqué : si le serveur a pu l'enregistrer quand même, on le dit pour éviter un doublon.
String messageEnvoi(ErreurApi e) => incertain(e) ? '${tr(e.message)}\n${tr('L’envoi est peut-être passé : vérifiez la liste avant de recommencer.')}' : tr(e.message);

/// Envoie une action. Réponse perdue : [fait] relit le serveur et dit si l'action est passée quand même.
Future<void> envoyer(Future<dynamic> Function() envoi, {required Future<bool> Function() fait}) async {
  try {
    await envoi();
  } on ErreurApi catch (e) {
    if (!incertain(e)) rethrow;
    final bool passe;
    try {
      passe = await fait();
    } on ErreurApi {
      throw e;
    }
    if (!passe) rethrow;
  }
}
