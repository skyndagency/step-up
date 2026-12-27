import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _economie = false;

/// Mode « Économie de données » : l'image d'une carte attend que la personne ouvre l'élément.
class EconomieNotifier extends Notifier<bool> {
  @override
  bool build() => _economie;

  Future<void> choisir(bool v) async {
    state = _economie = v;
    await (await SharedPreferences.getInstance()).setBool('economie', v);
  }

  static Future<void> demarrer() async => _economie = (await SharedPreferences.getInstance()).getBool('economie') ?? false;
}

final economieProvider = NotifierProvider<EconomieNotifier, bool>(EconomieNotifier.new);
