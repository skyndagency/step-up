import '../../core/api.dart';

/// Entretien ou convocation fixé par une entreprise. L'étudiant le consulte seulement.
class RendezVous {
  RendezVous(this.j);
  final Json j;
  String _t(Object? v) => '${v ?? ''}'.trim();
  Map get _lieu => j['lieu'] as Map? ?? const {};
  String get id => _t(j['id']);
  String get candidatureId => _t(j['application_id']);
  String get reference => _t(j['ref']);
  int get numero => (j['srv'] as num?)?.toInt() ?? 0;

  /// Nom du candidat ; lu par la Coordination.
  String get etudiant => _t(j['student']);
  String get entreprise => _t(j['entreprise']);
  String get offre => _t(j['offer']);
  String get jour => _t(j['date']);
  String get de => _t(j['start']);
  String get a => _t(j['end']);
  String get note => _t(j['note']);
  String get motif => _t(j['cancel_motif']);
  bool get convocation => j['kind'] == 'convocation';
  bool get visio => j['mode'] == 'visio';
  bool get annule => j['status'] == 'annule';
  String get lien => _t(_lieu['lien']);
  String get adresse => [_t(_lieu['adresse']), _t(_lieu['salle'])].where((s) => s.isNotEmpty).join(' · ');
  String get contact => _t(_lieu['contact']);
  String get telephone => _t(_lieu['contact_tel']);

  /// Sur place, l'heure écrite par l'entreprise est celle du lieu, donc celle du téléphone. À distance, c'est l'heure de Kinshasa (UTC+1).
  DateTime? _instant(String h) => DateTime.tryParse('${jour}T$h${visio ? ':00+01:00' : ''}')?.toLocal();
  DateTime get debut => _instant(de) ?? DateTime(1970);
  DateTime get fin => _instant(a) ?? debut;

  /// À venir jusqu'à la fin de la journée, comme sur le site : un rendez-vous peut se prolonger.
  bool aVenir([DateTime? maintenant]) {
    final f = fin;
    return !annule && DateTime(f.year, f.month, f.day + 1).isAfter(maintenant ?? DateTime.now());
  }
}

/// Fichier d'agenda (.ics), pour les appareils où l'application ne peut pas ouvrir l'agenda.
String fichierAgenda({required String id, required String titre, required DateTime debut, required DateTime fin, String lieu = '', String note = '', DateTime? cree}) {
  String deux(int n) => '$n'.padLeft(2, '0');
  String d(DateTime x) => '${x.year}${deux(x.month)}${deux(x.day)}T${deux(x.hour)}${deux(x.minute)}00';
  String net(String s) => s.replaceAllMapped(RegExp(r'[\\;,]'), (m) => '\\${m[0]}').replaceAll('\r', '').replaceAll('\n', r'\n');
  return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//STEP-Up//Agenda//FR', 'BEGIN:VEVENT', 'UID:$id@stepup.oyobiso.org', 'DTSTAMP:${d((cree ?? DateTime.now()).toUtc())}Z',
    'DTSTART:${d(debut)}', 'DTEND:${d(fin)}', 'SUMMARY:${net(titre)}', 'LOCATION:${net(lieu)}', 'DESCRIPTION:${net(note)}', 'END:VEVENT', 'END:VCALENDAR', ''].join('\r\n');
}
