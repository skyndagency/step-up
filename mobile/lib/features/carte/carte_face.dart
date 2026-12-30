import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

/// Carte de membre du compte connecté, ou l'étape qui manque. Relue si un autre compte se connecte.
final carteProvider = FutureProvider.autoDispose<EtatCarte>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const EtatCarte();
  final api = ref.read(apiProvider), j = await lireGarde(ref, '/cohorte/carte/') as Json;
  await _photoGardee(api, j);
  return EtatCarte.fromJson(j);
}, retry: (_, _) => null);

/// L'adresse signée de la photo ne s'ouvre pas sans réseau : une copie est gardée avec la carte, et refaite chaque jour.
Future<void> _photoGardee(Api api, Json j) async {
  final c = j['card'], adresse = c is Map ? c['photo'] : null, m = api.memoire;
  if (!api.garde || m == null || adresse is! String || !_signee(adresse)) return;
  final cle = api.cleMemoire('photo-carte');
  final no = api.session, t = await m.lire(cle), g = t == null ? null : jsonDecode(t) as Json;
  if (api.coupe) {
    if (g != null) c['photo'] = g['d'];
    return;
  }
  if (g != null && DateTime.now().difference(DateTime.parse('${g['le']}')).inHours < 24) return;
  // En arrière-plan : la carte s'affiche sans attendre.
  api.octets(adresse.substring('/api'.length)).then((o) {
    if (no == api.session) m.ecrire(cle, jsonEncode({'le': DateTime.now().toIso8601String(), 'd': 'data:image/jpeg;base64,${base64Encode(o)}'})).ignore();
  }).ignore();
}

/// Photo du CV ou, à défaut, photo de profil : adresse signée de notre serveur.
bool _signee(String a) => a.startsWith('/api/cv/photo/?t=') || a.startsWith('/api/profil/photo/voir/?t=');

/// « C1 » → « Cohorte 1 »
String nomCohorte(String code) => code.length < 2 ? '' : tr('Cohorte {n}', {'n': code.substring(1)});

/// « MBUYI KALALA »
String nomsCarte(CarteMembre c) => '${c.nom} ${c.postnom}'.trim().toUpperCase();

/// Image d'une adresse « data:image/… » ; null si l'adresse est absente, d'un autre genre ou invalide.
Uint8List? photoDonnees(String? adresse) {
  if (adresse == null || !adresse.startsWith('data:image/')) return null;
  try {
    final o = UriData.parse(adresse).contentAsBytes();
    return o.isEmpty ? null : o;
  } on FormatException {
    return null;
  }
}

/// Contenu de la photo, pour le PDF. null : la carte n'a pas de photo.
Future<Uint8List?> octetsPhoto(Api api, String? adresse) async => photoDonnees(adresse) ?? (adresse != null && _signee(adresse) ? await api.octets(adresse.substring('/api'.length)) : null);

/// Image de la photo : données embarquées, ou adresse signée de notre serveur. Aucune autre adresse n'est suivie.
ImageProvider? photoCarte(String? adresse) {
  final o = photoDonnees(adresse);
  if (o != null) return MemoryImage(o);
  if (adresse == null || !_signee(adresse)) return null;
  return NetworkImage(Uri.parse(apiUrl).resolve(adresse).toString());
}

/// Carte au format 85,6 × 54, mêmes couleurs dans les deux modes. Le QR code (matricule seul) n'apparaît que sur une carte payée.
/// Dessinée à taille fixe puis ajustée à la largeur : le texte garde ses proportions, comme sur une carte imprimée.
class CarteFace extends StatefulWidget {
  const CarteFace(this.carte, {super.key});
  final CarteMembre carte;
  @override
  State<CarteFace> createState() => _CarteFaceState();
}

class _CarteFaceState extends State<CarteFace> {
  static const _l = 328.0, _h = _l * 54 / 85.6;
  late ImageProvider? _photo = photoCarte(widget.carte.photo);

  @override
  void didUpdateWidget(CarteFace a) {
    super.didUpdateWidget(a);
    if (a.carte.photo != widget.carte.photo) _photo = photoCarte(widget.carte.photo);
  }

  /// Même cadrage que sur le site : largeur agrandie de `zoom`, centrée sur `cx`, `cy`.
  Widget _portrait(Widget sansPhoto) {
    final k = widget.carte.cadrage, cadre = k != null && k['w'] is num && k['w'] != 0;
    double v(String n, double d) => cadre && k[n] is num ? (k[n] as num).toDouble() : d;
    final l = 56 * v('zoom', 1).clamp(1, 6).toDouble();
    final image = Image(image: ResizeImage(_photo!, width: 480, policy: ResizeImagePolicy.fit), width: cadre ? l : 56, height: cadre ? null : 70, fit: cadre ? BoxFit.fitWidth : BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => SizedBox(width: 56, height: 70, child: Center(child: sansPhoto)));
    return cadre ? OverflowBox(alignment: Alignment(v('cx', .5) * 2 - 1, v('cy', .45) * 2 - 1), minWidth: l, maxWidth: l, minHeight: 0, maxHeight: double.infinity, child: image) : image;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, m = widget.carte;
    Text ligne(String t, TextStyle s, Color x, {int max = 1}) => Text(t, maxLines: max, overflow: TextOverflow.ellipsis, style: s.copyWith(color: x));
    final nom = Textes.bodyStrong.copyWith(height: 20 / 15), sansPhoto = Icone('user', couleur: c.brandNight);
    return Semantics(
      image: true,
      label: tr('Carte de membre STEP-Up de {x}', {'x': '${m.prenom} ${nomsCarte(m)}'.trim()}),
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: _l / _h,
        child: FittedBox(
          child: MediaQuery.withNoTextScaling(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ClipRRect(
                borderRadius: rayonGrand,
                child: Container(
                  width: _l,
                  height: _h,
                  color: c.brandNight,
                  child: Stack(children: [
                    Positioned(top: -56, right: -40, child: Container(width: 180, height: 180, decoration: BoxDecoration(color: c.brandIndigo.withValues(alpha: .55), shape: BoxShape.circle))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Row(children: [
                          const LogoStepUp(taille: 16, surMarque: true),
                          const SizedBox(width: 6),
                          Text('STEP-UP', style: Textes.overline.copyWith(color: c.onBrand)),
                          const SizedBox(width: 12),
                          Expanded(child: Text(tr('Carte de membre').toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: Textes.overline.copyWith(color: c.onBrand2))),
                        ]),
                        Row(children: [
                          Container(
                              width: 56,
                              height: 70,
                              clipBehavior: Clip.antiAlias,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: c.onBrand2, borderRadius: rayon),
                              child: _photo == null ? sansPhoto : _portrait(sansPhoto)),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            ligne(nomsCarte(m), nom, c.onBrand, max: 2),
                            ligne(m.prenom, nom, c.onBrand),
                            const SizedBox(height: 2),
                            ligne(m.universite, Textes.caption, c.onBrand2),
                            const SizedBox(height: 4),
                            FittedBox(fit: BoxFit.scaleDown, child: Text(m.matricule, style: Textes.matricule.copyWith(fontSize: 12, letterSpacing: .3, color: c.onBrand))),
                          ])),
                          const SizedBox(width: 12),
                          if (m.payee) CodeQr(m.matricule, taille: 60) else Container(width: 60, height: 60, alignment: Alignment.center, decoration: BoxDecoration(border: Border.all(color: c.onBrand2), borderRadius: rayon), child: Icone('key', couleur: c.brandYellow)),
                        ]),
                        Row(children: [
                          Expanded(child: ligne(m.payee ? tr('Émise le {d}', {'d': jour(m.emiseLe?.toLocal())}) : tr('Aperçu · à régler'), Textes.caption, c.onBrand2)),
                          Text(nomCohorte(m.cohorte), style: Textes.caption.copyWith(color: c.brandYellow)),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
