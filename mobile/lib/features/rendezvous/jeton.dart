import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../agenda/rendez_vous.dart' show fichierAgenda;
import 'rendezvous.dart';

/// Jeton d'un rendez-vous accordé : numéro du jour, QR code, date et heure. L'image partagée est celle de l'écran.
class Jeton extends ConsumerStatefulWidget {
  const Jeton(this.id, {super.key});
  final int id;
  @override
  ConsumerState<Jeton> createState() => _JetonState();
}

class _JetonState extends ConsumerState<Jeton> {
  final _cadre = GlobalKey();

  Future<void> _partager(Audience a) async {
    try {
      final image = await (_cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 3);
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List(), nom = 'jeton-${numeroJeton(a.numero)}.png';
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(png, mimeType: 'image/png')], fileNameOverrides: [nom]));
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  Future<void> _agenda(Audience a) async {
    final debut = DateTime.tryParse('${a.jour}T${a.heure}:00+01:00')?.toLocal();
    if (debut == null) return;
    // Le texte de l'événement reste en français : il sort de l'application.
    final titre = 'Rendez-vous · ${a.fonction}', fin = debut.add(Duration(minutes: a.duree)), lieu = a.lieu.isEmpty ? a.bureau : a.lieu, note = 'Numéro ${numeroJeton(a.numero)} · ${a.nom}';
    try {
      await ajouterAgenda(titre: titre, debut: debut, fin: fin, lieu: lieu, note: note, ics: fichierAgenda(id: 'rdv-${a.id}', titre: titre, debut: debut, fin: fin, lieu: lieu, note: note));
    } catch (_) {
      if (mounted) dire(context, tr('L’agenda n’a pas pu être ouvert.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(jetonProvider(widget.id)), j = e.value;
    if (j == null) {
      return e.hasError
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [Alerte(messageErreur(e.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, petit: true, action: () => ref.invalidate(jetonProvider(widget.id)))])
          : const Squelette(hauteur: 420);
    }
    final a = Audience(j);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      RepaintBoundary(key: _cadre, child: Theme(data: theme(Brightness.light), child: Builder(builder: (context) => _papier(context, a, texte(j['code']))))),
      Bouton(tr('Partager ou enregistrer le jeton'), icone: 'dl', action: () => _partager(a)),
      Bouton(tr('Ajouter à mon agenda'), genre: Genre.secondaire, icone: 'clock', action: () => _agenda(a)),
      Text(tr('Présentez ce jeton à l’accueil. Retard accepté : {n} min.', {'n': nombre(j['tolerance'])}), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: context.c.ink2)),
    ]);
  }

  /// Papier clair dans les deux modes : le QR code doit rester lisible.
  Widget _papier(BuildContext context, Audience a, String code) {
    final c = context.c;
    Widget t(String s, TextStyle x, Color k) => Text(s, textAlign: TextAlign.center, style: x.copyWith(color: k));
    return Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: rayonGrand, side: BorderSide(color: c.lineStrong)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ColoredBox(
              color: c.brandIndigo,
              child: Padding(padding: const EdgeInsets.all(16), child: Column(spacing: 4, children: [t(tr('Jeton de rendez-vous'), Textes.caption, c.onBrand2), t(a.bureau, Textes.subtitle, c.onBrand)]))),
          const SizedBox(height: 16),
          t(tr('Votre numéro'), Textes.caption, c.ink3),
          Text(numeroJeton(a.numero), textAlign: TextAlign.center, textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling, style: Textes.display.copyWith(fontSize: 72, height: 1.1, color: c.brandIndigo)),
          const SizedBox(height: 8),
          Center(child: CodeQr(code, taille: 190)),
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: _Pointilles()),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
                t(isole(a.etudiant), Textes.subtitle, c.ink),
                t(sens(a.matricule), Textes.matricule.copyWith(fontSize: 13), c.ink2),
                const SizedBox(height: 8),
                t(jourDit(a.jour), Textes.bodyStrong, c.ink),
                t(sens(a.heure), Textes.titleLg, c.action),
                t('${isole(a.nom)} · ${a.fonction}', Textes.label, c.ink2),
                if (a.lieu.isNotEmpty) t(a.lieu, Textes.label, c.ink2),
              ])),
        ]));
  }
}

class _Pointilles extends StatelessWidget {
  const _Pointilles();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) => Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (var i = 0; i < b.maxWidth ~/ 14; i++) Container(width: 7, height: 2, color: context.c.lineStrong)]));
}
