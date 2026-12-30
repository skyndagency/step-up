// Fichier généré par outils/ressources.mjs depuis docs/mobile/design-system/tokens.json : ne pas modifier à la main.
import 'package:flutter/widgets.dart';

/// Couleurs du système de design, pour un mode (clair ou nuit).
class Couleurs {
  const Couleurs({required this.brandIndigo, required this.brandNight, required this.brandYellow, required this.brandBlue, required this.onBrand, required this.onBrand2, required this.bg, required this.surface, required this.surfaceMuted, required this.wash, required this.line, required this.lineControl, required this.lineStrong, required this.ink, required this.ink2, required this.ink3, required this.ink4, required this.action, required this.actionPressed, required this.focus, required this.ok, required this.okBg, required this.warn, required this.warnBg, required this.err, required this.errBg, required this.dangerFill, required this.scrim, required this.paper, required this.ton, required this.surTon, required this.dangerTon, required this.surDangerTon});
  final Color brandIndigo;
  final Color brandNight;
  final Color brandYellow;
  final Color brandBlue;
  final Color onBrand;
  final Color onBrand2;
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color wash;
  final Color line;
  final Color lineControl;
  final Color lineStrong;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color ink4;
  final Color action;
  final Color actionPressed;
  final Color focus;
  final Color ok;
  final Color okBg;
  final Color warn;
  final Color warnBg;
  final Color err;
  final Color errBg;
  final Color dangerFill;
  final Color scrim;
  final Color paper;

  /// Boutons teintés : action utile, action risquée.
  final Color ton;
  final Color surTon;
  final Color dangerTon;
  final Color surDangerTon;

  static const clair = Couleurs(
    ton: Color(0xFFE4E5FF),
    surTon: Color(0xFF2A1A9E),
    dangerTon: Color(0xFFFFE1E4),
    surDangerTon: Color(0xFF96182B),
    brandIndigo: Color(0xFF533AFD),
    brandNight: Color(0xFF182659),
    brandYellow: Color(0xFFF7C918),
    brandBlue: Color(0xFF1F7AE0),
    onBrand: Color(0xFFFFFFFF),
    onBrand2: Color(0xFFD6D9FC),
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF8FAFD),
    wash: Color(0xFFE8E9FF),
    line: Color(0xFFE5EDF5),
    lineControl: Color(0xFF7F90AB),
    lineStrong: Color(0xFFD6D9FC),
    ink: Color(0xFF061B31),
    ink2: Color(0xFF50617A),
    ink3: Color(0xFF64748D),
    ink4: Color(0xFF839BC8),
    action: Color(0xFF533AFD),
    actionPressed: Color(0xFF7389FF),
    focus: Color(0xFF533AFD),
    ok: Color(0xFF0F7B4F),
    okBg: Color(0xFFE3F4EC),
    warn: Color(0xFF8A5A00),
    warnBg: Color(0xFFFFF4D6),
    err: Color(0xFFC0273B),
    errBg: Color(0xFFFDE8EB),
    dangerFill: Color(0xFFC0273B),
    scrim: Color(0x7A061B31),
    paper: Color(0xFFFFFFFF),
  );
  static const nuit = Couleurs(
    ton: Color(0xFF263A78),
    surTon: Color(0xFFDFE0FF),
    dangerTon: Color(0xFF5C1F2B),
    surDangerTon: Color(0xFFFFD9DD),
    brandIndigo: Color(0xFF533AFD),
    brandNight: Color(0xFF182659),
    brandYellow: Color(0xFFF7C918),
    brandBlue: Color(0xFF1F7AE0),
    onBrand: Color(0xFFFFFFFF),
    onBrand2: Color(0xFFD6D9FC),
    bg: Color(0xFF061B31),
    surface: Color(0xFF0B2440),
    surfaceMuted: Color(0xFF0A2139),
    wash: Color(0xFF1B2A66),
    line: Color(0xFF24406A),
    lineControl: Color(0xFF5F7AA8),
    lineStrong: Color(0xFF33478A),
    ink: Color(0xFFF1F5FA),
    ink2: Color(0xFFD5DEEB),
    ink3: Color(0xFFBAC8DD),
    ink4: Color(0xFFA3B6DA),
    action: Color(0xFF9AABFF),
    actionPressed: Color(0xFFB9C4FF),
    focus: Color(0xFF9AABFF),
    ok: Color(0xFF6FE0AD),
    okBg: Color(0xFF0F3A2B),
    warn: Color(0xFFF5CD7A),
    warnBg: Color(0xFF3A2F0B),
    err: Color(0xFFFF9AA8),
    errBg: Color(0xFF3F1420),
    dangerFill: Color(0xFFC4313F),
    scrim: Color(0x99000000),
    paper: Color(0xFFFFFFFF),
  );
}

/// Styles de texte (sans couleur).
abstract final class Textes {
  static const display = TextStyle(fontFamily: 'InterTight', fontSize: 32, height: 36 / 32, fontWeight: FontWeight.w300, letterSpacing: -0.64, leadingDistribution: TextLeadingDistribution.even);
  static const titleLg = TextStyle(fontFamily: 'InterTight', fontSize: 24, height: 30 / 24, fontWeight: FontWeight.w300, letterSpacing: -0.24, leadingDistribution: TextLeadingDistribution.even);
  static const title = TextStyle(fontFamily: 'InterTight', fontSize: 20, height: 26 / 20, fontWeight: FontWeight.w400, letterSpacing: -0.1, leadingDistribution: TextLeadingDistribution.even);
  static const subtitle = TextStyle(fontFamily: 'InterTight', fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
  static const body = TextStyle(fontFamily: 'InterTight', fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w300, leadingDistribution: TextLeadingDistribution.even);
  static const bodyStrong = TextStyle(fontFamily: 'InterTight', fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
  static const label = TextStyle(fontFamily: 'InterTight', fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
  static const caption = TextStyle(fontFamily: 'InterTight', fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
  static const overline = TextStyle(fontFamily: 'InterTight', fontSize: 11, height: 14 / 11, fontWeight: FontWeight.w500, letterSpacing: 0.88, leadingDistribution: TextLeadingDistribution.even);
  static const matricule = TextStyle(fontFamily: 'RobotoMono', fontSize: 16, height: 20 / 16, fontWeight: FontWeight.w400, letterSpacing: 0.8, leadingDistribution: TextLeadingDistribution.even);
}
