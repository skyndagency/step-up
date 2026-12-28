import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/envoi.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/reference.dart';
import '../../../core/session.dart';
import '../../../design/composants.dart';
import '../../../design/formulaire.dart';
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import 'gestion.dart';

enum Sorte { ligne, zone, nombre, date, heure, liste, segments, coche, universite, note }

/// Une case d'un formulaire de la gestion des points. [cle] : nom envoyé au serveur.
class Case {
  const Case(this.cle, this.libelle, {this.sorte = Sorte.ligne, this.aide, this.indice = '', this.choix = const {}, this.facultatif = false, this.negatif = false, this.max, this.si});

  /// Texte d'explication, sans saisie.
  const Case.note(this.libelle, {this.si}) : cle = '', sorte = Sorte.note, aide = null, indice = '', choix = const {}, facultatif = true, negatif = false, max = null;
  final String cle, libelle, indice;
  final Sorte sorte;
  final String? aide;
  final Map<String, String> choix;
  final bool facultatif, negatif;
  final int? max;

  /// Case affichée et envoyée seulement dans ce cas.
  final bool Function(Json v)? si;
}

/// Formulaire plein écran : vérifie les cases, envoie, montre les erreurs du serveur sous chaque case. Se ferme avec vrai si c'est enregistré.
class FormulaireGestion extends ConsumerStatefulWidget {
  const FormulaireGestion({super.key, required this.titre, required this.cases, required this.initial, required this.oui, required this.envoi, this.fait, this.dit, this.resultat, this.resume});
  final String titre, oui;
  final List<Case> cases;
  final Json initial;
  final Future<dynamic> Function(Api api, Json corps) envoi;

  /// Relit le serveur quand la réponse s'est perdue : l'élément a-t-il été enregistré ?
  final Future<bool> Function(Api api, Json corps)? fait;
  final String? dit;
  final String Function(Json r)? resultat;

  /// Phrase calculée avec la saisie en cours.
  final String? Function(Json v)? resume;
  @override
  ConsumerState<FormulaireGestion> createState() => _FormulaireGestionState();
}

class _FormulaireGestionState extends ConsumerState<FormulaireGestion> {
  late final Json _v = {for (final c in widget.cases) if (c.cle.isNotEmpty) c.cle: _depart(c)};
  late final String _debut = '$_v';
  late final _t = {for (final c in widget.cases) if (const {Sorte.ligne, Sorte.zone, Sorte.nombre}.contains(c.sorte)) c.cle: TextEditingController(text: texte(_v[c.cle]))};
  Map<String, String> _erreurs = const {};
  String? _erreur;
  bool _envoi = false;

  Object? _depart(Case c) {
    final v = widget.initial[c.cle];
    return switch (c.sorte) { Sorte.coche => v == true, Sorte.date => texte(v).split('T').first, Sorte.heure => texte(v).length >= 5 ? texte(v).substring(0, 5) : '', _ => texte(v) };
  }

  @override
  void initState() {
    super.initState();
    _debut;
  }

  @override
  void dispose() {
    for (final t in _t.values) {
      t.dispose();
    }
    super.dispose();
  }

  Iterable<Case> get _vues => widget.cases.where((c) => c.si?.call(_v) ?? true);
  int? _lu(String s) => int.tryParse(s.replaceAll(RegExp(r'[\s\u00a0\u202f]'), ''));

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final fautes = <String, String>{}, corps = <String, dynamic>{};
    for (final c in _vues) {
      if (c.cle.isEmpty) continue;
      final v = _v[c.cle];
      if (c.sorte == Sorte.nombre) {
        final n = _lu('$v'.replaceFirst('+', ''));
        if ('$v'.trim().isEmpty ? !c.facultatif : n == null || n < 0 && !c.negatif) fautes[c.cle] = tr('Indiquez un nombre entier.');
        corps[c.cle] = n;
      } else {
        if (v == '' && !c.facultatif && c.sorte != Sorte.universite) fautes[c.cle] = tr('À compléter.');
        corps[c.cle] = v == '' && (c.sorte == Sorte.date || c.sorte == Sorte.heure) ? null : v;
      }
    }
    if (fautes.isNotEmpty) {
      return setState(() {
        _erreurs = fautes;
        _erreur = tr('Corrigez les champs signalés.');
      });
    }
    setState(() {
      _erreurs = const {};
      _erreur = null;
      _envoi = true;
    });
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    Object? r;
    try {
      if (widget.fait == null) {
        r = await widget.envoi(api, corps);
      } else {
        await envoyer(() async => r = await widget.envoi(api, corps), fait: () => widget.fait!(api, corps));
      }
    } on ErreurApi catch (e) {
      k.invalidate(gestionProvider);
      if (!mounted) return;
      final connues = {for (final c in _vues) c.cle};
      return setState(() {
        _envoi = false;
        _erreurs = {for (final x in e.champs.entries) if (connues.contains(x.key)) x.key: tr(x.value)};
        _erreur = messageEnvoi(e);
      });
    }
    k.invalidate(gestionProvider);
    if (!mounted) return;
    final m = r is Map && widget.resultat != null ? widget.resultat!(objet(r)) : widget.dit;
    if (m != null) dire(context, m);
    Navigator.of(context).pop(true);
  }

  void _mettre(String cle, Object? v) => setState(() => _v[cle] = v);

  Widget _case(Case c) {
    final v = _v[c.cle], erreur = _erreurs[c.cle];
    switch (c.sorte) {
      case Sorte.note:
        return Text(c.libelle, style: context.corps.copyWith(color: context.c.ink2));
      case Sorte.coche:
        return Coche(c.libelle, valeur: v == true, change: (x) => _mettre(c.cle, x));
      case Sorte.segments:
        return ChoixSegments(libelle: c.libelle, options: c.choix, valeur: '$v', erreur: erreur, colonnes: c.choix.values.any((x) => x.length > 22) ? 1 : 2, change: (x) => _mettre(c.cle, x));
      case Sorte.liste:
        return ChampListe(c.libelle, valeur: c.choix['$v'] ?? '', facultatif: c.facultatif, erreur: erreur, choix: [for (final e in c.choix.entries) Choix(e.key, e.value)], change: (x) => _mettre(c.cle, x.valeur));
      case Sorte.universite:
        return _ChampUniversite(c, valeur: '$v', erreur: erreur, change: (x) => _mettre(c.cle, x));
      case Sorte.date:
        final n = DateTime.now(), d = DateTime.tryParse('$v'), min = DateTime(n.year - 1, n.month, n.day);
        return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: ChampDate(c.facultatif ? '${c.libelle} (${tr('facultatif')})' : c.libelle, valeur: '$v', min: d != null && d.isBefore(min) ? d : min, max: DateTime(n.year + 6, 12, 31), initiale: n, erreur: erreur, change: (x) => _mettre(c.cle, x))),
          if (v != '' && c.facultatif) BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': c.libelle}), couleur: context.c.ink3, action: () => _mettre(c.cle, '')),
        ]);
      case Sorte.heure:
        return Rangee(
            icone: 'clock',
            titre: c.libelle,
            detail: v == '' ? tr('Choisir une heure') : sens('$v'),
            action: () async {
              final p = '$v'.split(':'), h = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(p.first) ?? 9, minute: int.tryParse(p.last) ?? 0), builder: (x, w) => MediaQuery(data: MediaQuery.of(x).copyWith(alwaysUse24HourFormat: true), child: w!));
              if (h != null && mounted) _mettre(c.cle, '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}');
            });
      case Sorte.ligne || Sorte.zone || Sorte.nombre:
        return Champ(c.libelle,
            controle: _t[c.cle]!,
            indice: c.indice,
            aide: c.aide,
            erreur: erreur,
            facultatif: c.facultatif,
            max: c.max,
            lignes: c.sorte == Sorte.zone ? 4 : 1,
            clavier: c.sorte == Sorte.nombre ? TextInputType.numberWithOptions(signed: c.negatif) : null,
            capitales: c.cle == 'matricule' ? TextCapitalization.characters : TextCapitalization.sentences,
            change: (x) => _mettre(c.cle, x));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final resume = widget.resume?.call(_v);
    return EcranFormulaire(
        titre: widget.titre,
        modifie: () => '$_v' != _debut,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(widget.oui, icone: 'check', action: _enregistrer)],
        enfants: [for (final c in _vues) KeyedSubtree(key: ValueKey('c-${c.cle}-${c.libelle}'), child: _case(c)), if (resume != null) Alerte(resume)]);
  }
}

/// Pour quels étudiants : STEP-Up choisit l'université ; une coordination travaille pour la sienne.
class _ChampUniversite extends ConsumerWidget {
  const _ChampUniversite(this.c, {required this.valeur, required this.change, this.erreur});
  final Case c;
  final String valeur;
  final String? erreur;
  final ValueChanged<String> change;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(agentProvider).value;
    if (g == null) return const SizedBox.shrink();
    if (!g.stepup) return Text('${tr('Pour les étudiants de :')} ${g.universite.isEmpty ? tr('Tout STEP-Up') : isole(g.universite)}', style: Textes.bodyStrong.copyWith(color: context.c.ink));
    final noms = {for (final u in objet(ref.watch(gestionProvider('${racineGestion}focaux/')).value)['universites'] as List? ?? const []) '$u', if (valeur.isNotEmpty) valeur}.toList()..sort();
    final tous = c.indice.isEmpty ? tr('Tous les étudiants de STEP-Up') : c.indice;
    return ChampListe(c.libelle, valeur: valeur.isEmpty ? tous : valeur, erreur: erreur, choix: [Choix('', tous), for (final n in noms) Choix(n, n)], change: (x) => change(x.valeur));
  }
}

Case caseUniversite({String vide = '', bool Function(Json v)? si}) => Case('universite', tr('Pour quels étudiants'), sorte: Sorte.universite, indice: vide, si: si);

/// Création à la réponse perdue : l'élément est-il apparu dans la liste ?
Future<bool> Function(Api, Json) dansLaListe(String chemin, List<Json> avant, {String titre = 'titre', List<Json> Function(Object? d) lire = liste}) {
  final connus = {for (final x in avant) x['id']};
  return (api, corps) async => lire(await api.get(chemin)).any((x) => !connus.contains(x['id']) && texte(x[titre]) == texte(corps[titre]));
}
