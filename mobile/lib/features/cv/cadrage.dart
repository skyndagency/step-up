import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

/// Photo passeport : portrait 3:4 (35 × 45 mm), au moins 300 × 400 px.
const ratioPhoto = 3 / 4, photoMinL = 300, photoMinH = 400;

/// Cadrage d'une photo dans un cadre 3:4, indépendant de la taille d'affichage. Même calcul que le site (cvcore.jsx) :
/// [zoom] 1 à 4, [cx] et [cy] : point de l'image (0 à 1) placé au centre du cadre.
class Cadrage {
  Cadrage._(this.l, this.h, this.zoom, this.cx, this.cy);

  factory Cadrage(num l, num h, {double zoom = 1, double cx = .5, double cy = .5}) {
    double net(double v, double d) => v.isFinite ? v : d;
    final z = net(zoom, 1).clamp(1.0, 4.0).toDouble();
    final (lp, hp) = _taille(l / h, z);
    double borne(double v, double part) {
      final m = math.min(.5, .5 / part);
      return net(v, .5).clamp(m, 1 - m);
    }

    return Cadrage._(l, h, z, borne(cx, lp), borne(cy, hp));
  }

  /// Cadrage gardé dans le CV (`passport_crop_data`), ou null s'il est absent ou abîmé.
  static Cadrage? lire(Object? d) {
    if (d is! Map || d['w'] is! num || d['h'] is! num || (d['w'] as num) <= 0 || (d['h'] as num) <= 0) return null;
    double v(String k, double def) => d[k] is num ? (d[k] as num).toDouble() : def;
    return Cadrage(d['w'] as num, d['h'] as num, zoom: v('zoom', 1), cx: v('cx', .5), cy: v('cy', .5));
  }

  /// Taille de l'image en parts du cadre.
  static (double, double) _taille(double r, double zoom) => (zoom * math.max(1, r / ratioPhoto), zoom * math.max(1, ratioPhoto / r));

  final num l, h;
  final double zoom, cx, cy;
  (double, double) get taille => _taille(l / h, zoom);

  /// Position et taille de l'image dans un cadre de largeur [cadre] : gauche, haut, largeur, hauteur.
  ({double x, double y, double l, double h}) placer(double cadre) {
    final (lp, hp) = taille;
    final ch = cadre / ratioPhoto;
    return (x: (.5 - cx * lp) * cadre, y: (.5 - cy * hp) * ch, l: lp * cadre, h: hp * ch);
  }

  Cadrage avec({double? zoom, double? cx, double? cy}) => Cadrage(l, h, zoom: zoom ?? this.zoom, cx: cx ?? this.cx, cy: cy ?? this.cy);

  Json json() {
    double n(double v) => double.parse(v.toStringAsFixed(4));
    return {'zoom': n(zoom), 'cx': n(cx), 'cy': n(cy), 'w': l, 'h': h};
  }
}

/// Photo cadrée, dans un cadre 3:4 de la largeur disponible.
class PhotoCadree extends StatelessWidget {
  const PhotoCadree(this.image, this.cadrage, {super.key, this.rayonCadre = BorderRadius.zero});
  final ImageProvider image;
  final Cadrage cadrage;
  final BorderRadius rayonCadre;
  @override
  Widget build(BuildContext context) => AspectRatio(
      aspectRatio: ratioPhoto,
      child: ClipRRect(
          borderRadius: rayonCadre,
          child: ColoredBox(
              color: context.c.surfaceMuted,
              child: LayoutBuilder(builder: (context, b) {
                final p = cadrage.placer(b.maxWidth);
                return Stack(clipBehavior: Clip.hardEdge, children: [
                  Positioned(left: p.x, top: p.y, width: p.l, height: p.h, child: Image(image: image, fit: BoxFit.fill, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => Center(child: Icone('user', couleur: context.c.ink3)))),
                ]);
              }))));
}

/// Suit le doigt dès le premier contact : la page ne défile pas sous la photo.
class _GesteImmediat extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Cadrage au doigt : glisser, pincer, ou curseur. Renvoie le [Cadrage] choisi, ou null.
class EcranCadrage extends StatefulWidget {
  const EcranCadrage({super.key, required this.image, required this.depart});
  final ImageProvider image;
  final Cadrage depart;
  @override
  State<EcranCadrage> createState() => _EcranCadrageState();
}

class _EcranCadrageState extends State<EcranCadrage> {
  late Cadrage _c = widget.depart;
  double _zoom0 = 1;

  void _bouger(ScaleUpdateDetails d, double cadre) => setState(() {
        final n = _c.avec(zoom: _zoom0 * d.scale), p = n.placer(cadre);
        _c = n.avec(cx: n.cx - d.focalPointDelta.dx / p.l, cy: n.cy - d.focalPointDelta.dy / p.h);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c, cadre = math.min(280.0, MediaQuery.sizeOf(context).width - 64);
    return Ecran(
      ecart: 16,
      barre: Barre(tr('Cadrer la photo passeport'), retour: () => Navigator.pop(context)),
      pied: [Bouton(tr('Valider le cadrage'), icone: 'check', action: () => Navigator.pop(context, _c))],
      enfants: [
        Text(tr('Visage dans l’ovale, haut des épaules visible en bas du cadre.'), style: context.corps.copyWith(color: c.ink2)),
        Center(
          child: SizedBox(
            width: cadre,
            child: RawGestureDetector(
              gestures: {
                _GesteImmediat: GestureRecognizerFactoryWithHandlers<_GesteImmediat>(_GesteImmediat.new, (g) => g
                  ..onStart = ((_) => _zoom0 = _c.zoom)
                  ..onUpdate = ((d) => _bouger(d, cadre))),
              },
              child: Semantics(
                image: true,
                label: tr('Photo passeport'),
                child: Stack(children: [
                  PhotoCadree(widget.image, _c),
                  Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Repere(c.onBrand, c.brandIndigo)))),
                ]),
              ),
            ),
          ),
        ),
        Row(children: [
          Expanded(child: Slider(value: _c.zoom, min: 1, max: 4, activeColor: c.action, inactiveColor: c.line, label: tr('Zoom'), semanticFormatterCallback: (v) => '${tr('Zoom')} ${(v * 100).round()} %', onChanged: (v) => setState(() => _c = _c.avec(zoom: v)))),
          Text('${(_c.zoom * 100).round()} %', style: Textes.caption.copyWith(color: c.ink3)),
        ]),
        Text(tr('Glissez pour déplacer, pincez ou utilisez le curseur pour agrandir.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
        Bouton(tr('Centrer'), genre: Genre.discret, action: () => setState(() => _c = _c.avec(cx: .5, cy: .5))),
      ],
    );
  }
}

/// Ovale du visage et bord du cadre.
class _Repere extends CustomPainter {
  const _Repere(this.clair, this.bord);
  final Color clair, bord;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..style = PaintingStyle.stroke;
    final o = Rect.fromCenter(center: Offset(s.width / 2, s.height * .43), width: s.width * .56, height: s.height * .6);
    canvas
      ..drawOval(o, p..color = bord..strokeWidth = 3)
      ..drawOval(o, p..color = clair..strokeWidth = 1.5)
      ..drawRect(Offset.zero & s, p..color = bord..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_Repere o) => o.clair != clair || o.bord != bord;
}
