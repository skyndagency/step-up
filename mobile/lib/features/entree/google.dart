import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/services.dart';
import '../../core/session.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

/// « G » officiel : ses couleurs ne changent pas.
const _g = '<svg viewBox="0 0 48 48" xmlns="http://www.w3.org/2000/svg"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/></svg>';

/// « Continuer avec Google ». Absent tant que le serveur ne le propose pas. Un nouveau compte passe ensuite par « Complétez votre inscription ».
class BoutonGoogle extends ConsumerStatefulWidget {
  const BoutonGoogle({super.key, this.garder = true, required this.erreur});
  final bool garder;

  /// null : un nouvel essai commence.
  final ValueChanged<String?> erreur;
  @override
  ConsumerState<BoutonGoogle> createState() => _BoutonGoogleState();
}

class _BoutonGoogleState extends ConsumerState<BoutonGoogle> {
  bool _envoi = false;

  Future<void> _entrer(String serveur) async {
    if (_envoi) return;
    setState(() => _envoi = true);
    widget.erreur(null);
    final session = ref.read(sessionProvider.notifier);
    try {
      final jeton = await ref.read(googleProvider)(serveur);
      if (jeton != null) await session.connecterGoogle(jeton, garder: widget.garder);
    } on ErreurApi catch (e) {
      if (mounted) widget.erreur(tr(e.message));
    } catch (_) {
      if (mounted) widget.erreur(tr('Google ne répond pas sur ce téléphone. Connectez-vous avec votre e-mail et votre mot de passe.'));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serveur = ref.watch(servicesProvider).value?.google ?? '', c = context.c;
    if (serveur.isEmpty) return const SizedBox.shrink();
    return OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), foregroundColor: c.ink, side: BorderSide(color: c.lineControl), shape: RoundedRectangleBorder(borderRadius: rayon)),
      onPressed: _envoi ? null : () => _entrer(serveur),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [
        _envoi ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : ExcludeSemantics(child: SvgPicture.string(_g, width: 20, height: 20)),
        Flexible(child: Text(tr('Continuer avec Google'), style: Textes.label.copyWith(color: c.ink))),
      ]),
    );
  }
}
