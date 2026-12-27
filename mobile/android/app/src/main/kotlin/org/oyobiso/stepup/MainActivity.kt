package org.oyobiso.stepup

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.CalendarContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Ouvre l'agenda du téléphone sur un événement prérempli (lib/core/telephone.dart). Aucune autorisation : la personne enregistre elle-même.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.oyobiso.stepup/agenda").setMethodCallHandler { appel, reponse ->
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
