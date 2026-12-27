import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/langue.dart';
import '../core/lecture.dart';
import '../core/reseau.dart';
import '../features/messages/file_envoi.dart';
import '../features/scanner/sans_reseau.dart';
import 'composants.dart';
import 'jetons.dart';
import 'theme.dart';

/// Bandeau du bas, visible seulement hors ligne : date des données affichées, messages en attente, nouvel essai.
/// L'application redemande elle-même au serveur toutes les 20 secondes, et au retour au premier plan.
class BandeauReseau extends ConsumerStatefulWidget {
  const BandeauReseau({super.key, required this.enfant});
  final Widget enfant;
  @override
  ConsumerState<BandeauReseau> createState() => _BandeauReseauState();
}

class _BandeauReseauState extends ConsumerState<BandeauReseau> {
  Timer? _minuteur;
  bool _essai = false;
  late final AppLifecycleListener _vie;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onHide: _arreter, onResume: () {
      _regler();
      _essayer();
    });
  }

  @override
  void dispose() {
    _vie.dispose();
    _minuteur?.cancel();
    super.dispose();
  }

  void _arreter() {
    _minuteur?.cancel();
    _minuteur = null;
  }

  /// Tant que le réseau manque ou qu'un message attend, un essai toutes les 20 secondes.
  void _regler() {
    final attend = ref.read(fileMessagesProvider).value?.any((m) => m.erreur.isEmpty) ?? false, entrees = ref.read(entreesLocalesProvider).attente.any((e) => e.erreur.isEmpty);
    ref.read(reseauProvider).coupe || attend || entrees ? _minuteur ??= Timer.periodic(const Duration(seconds: 20), (_) => _essayer()) : _arreter();
  }

  void _essayer() {
    if (ref.read(reseauProvider).coupe) {
      ref.read(reseauProvider.notifier).verifier();
      return;
    }
    ref.read(fileMessagesProvider.notifier).partir();
    if (ref.read(entreesLocalesProvider).attente.isNotEmpty) ref.read(entreesLocalesProvider.notifier).partir();
  }

  Future<void> _reessayer() async {
    setState(() => _essai = true);
    await ref.read(reseauProvider.notifier).verifier();
    if (mounted) setState(() => _essai = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final etat = ref.watch(reseauProvider), n = ref.watch(fileMessagesProvider).value?.length ?? 0, entrees = ref.watch(entreesLocalesProvider.select((e) => e.attente.length));
    _regler();
    // Le clavier ouvert garde toute la place pour la saisie. La forme de l'arbre ne change pas : l'écran garde son état.
    final montre = etat.coupe && MediaQuery.viewInsetsOf(context).bottom == 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: MediaQuery.removePadding(context: context, removeBottom: montre, child: widget.enfant)),
      if (montre) _bande(context, etat.depuis, n, entrees),
    ]);
  }

  Widget _bande(BuildContext context, DateTime? depuis, int n, int entrees) {
    final c = context.c;
    return Semantics(
        liveRegion: true,
        child: Material(
            color: c.warnBg,
            child: SafeArea(
                top: false,
                child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
                    child: Row(children: [
                      Expanded(
                          child: Text([
                        depuis == null ? tr('Hors ligne') : DateUtils.isSameDay(depuis, DateTime.now()) ? tr('Hors ligne · données de {x}', {'x': heure(depuis)}) : tr('Hors ligne · données du {x}', {'x': '${jour(depuis)} · ${heure(depuis)}'}),
                        if (n > 0) tr('{n} message(s) en attente', {'n': n}),
                        if (entrees > 0) tr('{n} entrée(s) à envoyer', {'n': entrees}),
                      ].join('\n'), style: Textes.caption.copyWith(color: c.warn))),
                      Bouton(_essai ? tr('Un instant…') : tr('Réessayer'), petit: true, genre: Genre.discret, action: _essai ? null : _reessayer),
                    ])))));
  }
}
