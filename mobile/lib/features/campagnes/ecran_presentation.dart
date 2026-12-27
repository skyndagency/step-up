import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/lumiere.dart';

/// Nombre d'inscrits, et vrai si la campagne accepte encore des inscriptions.
typedef Suivi = ({int inscrits, bool ouverte});

/// QR code d'une campagne en plein écran, à présenter à une salle, avec le compteur en direct.
/// Écran clair et lumineux même en mode sombre : le code doit se lire de loin.
class EcranPresentation extends ConsumerStatefulWidget {
  const EcranPresentation({super.key, required this.titre, required this.lien, required this.code, required this.depart, required this.lire});
  final String titre, lien, code;
  final int depart;
  final Future<Suivi> Function() lire;
  @override
  ConsumerState<EcranPresentation> createState() => _EcranPresentationState();
}

class _EcranPresentationState extends ConsumerState<EcranPresentation> with PleineLumiere {
  static const _rythme = Duration(seconds: 5), _apresPanne = Duration(seconds: 15);
  late final AppLifecycleListener _retourVie;
  late int _n = widget.depart;
  bool _ouverte = true, _direct = true, _visible = true;
  DateTime? _lu;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    garderAllume(true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // Application en arrière-plan : aucune lecture, pour ménager les données et la batterie.
    _retourVie = AppLifecycleListener(onHide: () {
      _visible = false;
      _t?.cancel();
    }, onShow: () {
      _visible = true;
      _lire();
    });
    _lire();
  }

  @override
  void dispose() {
    _t?.cancel();
    _retourVie.dispose();
    garderAllume(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _lire() async {
    _t?.cancel();
    try {
      final s = await widget.lire();
      if (!mounted) return;
      setState(() {
        _n = s.inscrits;
        _ouverte = s.ouverte;
        _direct = true;
        _lu = DateTime.now();
      });
    } catch (_) {
      if (mounted) setState(() => _direct = false);
    }
    if (mounted && _visible) _t = Timer(_direct ? _rythme : _apresPanne, _lire);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    const c = Couleurs.clair;
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
            backgroundColor: c.paper,
            body: SafeArea(
                child: LayoutBuilder(builder: (context, b) {
              final large = b.maxWidth > b.maxHeight, cote = (large ? b.maxHeight - 32 : (b.maxWidth - 32).clamp(0, b.maxHeight * .52)).clamp(160, 640).toDouble();
              final qr = CodeQr(widget.lien, taille: cote);
              final textes = Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                Text(widget.titre, textAlign: TextAlign.center, style: Textes.title.copyWith(color: c.ink)),
                if (_ouverte) Text(tr('Scannez avec l’appareil photo de votre téléphone, ou entrez ce code dans STEP-Up'), textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: c.ink2)),
                FittedBox(child: Text(widget.code, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 34, height: 1.2, letterSpacing: 4, color: c.ink))),
                if (!_ouverte) Text(tr('Les inscriptions de cette campagne sont fermées.'), textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: c.err)),
                Semantics(
                    liveRegion: true,
                    label: tr('Inscrits : {n}', {'n': _n}),
                    excludeSemantics: true,
                    child: Column(children: [
                      Text('$_n', style: Textes.display.copyWith(fontSize: 56, height: 1.1, color: c.action)),
                      Text(tr('inscrits'), style: Textes.subtitle.copyWith(color: c.ink2)),
                    ])),
                Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: _direct ? c.ok : c.warn)),
                  Flexible(child: Text(_direct ? tr('Mis à jour en direct') : _lu == null ? tr('Compteur sans connexion') : tr('Sans connexion : compteur de {h}', {'h': sens(heure(_lu!))}), style: Textes.caption.copyWith(color: c.ink3))),
                ]),
              ]);
              return Stack(children: [
                Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: large ? Row(mainAxisSize: MainAxisSize.min, spacing: 24, children: [qr, Flexible(child: textes)]) : Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [const SizedBox(height: 32), qr, textes]))),
                PositionedDirectional(top: 0, end: 0, child: BoutonIcone('x', libelle: tr('Fermer'), couleur: c.ink2, action: () => Navigator.pop(context))),
              ]);
            }))));
  }
}
