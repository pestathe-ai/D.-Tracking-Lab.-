import 'package:d_tracking_lab/core/cleanup.dart';
import 'package:d_tracking_lab/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 4, 17);

Shipment ship(ShipStatus st, {DateTime? last}) => Shipment(
      id: 'x',
      number: 'N',
      carrierId: 'brt',
      createdAt: now,
      status: st,
      events: last == null ? const [] : [TrackEvent(time: last, description: 'evento')],
    );

void main() {
  test('consegnato da 5 giorni: archivio', () {
    expect(cleanupFor(ship(ShipStatus.delivered, last: DateTime(2026, 11, 29)), now: now),
        CleanupAction.archive);
  });
  test('consegnato oggi: resta', () {
    expect(cleanupFor(ship(ShipStatus.delivered, last: DateTime(2026, 12, 4, 9)), now: now),
        CleanupAction.keep);
  });
  test('in viaggio ieri: resta', () {
    expect(cleanupFor(ship(ShipStatus.inTransit, last: DateTime(2026, 12, 3)), now: now),
        CleanupAction.keep);
  });
  test('fermo da 40 giorni: archivio', () {
    expect(cleanupFor(ship(ShipStatus.inTransit, last: DateTime(2026, 10, 20)), now: now),
        CleanupAction.archive);
  });
  test('email vecchia e numero non trovato: scartato', () {
    expect(cleanupFor(ship(ShipStatus.notFound), emailDate: DateTime(2026, 11, 15), now: now),
        CleanupAction.discard);
  });
  test('email di ieri e numero non trovato: resta (forse appena spedito)', () {
    expect(cleanupFor(ship(ShipStatus.notFound), emailDate: DateTime(2026, 12, 3), now: now),
        CleanupAction.keep);
  });
  test('corriere non leggibile ed email di un mese fa: archivio', () {
    expect(cleanupFor(ship(ShipStatus.pending), emailDate: DateTime(2026, 11, 1), now: now),
        CleanupAction.archive);
  });
}
