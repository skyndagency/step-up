import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show SnackBar, SnackBarAction, Text;
import 'package:shared_preferences/shared_preferences.dart';

import '../app/routes.dart';
import '../features/notifications/notifications.dart';
import 'api.dart';
import 'langue.dart';
import 'reseau.dart';
import 'services.dart';
import 'session.dart';

/// [absent] : le serveur ne propose pas les notifications du téléphone. [refuse] : la personne ou Android les bloque.
enum EtatAvis { absent, eteint, refuse, actif }

/// Notifications du téléphone. Elles ne s'activent que si la personne le demande, puis suivent son compte :
/// à la déconnexion, le téléphone ne reçoit plus rien.
class AvisNotifier extends Notifier<EtatAvis> {
  static const _voulu = 'avis', _abonne = 'avis.abonne';
  Pousse get _p => ref.read(pousseProvider);

  /// Une étape à la fois : une déconnexion attend la fin d'un abonnement, et inversement.
  Future<void> _file = Future.value();
  bool _ecoute = false;

  /// Lien touché avant que le compte soit ouvert.
  String? _lien;

  @override
  EtatAvis build() {
    // null : la session n'est pas encore connue. 0 : personne n'est connecté.
    ref.listen(sessionProvider.select((s) => s.hasValue ? s.value?.id ?? 0 : null), (_, id) {
      if (id != null) _suivre(id);
    }, fireImmediately: true);
    ref.listen(sessionProvider, (_, _) => _reprendre());
    // Démarrage sans réseau : nouvelle tentative au retour de la connexion.
    ref.listen(retourProvider, (_, _) {
      if (state == EtatAvis.absent && ref.read(moiProvider) != null) _suivre(ref.read(moiProvider)!.id);
    });
    return EtatAvis.absent;
  }

  Future<T> _apres<T>(Future<T> Function() f) {
    final r = _file.then((_) => f());
    _file = r.then<void>((_) {}, onError: (_) {});
    return r;
  }

  void _suivre(int id) {
    _apres<void>(() async {
      if (!ref.mounted) return;
      final prefs = await SharedPreferences.getInstance();
      if (id == 0 && prefs.getBool(_abonne) != true) {
        state = EtatAvis.absent;
        return;
      }
      final c = (await lireServices(ref.read(apiProvider))).firebase;
      if (c.isEmpty) {
        state = EtatAvis.absent;
        return;
      }
      await _p.demarrer(c);
      if (id == 0) {
        state = EtatAvis.absent;
        await _p.oublier();
        await prefs.setBool(_abonne, false);
        return;
      }
      _ecouter();
      if (prefs.getBool(_voulu) == true && await _p.permis()) {
        await _abonner(prefs);
      } else {
        state = EtatAvis.eteint;
      }
    }).then<void>((_) {}, onError: (_) {}); // Sans réseau ou sans services Google : la cloche de l'application suffit.
  }

  Future<void> _abonner(SharedPreferences prefs) async {
    final jeton = await _p.jeton();
    if (jeton == null) throw const ErreurApi('Ce téléphone ne permet pas les notifications.');
    // Noté avant l'envoi : si la réponse se perd, la déconnexion effacera quand même ce jeton.
    await prefs.setBool(_abonne, true);
    await ref.read(apiProvider).post('/notifications/devices/', {'token': jeton, 'platform': 'android'});
    state = EtatAvis.actif;
  }

  /// Demande l'autorisation du téléphone, puis l'abonne au compte connecté.
  Future<void> activer() => _apres(() async {
        if (!await _p.autoriser()) {
          state = EtatAvis.refuse;
          return;
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_voulu, true);
        await _abonner(prefs);
      });

  Future<void> couper() => _apres(() async {
        await _p.oublier();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_voulu, false);
        await prefs.setBool(_abonne, false);
        state = EtatAvis.eteint;
      });

  void _ecouter() {
    if (_ecoute) return;
    _ecoute = true;
    final l = [
      _p.jetons.listen((_) {
        if (state == EtatAvis.actif) _apres(() async => _abonner(await SharedPreferences.getInstance())).ignore();
      }),
      _p.recues.listen((x) {
        ref.invalidate(notificationsProvider);
        messager.currentState?.showSnackBar(SnackBar(content: Text(x.$1), action: SnackBarAction(label: tr('Voir'), onPressed: () => ouvrir(x.$2))));
      }),
      _p.touchees.listen(ouvrir),
    ];
    ref.onDispose(() {
      for (final s in l) {
        s.cancel();
      }
    });
    _p.premiere().then((x) {
      if (x != null && ref.mounted) ouvrir(x, demarrage: true);
    }, onError: (_) {});
  }

  void _reprendre() {
    if (_lien case final x?) ouvrir(x, demarrage: true);
  }

  /// Ouvre la page d'une notification touchée. Une page réservée au site mène à la liste des notifications.
  void ouvrir(String lien, {bool demarrage = false}) {
    final u = ref.read(moiProvider);
    if (u == null || !u.profilComplet) {
      _lien = lien;
      return;
    }
    _lien = null;
    ref.invalidate(notificationsProvider);
    var vers = adresseDe(lien, u) ?? R.notifications;
    if (vers != R.accueil && !accessible(u, vers)) vers = R.notifications;
    final r = ref.read(routeurProvider);
    if (vers == R.accueil) {
      r.go(vers);
    } else if (demarrage) {
      // L'application s'ouvre : le routeur choisit la page au lieu de l'accueil.
      ref.read(liensProvider).garder(vers);
      r.refresh();
    } else {
      r.push<void>(vers);
    }
  }
}

final avisProvider = NotifierProvider<AvisNotifier, EtatAvis>(AvisNotifier.new);
