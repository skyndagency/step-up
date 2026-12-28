import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/langue.dart';
import 'composants.dart';

/// QR code en image PNG, sur fond blanc avec sa marge : prêt à imprimer ou à envoyer.
Future<Uint8List> qrPng(String lien, {double cote = 1024}) async {
  final marge = cote / 12, r = ui.PictureRecorder(), toile = Canvas(r)..drawRect(Rect.fromLTWH(0, 0, cote, cote), Paint()..color = const Color(0xffffffff));
  toile.translate(marge, marge);
  QrPainter(data: lien, version: QrVersions.auto, errorCorrectionLevel: QrErrorCorrectLevel.M).paint(toile, Size.square(cote - 2 * marge));
  final image = await r.endRecording().toImage(cote.round(), cote.round());
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// Partage ou enregistre l'image du QR code.
Future<void> partagerQr(BuildContext context, String lien, String nom) async {
  try {
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(await qrPng(lien), mimeType: 'image/png')], fileNameOverrides: ['$nom.png']));
  } catch (_) {
    if (context.mounted) dire(context, tr('Le partage n’a pas abouti.'));
  }
}
