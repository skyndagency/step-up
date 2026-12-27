import 'dart:io';

/// Efface la copie temporaire d'une image choisie : une pièce d'identité ne doit pas rester dans le cache.
/// Sur Android et iOS, le chemin reçu est toujours une copie, jamais l'original.
Future<void> effacerCopie(String chemin) async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  try {
    await File(chemin).delete();
  } on FileSystemException {
    // Déjà effacée.
  }
}
