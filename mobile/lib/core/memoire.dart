import 'dart:typed_data';

/// Image gardée : son contenu, le moment où le serveur l'a confirmée, et son empreinte (vide si le serveur n'en donne pas).
typedef ImageGardee = ({Uint8List octets, DateTime le, String marque});

/// Dernières réponses du serveur, gardées dans le dossier privé de l'application pour être relues sans réseau.
/// Elles appartiennent à la session : une déconnexion ou une autre connexion les efface.
abstract class Memoire {
  Future<String?> lire(String cle);
  Future<void> ecrire(String cle, String v);
  Future<void> vider();

  /// Images déjà téléchargées. [effacerImage] : l'image vient de changer.
  Future<ImageGardee?> lireImage(String cle);
  Future<void> ecrireImage(String cle, Uint8List o, String marque);
  Future<void> effacerImage(String cle);
}

/// Mémoire vive : tests, et aperçu dans un navigateur.
class MemoireVive implements Memoire {
  final contenu = <String, String>{};
  final images = <String, ImageGardee>{};
  @override
  Future<String?> lire(String cle) async => contenu[cle];
  @override
  Future<void> ecrire(String cle, String v) async => contenu[cle] = v;
  @override
  Future<void> vider() async {
    contenu.clear();
    images.clear();
  }

  @override
  Future<ImageGardee?> lireImage(String cle) async => images[cle];
  @override
  Future<void> ecrireImage(String cle, Uint8List o, String marque) async => images[cle] = (octets: o, le: DateTime.now(), marque: marque);
  @override
  Future<void> effacerImage(String cle) async => images.remove(cle);
}
