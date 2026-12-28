import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/qr_image.dart';
import '../../design/theme.dart';
import 'editeur.dart';

/// Lien public du CV, sur le même site que l'API.
String lienCv(Json cv) => Uri.parse(apiUrl).resolve('/cv/${cv['slug'] ?? ''}').toString();

/// Visibilité, adresse et lien du CV.
class EcranPartageCv extends StatefulWidget {
  const EcranPartageCv(this.ed, {super.key});
  final EditeurCv ed;
  @override
  State<EcranPartageCv> createState() => _EcranPartageCvState();
}

class _EcranPartageCvState extends State<EcranPartageCv> {
  late final _adresse = TextEditingController(text: '${widget.ed.cv['slug'] ?? ''}');
  String? _erreur;
  @override
  void dispose() {
    _adresse.dispose();
    super.dispose();
  }

  Future<void> _visibilite(bool oui) async {
    if (oui && !await confirmer(context, titre: tr('Rendre votre CV public ?'), texte: tr('Toute personne qui a le lien pourra voir votre CV, avec votre téléphone, votre e-mail et votre photo. Vous pourrez le rendre privé à tout moment.'), oui: tr('Rendre public'))) return;
    try {
      await widget.ed.rendrePublic(oui);
      if (mounted) dire(context, oui ? tr('CV public : le lien est actif') : tr('CV privé'));
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  Future<void> _changer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await widget.ed.changerAdresse(_adresse.text.trim());
      if (!mounted) return;
      _adresse.text = '${widget.ed.cv['slug']}';
      setState(() => _erreur = null);
      dire(context, tr('Adresse mise à jour'));
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.ed,
      builder: (context, _) {
        final c = context.c, cv = widget.ed.cv, public = cv['is_public'] == true, lien = lienCv(cv), base = lien.substring(0, lien.lastIndexOf('/') + 1).replaceFirst(RegExp('^https?://'), '');
        return Ecran(
          barre: Barre(tr('Partager mon CV'), retour: () => Navigator.pop(context)),
          enfants: [
            Bloc(accent: public, enfants: [
              Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [Text(public ? tr('CV public') : tr('CV privé'), style: Textes.title.copyWith(color: c.ink)), Etiquette(public ? tr('Visible avec le lien') : tr('Visible par vous seul(e)'), ton: public ? Ton.ok : Ton.info)]),
              Text(public ? tr('Toute personne qui a le lien ou le QR code peut le consulter (lecture seule).') : tr('Seul vous pouvez voir votre CV. Le lien et le QR code ne l’affichent pas.'), style: context.corps.copyWith(color: c.ink2)),
              if (public) Bouton(tr('Rendre privé'), genre: Genre.secondaire, action: () => _visibilite(false)) else Bouton(tr('Rendre public'), action: () {
                _visibilite(true); // pas d'attente affichée derrière la confirmation
              }),
            ]),
            if (public)
              Bloc(enfants: [
                Center(child: CodeQr(lien, taille: 160)),
                Text(lien, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.label.copyWith(color: c.ink)),
                Bouton(tr('Partager le lien'), icone: 'send', action: () async {
                  try {
                    await SharePlus.instance.share(ShareParams(text: lien));
                  } catch (_) {
                    if (context.mounted) dire(context, tr('Le partage n’a pas abouti.'));
                  }
                }),
                Bouton(tr('Ouvrir la page publique'), icone: 'globe', genre: Genre.secondaire, action: () => ouvrirDehors(Uri.parse(lien))),
                Bouton(tr('Image du QR code'), icone: 'image', genre: Genre.secondaire, action: () => partagerQr(context, lien, 'QR code de mon CV')),
                Bouton(tr('Copier le lien'), genre: Genre.secondaire, action: () async {
                  await Clipboard.setData(ClipboardData(text: lien));
                  if (context.mounted) dire(context, tr('Lien copié'));
                }),
              ]),
            Bloc(enfants: [
              Champ(tr('Adresse personnalisée'), controle: _adresse, clavier: TextInputType.url, max: 48, erreur: _erreur, aide: tr('Votre CV : {x}', {'x': '\u2066$base…\u2069'}), action: TextInputAction.done, valider: _changer),
              if (public) Text(tr('Si vous changez l’adresse, l’ancien lien ne marchera plus.'), style: Textes.caption.copyWith(color: c.ink3)),
              Bouton(tr('Enregistrer l’adresse'), genre: Genre.secondaire, action: _changer),
            ]),
          ],
        );
      });
}

/// Versions gardées (10 au plus) et restauration.
class EcranVersionsCv extends StatelessWidget {
  const EcranVersionsCv(this.ed, {super.key});
  final EditeurCv ed;

  Future<void> _faire(BuildContext context, Future<void> Function() f, String Function() ok) async {
    try {
      await f();
      if (context.mounted) dire(context, ok());
    } on ErreurApi catch (e) {
      if (context.mounted) dire(context, messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ed,
      builder: (context, _) => Ecran(
            ecart: 12,
            barre: Barre(tr('Versions du CV'), retour: () => Navigator.pop(context)),
            pied: [Bouton(tr('Garder une version maintenant'), icone: 'plus', action: () => _faire(context, ed.creerVersion, () => tr('CV mis à jour · version {n}', {'n': ed.numero})))],
            enfants: [
              Text(tr('Vos modifications sont enregistrées toutes seules. Une version garde en plus une copie que vous pourrez reprendre (10 dernières conservées).'), style: context.corps.copyWith(color: context.c.ink2)),
              if (ed.versions.isEmpty) EtatVide(icone: 'clock', titre: tr('Aucune version pour l’instant.'), texte: tr('Gardez-en une avant un grand changement.')),
              for (final v in ed.versions)
                Rangee(
                    icone: 'clock',
                    titre: tr('Version {n}', {'n': v['version'] ?? '?'}),
                    detail: [if (lireDate(v['saved_at']) case final d?) '${jour(d)}, ${DateFormat.Hm(langueActuelle).format(d)}', tr(modelesCv[v['template']] ?? '')].where((s) => s.isNotEmpty).join(' · '),
                    action: () async {
                      if (!await confirmer(context, titre: tr('Restaurer la version {n} ?', {'n': v['version'] ?? '?'}), texte: tr('Le contenu actuel sera remplacé.'), oui: tr('Restaurer')) || !context.mounted) return;
                      await _faire(context, () => ed.restaurer(v), () => tr('Version {n} restaurée', {'n': v['version'] ?? '?'}));
                    }),
            ],
          ));
}
