import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/fichiers.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/sauvegarde.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const court = Duration(milliseconds: 5);
  Future<void> attendre([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('Sauvegarde : une requête à la fois, et la dernière saisie part toujours', () async {
    var texte = 'a', actifs = 0, maxi = 0;
    final recus = <String>[];
    final s = Sauvegarde(() async {
      final x = texte;
      maxi = maxi < ++actifs ? actifs : maxi;
      await attendre(120);
      actifs--;
      recus.add(x);
    }, delai: court)
      ..modifier();
    await attendre(60);
    texte = 'b';
    s.modifier();
    await attendre(350);
    expect((recus.join(), maxi, s.etat, s.enAttente), ('ab', 1, EtatSauvegarde.ok, false));
  });

  test('Sauvegarde : reprise après une panne de réseau, pas après un refus', () async {
    var essais = 0, code = 0;
    final s = Sauvegarde(() async {
      if (++essais == 1) throw ErreurApi('non', code: code);
    }, delai: court, reprise: court)
      ..modifier();
    await attendre();
    expect((essais, s.etat), (2, EtatSauvegarde.ok));
    essais = 0;
    code = 400;
    s.modifier();
    await attendre();
    expect((essais, s.etat, s.erreur), (1, EtatSauvegarde.erreur, 'non'));
    expect(await s.vider(), isTrue);
  });

  test('Sauvegarde : un dernier envoi quand l’écran se ferme', () async {
    var essais = 0;
    Sauvegarde(() async => essais++)
      ..modifier()
      ..dispose();
    await attendre(5);
    expect(essais, 1);
  });

  test('Image préparée : réduite, en JPEG, sans position GPS', () async {
    final i = img.Image(width: 3000, height: 1500)..clear(img.ColorRgb8(200, 80, 20));
    i.exif.gpsIfd['GPSLatitude'] = img.IfdValueAscii('4.3');
    final r = await preparerImage(img.encodeJpg(i));
    expect((r.largeur, r.hauteur), (2000, 1000));
    expect(img.decodeJpg(r.octets)!.exif.gpsIfd.isEmpty, isTrue);
    await expectLater(preparerImage(Uint8List.fromList([1, 2, 3])), throwsA(isA<ErreurFichier>()));
  });

  test('Listes : adresses du Congo, promotions et identifiants des universités', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final r = await c.read(referenceProvider.future);
    expect(r.communes('kinshasa').map((x) => x.nom), contains('Gombe'));
    expect(r.communes("Territoire d'Aketi").map((x) => x.nom), contains("Chefferie d'Avaru-Duma"));
    expect(r.communes('Paris'), isEmpty);
    expect(r.quartiers('Kinshasa', 'Masina').first.nom, 'Abattoir');
    expect(r.promotions.map((p) => p.valeur), ['g0', 'l1', 'l2', 'l3', 'm1', 'm2', 'doc', 'dip']);
    final id = r.idUniversite('Académie des Beaux-Arts de Kinshasa')!;
    expect((id, r.nomUniversite(id)), ('un10', 'Académie des Beaux-Arts de Kinshasa'));
  });
}
