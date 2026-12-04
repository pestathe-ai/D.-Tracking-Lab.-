/// Regole per tenere pulita la lista: cosa archiviare o scartare.
/// Solo Dart puro: testabile.
library;

import 'models.dart';

enum CleanupAction { keep, archive, discard }

/// [emailDate]: data dell'email da cui è stato importato (se importato).
CleanupAction cleanupFor(Shipment s, {DateTime? emailDate, DateTime? now}) {
  now ??= DateTime.now();
  final last = s.latest?.time;
  // Consegnato da più di 2 giorni.
  if (s.status == ShipStatus.delivered &&
      (last ?? s.lastChecked ?? now).isBefore(now.subtract(const Duration(days: 2)))) {
    return CleanupAction.archive;
  }
  // Il corriere dice che non c'è più traccia.
  if (s.status == ShipStatus.expired) return CleanupAction.archive;
  // Nessun aggiornamento da oltre 30 giorni.
  if (last != null && last.isBefore(now.subtract(const Duration(days: 30)))) {
    return CleanupAction.archive;
  }
  if (emailDate != null) {
    final age = now.difference(emailDate).inDays;
    // Email vecchia e il corriere non trova il numero: probabilmente scaduto o non è un tracking.
    if (s.status == ShipStatus.notFound && age > 10) return CleanupAction.discard;
    // Email vecchia e nessuna informazione leggibile: in archivio.
    if (s.events.isEmpty && age > 21) return CleanupAction.archive;
  }
  return CleanupAction.keep;
}
