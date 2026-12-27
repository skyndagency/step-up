import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

/// Vue de l'appareil photo qui lit les QR codes. Remplacée dans les essais automatiques.
final appareilProvider = Provider<Widget Function(ValueChanged<String> lu)>((_) => (lu) => _Appareil(lu));

class _Appareil extends StatefulWidget {
  const _Appareil(this.lu);
  final ValueChanged<String> lu;
  @override
  State<_Appareil> createState() => _AppareilState();
}

class _AppareilState extends State<_Appareil> {
  final _c = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  late final AppLifecycleListener _vie;

  @override
  void initState() {
    super.initState();
    // Sans autorisation, rien à arrêter : la demande elle-même met l'application en pause un instant.
    _vie = AppLifecycleListener(onInactive: () {
      if (_c.value.hasCameraPermission) _c.stop().ignore();
    }, onResume: () {
      if (_c.value.hasCameraPermission) _c.start().ignore();
    });
  }

  @override
  void dispose() {
    _vie.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        MobileScanner(
            controller: _c,
            onDetect: (b) {
              final v = b.barcodes.map((x) => x.rawValue ?? '').where((x) => x.isNotEmpty).firstOrNull;
              if (v != null) widget.lu(v);
            },
            placeholderBuilder: (_) => const ColoredBox(color: Colors.black),
            errorBuilder: (_, e) => ColoredBox(
                color: Colors.black,
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
                          Text(
                              e.errorCode == MobileScannerErrorCode.permissionDenied
                                  ? tr('STEP-Up n’a pas accès à l’appareil photo. Autorisez-le dans les réglages du téléphone, ou saisissez les codes à la main.')
                                  : tr('L’appareil photo ne répond pas. Réessayez, ou saisissez les codes à la main.'),
                              textAlign: TextAlign.center,
                              style: Textes.bodyStrong.copyWith(color: Colors.white)),
                          Bouton(tr('Réessayer'), petit: true, genre: Genre.secondaire, action: () => _c.start()),
                        ]))))),
        // Repère : le lecteur voit toute l'image, le cadre aide seulement à viser.
        ValueListenableBuilder(valueListenable: _c, builder: (_, e, cadre) => e.error == null ? cadre! : const SizedBox(), child: IgnorePointer(child: Center(child: FractionallySizedBox(widthFactor: .62, child: AspectRatio(aspectRatio: 1, child: DecoratedBox(decoration: BoxDecoration(borderRadius: rayonGrand, border: Border.all(color: Colors.white70, width: 3)))))))),
        PositionedDirectional(
            end: 8,
            bottom: 8,
            child: ValueListenableBuilder(
                valueListenable: _c,
                builder: (_, e, _) => e.torchState == TorchState.unavailable || e.error != null || !e.isRunning
                    ? const SizedBox()
                    : Material(color: Colors.black54, shape: const CircleBorder(), child: BoutonIcone('sun', libelle: e.torchState == TorchState.on ? tr('Éteindre la lampe') : tr('Allumer la lampe'), couleur: e.torchState == TorchState.on ? Couleurs.nuit.brandYellow : Colors.white, action: _c.toggleTorch)))),
      ]);
}
