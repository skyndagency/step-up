import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../points/gestion/gestion.dart' show corpsTexte, joint, ouvrirPage, petitTexte;
import '../stage/stage.dart';
import 'organisation.dart';

int filsNonLus(EtatStage? e) => liste(e?.j['threads']).fold(0, (n, t) => n + nombre(t['unread']));

String _autre(Json t, bool ecole) => texte(t[ecole ? 'entreprise' : 'university']);
String _sujet(Json t) => texte(t['student']).isEmpty ? tr('Groupe des stagiaires') : tr('Stage de {x}', {'x': isole(texte(t['student']))});

/// Échanges entre l'entreprise et le Département des stages : un fil par stagiaire et un fil de groupe.
class EcranFils extends ConsumerStatefulWidget {
  const EcranFils({super.key});
  @override
  ConsumerState<EcranFils> createState() => _EcranFilsState();
}

class _EcranFilsState extends ConsumerState<EcranFils> {
  final _q = TextEditingController();
  bool _nonLus = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final ecole = ref.watch(moiProvider)?.role == 'universite';
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: ecole ? tr('Maîtres de stage') : tr('Établissements'),
        ecart: 12,
        retour: () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(stageProvider.future),
        enfants: (e) {
          final tous = liste(e.j['threads']), l = [for (final t in tous) if ((!_nonLus || nombre(t['unread']) > 0) && trouve(_q.text, [_autre(t, ecole), _sujet(t)])) t];
          return [
            if (tous.length > 3) ...[
              Champ(tr('Rechercher'), controle: _q, indice: ecole ? tr('Entreprise ou étudiant') : tr('Établissement ou étudiant'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
              Filtres(options: {'': tr('Tous ({n})', {'n': tous.length}), 'n': tr('Non lus ({n})', {'n': tous.where((t) => nombre(t['unread']) > 0).length})}, valeur: _nonLus ? 'n' : '', change: (v) => setState(() => _nonLus = v == 'n')),
            ],
            if (tous.isNotEmpty && l.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun échange ne correspond.')),
            if (tous.isEmpty) EtatVide(icone: 'mail', titre: tr('Aucun échange pour l’instant'), texte: tr('Un fil s’ouvre automatiquement quand un stage commence.')),
            for (final t in l)
              Bloc(key: ValueKey(t['id']), ecart: 8, enfants: [
                if (nombre(t['unread']) > 0) Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(tr('Non lus : {n}', {'n': nombre(t['unread'])}), ton: Ton.info)),
                Rangee(icone: t['type'] == 'groupe' ? 'users' : 'user', titre: _autre(t, ecole), detail: joint([_sujet(t), texte(objet(t['last'])['body']).split('\n').first]), action: () => ouvrirPage(context, EcranFil(texte(t['id'])))),
              ]),
          ];
        });
  }
}

class EcranFil extends ConsumerStatefulWidget {
  const EcranFil(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranFil> createState() => _EcranFilState();
}

class _EcranFilState extends ConsumerState<EcranFil> {
  final _t = TextEditingController();
  int _lus = -1;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final m = _t.text.trim();
    if (m.isEmpty) return;
    if (await agirStage(context, ref, 'fil-envoyer', {'id': widget.id, 'body': m}, dit: tr('Message envoyé')) && mounted) setState(_t.clear);
  }

  /// Marque le fil comme lu, une fois par nouveau message.
  void _lire(Json t) {
    final n = liste(t['messages']).length;
    if (_lus == n) return;
    _lus = n;
    if (nombre(t['unread']) == 0) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    unawaited(Future(() async {
      try {
        await api.post('/stages/fil-lu/', {'id': widget.id});
        k.invalidate(stageProvider);
      } on ErreurApi {
        _lus = -1; // le fil reste non lu ; la prochaine ouverture recommence
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final ecole = ref.watch(moiProvider)?.role == 'universite';
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: tr('Échange'),
        ecart: 12,
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(stageProvider.future),
        pied: (_) => [Champ(tr('Votre message'), controle: _t, lignes: 2, max: 5000, action: TextInputAction.newline, capitales: TextCapitalization.sentences), Bouton(tr('Envoyer'), icone: 'send', action: _envoyer)],
        enfants: (e) {
          final t = liste(e.j['threads']).where((x) => x['id'] == widget.id).firstOrNull;
          if (t == null) return [EtatVide(icone: 'mail', titre: tr('Fil introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
          _lire(t);
          final c = context.c, m = liste(t['messages']), membres = [for (final x in t['members'] as List? ?? const []) '$x'];
          return [
            TitreEcran(_autre(t, ecole), texte: joint([_sujet(t), texte(t['stage'])])),
            if (t['type'] == 'groupe' && membres.isNotEmpty) petitTexte(context, tr('Stagiaires : {x}', {'x': membres.join(', ')})),
            if (m.isEmpty) corpsTexte(context, tr('Écrivez le premier message.')),
            // Le plus récent d'abord : il est visible dès l'ouverture.
            for (final x in m.reversed)
              Align(
                  key: ValueKey(x['id']),
                  alignment: x['from_me'] == true ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                  child: Container(
                      constraints: const BoxConstraints(maxWidth: 320),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: x['from_me'] == true ? c.wash : c.surface, borderRadius: rayon, border: Border.all(color: c.line)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        Text(x['from_me'] == true ? tr('Vous') : texte(x['from_name']), style: Textes.caption.copyWith(color: c.action)),
                        SelectableText(texte(x['body']), style: context.corps.copyWith(color: c.ink)),
                        petitTexte(context, '${jour(lireDate(x['at']))} \u2066${lireDate(x['at']) == null ? '' : heure(lireDate(x['at'])!)}\u2069'),
                      ]))),
          ];
        });
  }
}
