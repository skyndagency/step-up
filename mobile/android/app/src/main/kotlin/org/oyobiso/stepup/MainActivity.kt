package org.oyobiso.stepup

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.provider.CalendarContract
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Rubrique des notifications dans les réglages du téléphone. Même nom que « channel_id » côté serveur (notifications/push.py).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(NotificationChannel("nouvelles", "STEP-Up", NotificationManager.IMPORTANCE_HIGH))
        }
        // Ouvre l'agenda du téléphone sur un événement prérempli (lib/core/telephone.dart). Aucune autorisation : la personne enregistre elle-même.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.oyobiso.stepup/agenda").setMethodCallHandler { appel, reponse ->
            if (appel.method == "proteger") {
                // Bulletin de vote, pièce d'identité : ni capture, ni enregistrement, ni aperçu dans les applications récentes.
                if (appel.argument<Boolean>("oui") == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                reponse.success(null)
                return@setMethodCallHandler
            }
            if (appel.method == "allumer") {
                // Écran gardé allumé pendant le contrôle des entrées ou la présentation d'un QR code.
                if (appel.argument<Boolean>("oui") == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                reponse.success(null)
                return@setMethodCallHandler
            }
            if (appel.method != "ajouter") {
                reponse.notImplemented()
                return@setMethodCallHandler
            }
            val evenement = Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                .putExtra(CalendarContract.Events.TITLE, appel.argument<String>("titre"))
                .putExtra(CalendarContract.Events.EVENT_LOCATION, appel.argument<String>("lieu"))
                .putExtra(CalendarContract.Events.DESCRIPTION, appel.argument<String>("note"))
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, appel.argument<Number>("debut")?.toLong() ?: 0L)
                .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, appel.argument<Number>("fin")?.toLong() ?: 0L)
            try {
                startActivity(evenement)
                reponse.success(null)
            } catch (e: ActivityNotFoundException) {
                reponse.error("agenda_absent", null, null)
            }
        }
    }
}
