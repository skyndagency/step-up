import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'auditoire.dart';
import 'tableau.dart';

/// Publier un post-it ou un fichier dans l'auditoire (CP et adjoint).
class EcranPublier extends ConsumerStatefulWidget {
  const EcranPublier({super.key, required this.postit});
  final bool postit;
  @override
  ConsumerState<EcranPublier> createState() => _EcranPublierState();
}

class _EcranPublierState extends ConsumerState<EcranPublier> {
  final _titre = TextEditingController(), _texte = TextEditingController();
  String _couleur = 'jaune', _expire = '';
  bool _epingle = false, _envoi = false;
  Fichier? _f;
  String? _erreur;

  @override
  void dispose() {
    _titre.dispose();
    _texte.dispose();
    super.dispose();
  }

  Future<void> _choisir() async {
    try {
      final f = await demanderFichier(context, titre: tr('Fichier à publier'), max: 10 * 1024 * 1024);
      if (f == null || !mounted) return;
      setState(() {
        _f = f;
        _erreur = null;
        if (_titre.text.trim().isEmpty) _titre.text = f.nom.replaceFirst(RegExp(r'\.[^.]+$'), '').replaceAll(RegExp(r'[-_]+'), ' ').trim();
      });
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    }
  }

  Future<void> _publier() async {
    final faute = widget.postit
        ? _texte.text.trim().isEmpty
            ? tr('Écrivez le texte du post-it.')
            : null
        : _f == null
            ? tr('Choisissez un fichier PDF ou une image.')
            : _titre.text.trim().isEmpty
                ? tr('Donnez un titre au fichier.')
                : null;
    setState(() => _erreur = faute);
    if (faute != null) return;
    final api = ref.read(apiProvider), titre = _titre.text.trim(), corps = _texte.text.trim();
    Future<List<Communique>> relire() async => Communiques(await api.get('/auditoires/communiques/') as Json).tous;
    var avant = const <int>{}, envoye = false;
    setState(() => _envoi = true);
    try {
      avant = {for (final x in await relire()) x.id};
      envoye = true;
      if (widget.postit) {
        final j = DateTime.tryParse(_expire);
        await api.post('/auditoires/communiques/', {'kind': 'postit', 'title': titre, 'text': corps, 'color': _couleur, 'pinned': _epingle, 'expires_at': j == null ? null : DateTime(j.year, j.month, j.day, 23, 59).toUtc().toIso8601String()});
      } else {
        await api.televerser('/auditoires/communiques/', _f, champs: {'kind': 'file', 'title': titre, 'text': corps, 'pinned': _epingle ? '1' : ''});
      }
    } on ErreurApi catch (e) {
      // Sans réponse : le communiqué est peut-être publié. Un second envoi préviendrait deux fois toute la promotion.
      var publie = false;
      if (envoye && (e.reseau || e.code >= 500)) {
        try {
          publie = (await relire()).any((x) => !avant.contains(x.id) && x.postit == widget.postit && x.titre == titre && x.contenu == corps && (widget.postit || x.taille == _f!.octets.length));
        } catch (_) {
          // Toujours pas de réponse : la saisie reste en place.
        }
      }
      if (!publie) {
        if (mounted) {
          setState(() {
            _envoi = false;
            _erreur = messageErreur(e);
          });
        }
        return;
      }
    }
    if (!mounted) return;
    dire(context, tr('Communiqué publié.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, demain = DateTime.now();
    return AbsorbPointer(
        absorbing: _envoi,
        child: Ecran(
        ecart: 16,
        barre: Barre(widget.postit ? tr('Nouveau post-it') : tr('Publier un fichier'), retour: () => Navigator.pop(context)),
        pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Publier'), icone: 'send', action: _publier)],
        enfants: [
          Alerte(tr('Visible uniquement par les membres de votre auditoire.'), icone: 'users'),
          if (!widget.postit) ...[
            Rangee(icone: _f == null ? 'plus' : 'check', titre: _f?.nom ?? tr('Choisir un fichier'), detail: _f == null ? tr('PDF ou image · 10 Mo au plus') : poids(_f!.octets.length), action: _choisir),
          ],
          Champ(tr('Titre'), controle: _titre, facultatif: widget.postit, max: 120, capitales: TextCapitalization.sentences),
          Champ(widget.postit ? tr('Texte du post-it') : tr('Description'), controle: _texte, facultatif: !widget.postit, lignes: 4, max: 500, action: TextInputAction.newline, capitales: TextCapitalization.sentences),
          if (widget.postit) ...[
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Text(tr('Couleur'), style: Textes.label.copyWith(color: c.ink2)),
              Wrap(spacing: 8, children: [
                for (final x in couleursPostit.entries)
                  Semantics(
                      inMutuallyExclusiveGroup: true,
                      checked: _couleur == x.key,
                      label: _nomCouleur(x.key),
                      child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () => setState(() => _couleur = x.key),
                          child: SizedBox.square(
                              dimension: 48,
                              child: Center(
                                  child: Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: x.value, shape: BoxShape.circle, border: Border.all(color: _couleur == x.key ? c.action : c.lineControl, width: _couleur == x.key ? 2 : 1)), child: _couleur == x.key ? Icone('check', taille: 18, couleur: Couleurs.clair.ink) : null))))),
              ]),
            ]),
            ChampDate(tr('Expire le (facultatif)'), valeur: _expire, min: DateTime(demain.year, demain.month, demain.day), max: DateTime(demain.year + 1, 12, 31), initiale: demain, change: (v) => setState(() => _expire = v)),
            if (_expire.isNotEmpty) Bouton(tr('Sans date d’expiration'), genre: Genre.discret, petit: true, action: () => setState(() => _expire = '')),
          ],
          Coche(tr('Épingler en tête'), valeur: _epingle, change: (v) => setState(() => _epingle = v)),
        ]));
  }
}

String _nomCouleur(String k) => switch (k) { 'rose' => tr('Rose'), 'vert' => tr('Vert'), 'bleu' => tr('Bleu'), 'lilas' => tr('Lilas'), _ => tr('Jaune') };
