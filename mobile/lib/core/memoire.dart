/// Dernières réponses du serveur, gardées dans le dossier privé de l'application pour être relues sans réseau.
/// Elles appartiennent à la session : une déconnexion ou une autre connexion les efface.
abstract class Memoire {
  Future<String?> lire(String cle);
  Future<void> ecrire(String cle, String v);
  Future<void> vider();
}

/// Mémoire vive : tests, et aperçu dans un navigateur.
class MemoireVive implements Memoire {
  final contenu = <String, String>{};
  @override
  Future<String?> lire(String cle) async => contenu[cle];
  @override
  Future<void> ecrire(String cle, String v) async => contenu[cle] = v;
  @override
  Future<void> vider() async => contenu.clear();
}
