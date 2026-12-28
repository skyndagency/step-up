import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'campagnes.dart';

/// « Notre CP n'est pas encore enregistré » : le serveur rédige le message, la personne le relit avant de l'envoyer.
class DemandeActivation extends ConsumerStatefulWidget {
  const DemandeActivation({super.key, this.genres = const ['auditoire'], this.etablissement = ''});

  /// Ce qui manque : 'auditoire' (le CP), 'universite' (l'établissement) ou 'stage' (son département des stages).
  final List<String> genres;
  final String etablissement;
  @override
  ConsumerState<DemandeActivation> createState() => _DemandeActivationState();
}

class _DemandeActivationState extends ConsumerState<DemandeActivation> {
  final _precision = TextEditingController();
  String _ouvert = '';
  Json _corps({bool apercu = false}) => {'kind': _ouvert, 'detail': _precision.text.trim(), if (widget.etablissement.isNotEmpty) 'university': widget.etablissement, if (apercu) 'preview': true};
  static String _nom(String g) => switch (g) { 'universite' => tr('Mon université n’est pas sur STEP-Up'), 'stage' => tr('Pas de représentant des stages'), _ => tr('Notre CP n’est pas enregistré') };
  String _message = '';
  String? _erreur;
  Timer? _attente;
  int _tour = 0;
  @override
  void dispose() {
    _attente?.cancel();
    _precision.dispose();
    super.dispose();
  }

  Future<void> _apercu() async {
    final n = ++_tour;
    try {
      final d = await ref.read(apiProvider).post('/campagnes/activation/', _corps(apercu: true)) as Json;
      if (mounted && n == _tour) setState(() => _message = texte(d['message']));
    } catch (e) {
      if (mounted && n == _tour) setState(() => _erreur = messageErreur(e));
    }
  }

  Future<void> _envoyer() async {
    setState(() => _erreur = null);
    try {
      await ref.read(apiProvider).post('/campagnes/activation/', _corps());
      if (!mounted) return;
      setState(() => _ouvert = '');
      ref.invalidate(activationsProvider);
      dire(context, tr('Message envoyé à la Coordination.'));
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, l = ref.watch(activationsProvider).value;
    if (l == null) return const SizedBox.shrink();
    final stage = !widget.genres.contains('auditoire');
    Json? derniere(String g) => l.where((x) => x['kind'] == g).firstOrNull;
    return Bloc(enfants: [
      TitrePartie(stage ? tr('Votre établissement n’est pas encore prêt sur STEP-Up ?') : tr('Votre CP n’est pas encore sur STEP-Up ?'), petit: true),
      for (final g in widget.genres)
        if (derniere(g) case final d? when d['status'] == 'open') Alerte([if (stage) _nom(g), tr('Message envoyé le {x} : la Coordination s’en occupe.', {'x': isole(jour(lireDate(d['created_at'])))})].join('\n'), ton: Ton.attente),
      if (widget.genres.any((g) => derniere(g)?['status'] != 'open')) ...[
        Text(tr('Prévenez la Coordination : un message est envoyé en votre nom, et vous serez prévenu(e) de la suite.'), style: context.corps.copyWith(color: c.ink2)),
        for (final g in widget.genres) if (derniere(g) case final d? when d['status'] == 'done') Text([tr('Demande précédente traitée le {x}.', {'x': isole(jour(lireDate(d['done_at'])))}), if (texte(d['note']).isNotEmpty) texte(d['note'])].join(' '), style: Textes.caption.copyWith(color: c.ink3)),
        if (_ouvert.isEmpty) ...[
          for (final g in widget.genres)
            if (derniere(g)?['status'] != 'open')
              Bouton(_nom(g), genre: Genre.secondaire, action: () {
                setState(() {
                  _ouvert = g;
                  _message = '';
                  _erreur = null;
                });
                _apercu();
              }),
        ] else ...[
          Champ(tr('Précision'), controle: _precision, facultatif: true, max: 400, indice: stage ? tr('Nom ou contact du responsable des stages') : tr('Nom ou téléphone du CP pressenti'), change: (_) {
            _attente?.cancel();
            _attente = Timer(const Duration(milliseconds: 600), _apercu);
          }),
          Text(tr('Message envoyé en votre nom').toUpperCase(), style: Textes.overline.copyWith(color: c.ink3)),
          Text(_message.isEmpty ? '…' : _message, style: context.corps.copyWith(color: c.ink)),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Bouton(tr('Envoyer à la Coordination'), action: _message.isEmpty ? null : _envoyer),
          Bouton(tr('Annuler'), genre: Genre.discret, action: () => setState(() => _ouvert = '')),
        ],
      ],
    ]);
  }
}
