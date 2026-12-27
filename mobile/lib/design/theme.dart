import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'jetons.dart';

class _Jetons extends ThemeExtension<_Jetons> {
  const _Jetons(this.c);
  final Couleurs c;
  @override
  _Jetons copyWith() => this;
  @override
  _Jetons lerp(_Jetons? o, double t) => t < .5 ? this : o ?? this;
}

extension Charte on BuildContext {
  /// Couleurs du mode courant. Aucune couleur n'est écrite à la main dans un écran.
  Couleurs get c => Theme.of(this).extension<_Jetons>()!.c;
  bool get nuit => Theme.of(this).brightness == Brightness.dark;

  /// Texte courant : un peu plus gras la nuit, pour rester lisible.
  TextStyle get corps => nuit ? Textes.bodyStrong : Textes.body;

  /// Animations coupées si le téléphone demande de les réduire.
  Duration duree(int ms) => MediaQuery.disableAnimationsOf(this) ? Duration.zero : Duration(milliseconds: ms);
}

const rayon = BorderRadius.all(Radius.circular(4)), rayonGrand = BorderRadius.all(Radius.circular(8));
const courbe = Cubic(.2, .75, .1, 1);

ThemeData theme(Brightness b) {
  final c = b == Brightness.dark ? Couleurs.nuit : Couleurs.clair;
  final cs = ColorScheme(brightness: b, primary: c.brandIndigo, onPrimary: c.onBrand, secondary: c.action, onSecondary: c.onBrand, error: c.err, onError: c.onBrand, surface: c.bg, onSurface: c.ink);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    brightness: b,
    scaffoldBackgroundColor: c.bg,
    fontFamily: 'InterTight',
    extensions: [_Jetons(c)],
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.action),
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.action, selectionColor: c.wash, selectionHandleColor: c.action),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.brandNight, contentTextStyle: Textes.bodyStrong.copyWith(color: c.onBrand), behavior: SnackBarBehavior.floating, elevation: 0, shape: const RoundedRectangleBorder(borderRadius: rayon)),
    datePickerTheme: DatePickerThemeData(backgroundColor: c.surface, elevation: 0, shape: const RoundedRectangleBorder(borderRadius: rayonGrand)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface, modalBarrierColor: c.scrim, elevation: 0, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(8)))),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder(), TargetPlatform.iOS: CupertinoPageTransitionsBuilder()}),
  );
}

SystemUiOverlayStyle barres(BuildContext context, {bool surMarque = false}) => SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: surMarque || context.nuit ? Brightness.light : Brightness.dark,
      statusBarBrightness: surMarque || context.nuit ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: context.c.surface,
      systemNavigationBarIconBrightness: context.nuit ? Brightness.light : Brightness.dark,
    );
