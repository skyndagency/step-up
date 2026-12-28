import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/routes.dart';
import 'core/apparence.dart';
import 'core/avis.dart';
import 'core/config.dart';
import 'core/economie.dart';
import 'core/langue.dart';
import 'core/session.dart';
import 'design/bandeau_reseau.dart';
import 'design/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  verifierConfiguration();
  await initializeDateFormatting();
  await LangueNotifier.demarrer();
  await EconomieNotifier.demarrer();
  await ApparenceNotifier.demarrer();
  // Images décodées : 100 Mo par défaut, trop pour un téléphone à 1 Go de mémoire.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 48 * 1024 * 1024;
  runApp(const ProviderScope(child: AppStepUp()));
}

class AppStepUp extends ConsumerWidget {
  const AppStepUp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final langue = ref.watch(langueProvider);
    ref.watch(avisProvider.select((_) => 0)); // notifications du téléphone : suivent la session
    return MaterialApp.router(
      title: 'STEP-Up',
      scaffoldMessengerKey: messager,
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: ref.watch(apparenceProvider),
      locale: Locale(langue),
      supportedLocales: const [Locale('fr'), Locale('en'), Locale('ar'), Locale('zh')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      routerConfig: ref.watch(routeurProvider),
      // Les textes viennent de `tr` : un changement de langue reconstruit tous les écrans.
      builder: (_, enfant) => KeyedSubtree(key: ValueKey(langue), child: BandeauReseau(enfant: enfant!)),
    );
  }
}
