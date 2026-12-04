import 'package:d_tracking_lab/core/email_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('email di un marketplace: numero dopo l\'etichetta, non il numero d\'ordine', () {
    final r = scanEmail(
      from: 'no-reply@vinted.it Vinted',
      subject: 'Il tuo ordine è stato spedito',
      plain: '''
Ciao! Il venditore ha spedito il tuo articolo.
Numero ordine: 98765432101
Corriere: BRT
Numero di tracking: 123456789012
Puoi seguire il pacco dall'app.
''',
    );
    expect(r.single.number, '123456789012');
    expect(r.single.carrierId, 'brt');
    expect(r.single.shop, 'Vinted');
    expect(r.single.sent, isFalse);
  });

  test('numero dentro un link di tracking (HTML)', () {
    final r = scanEmail(
      from: 'ebay@ebay.it',
      subject: 'Il tuo oggetto è in viaggio',
      html: '<p>Buone notizie!</p><a href="https://www.mybrt.it/it/mybrt/my-parcels/search?parcelNumber=084581085084&amp;x=1">Traccia</a>'
          '<img src="https://pixel.example.com/open?id=123456789987654321">',
    );
    expect(r.map((c) => c.number), ['084581085084']);
    expect(r.single.shop, 'eBay');
  });

  test('email da venditore: va tra gli spediti', () {
    final r = scanEmail(
      from: 'Subito <noreply@subito.it>',
      subject: 'Hai venduto! Spedisci l\'oggetto',
      plain: 'Stampa l\'etichetta e porta il pacco al punto di ritiro.\nCodice spedizione: RR123456789IT',
    );
    expect(r.single.number, 'RR123456789IT');
    expect(r.single.sent, isTrue);
    expect(r.single.carrierId, 'poste');
    expect(r.single.shop, 'Subito');
  });

  test('email senza spedizione: ignorata', () {
    expect(
        scanEmail(from: 'news@shop.it', subject: 'Sconti del weekend', plain: 'Codice sconto 12345678901234'),
        isEmpty);
  });

  test('senza etichetta: solo formati forti, non numeri d\'ordine', () {
    final r = scanEmail(
      from: 'info@negozio.it',
      subject: 'Spedizione in arrivo',
      plain: 'Ordine n. 202611240001234\nIl pacco UPS 1Z999AA10123456784 è partito.',
    );
    expect(r.map((c) => c.number), ['1Z999AA10123456784']);
    expect(r.single.carrierId, 'ups');
  });

  test('la ricerca Gmail contiene il periodo', () {
    expect(gmailQuery(30), startsWith('newer_than:30d'));
    expect(gmailQuery(30), isNot(contains('"')));
  });
}
