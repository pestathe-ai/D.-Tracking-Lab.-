/// Riconosce le email di spedizione (Vinted, eBay, Subito, Amazon, negozi…)
/// e ne ricava numero di tracking, corriere, negozio e direzione.
/// Solo Dart puro: testabile senza telefono né rete.
library;

import 'carriers.dart';
import 'extract.dart';
import 'shops.dart';
import 'sources_parse.dart';

class EmailCandidate {
  const EmailCandidate({
    required this.number,
    required this.carrierId,
    this.shop,
    this.sent = false,
    this.date,
  });

  final String number;
  final String carrierId;
  final String? shop;

  /// Email da venditore ("hai venduto", "spedisci l'articolo"): pacco spedito da te.
  final bool sent;

  /// Data dell'email (per capire se il pacco è vecchio).
  final DateTime? date;

  EmailCandidate withDate(DateTime? d) =>
      EmailCandidate(number: number, carrierId: carrierId, shop: shop, sent: sent, date: d);
}

/// Ricerca Gmail (X-GM-RAW) per trovare le email di spedizione recenti.
String gmailQuery(int days) =>
    'newer_than:${days}d (tracking OR tracciamento OR traccia OR spedito OR spedita OR spedizione '
    'OR shipped OR inviato OR corriere OR consegna)';

final _shippingWords = RegExp(
    r'tracking|tracciamento|traccia|tracciabilit|spedit[oa]|spedizione|in viaggio|in arrivo|'
    r'corriere|shipped|shipment|lettera di vettura|segnacollo|codice (del )?pacco',
    caseSensitive: false);

final _sellerWords = RegExp(
    r"hai venduto|venduto!|spedisci (l'|il tuo |l’)?(articolo|oggetto|pacco)|prepara il pacco|"
    r"etichetta (di spedizione|prepagata)|stampa l'etichetta|consegna il pacco al punto|"
    r"porta il pacco",
    caseSensitive: false);

/// Parole che indicano un numero d'ordine, non di spedizione.
final _orderWords = RegExp(
    r'ordine|order|transazione|transaction|fattura|invoice|riferimento|annuncio|oggetto n|'
    r'item|articolo n|codice cliente|telefono|iban|importo|totale',
    caseSensitive: false);

final _trackingLabel = RegExp(
    r'(numero|codice|n\.|nr\.?)?\s*(di\s+)?(tracking|tracciamento|spedizione|monitoraggio|'
    r'lettera di vettura|segnacollo)|tracking\s*(number|id|code|n)',
    caseSensitive: false);

/// Link che portano a una pagina di tracking.
final _url = RegExp(r'''https?://[^\s"'<>()]+''');
final _trackingUrl = RegExp(r'track|tracc|spediz|parcel|suivi|sendungsverfolgung|ricerca-spedizioni',
    caseSensitive: false);

/// Parametri (o percorsi) di quei link che contengono il numero.
final _linkParam = RegExp(
    r'(?:[?&#](?:tracking[_-]?(?:number|id|code)?|tracknum|trknbr|nums?|number|parcel[_-]?number|'
    r'nspediz|codice|codiceSpedizione|match|tracking-id|brtcode)=|/risultati-spedizioni/|/tracking/|/parcel/)'
    r'([A-Za-z0-9]{8,30})',
    caseSensitive: false);

/// Analizza un'email. Restituisce i pacchi trovati (di solito uno).
List<EmailCandidate> scanEmail({
  required String from,
  required String subject,
  String? plain,
  String? html,
}) {
  final body = (plain != null && plain.trim().length > 40)
      ? plain
      : (html != null ? htmlToText(html) : (plain ?? ''));
  final all = '$subject\n$body';
  if (!_shippingWords.hasMatch(all)) return const [];

  final found = <String>[];
  void add(String raw) {
    final n = normalizeNumber(raw);
    if (n.length < 8 || found.contains(n)) return;
    if (!RegExp(r'\d').hasMatch(n) || RegExp(r'^(\d)\1+$').hasMatch(n)) return;
    found.add(n);
  }

  // 1) Numeri nei link di tracking (il segnale più affidabile).
  for (final u in _url.allMatches('${html ?? ''}\n$body')) {
    final link = u.group(0)!.replaceAll('&amp;', '&');
    if (!_trackingUrl.hasMatch(link)) continue;
    for (final m in _linkParam.allMatches(link)) {
      final v = m.group(1)!;
      if (RegExp(r'\d').allMatches(v).length >= 6) add(v);
    }
  }

  // 2) Numeri vicini a un'etichetta "numero di tracking", "codice spedizione"…
  final lines = all.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  for (var i = 0; i < lines.length; i++) {
    if (!_trackingLabel.hasMatch(lines[i])) continue;
    final window = [lines[i], if (i + 1 < lines.length) lines[i + 1]].join(' ');
    // Solo la parte subito dopo l'etichetta, per non prendere numeri d'ordine.
    final label = _trackingLabel.firstMatch(window)!;
    final after = window.substring(label.end);
    for (final n in extractTrackingNumbers(after)) {
      final pos = normalizeNumber(after).indexOf(n);
      final upTo = pos < 0 ? after : _prefixBefore(after, n);
      // Tra etichetta e numero non devono esserci parole d'ordine, né troppo testo.
      if (_orderWords.hasMatch(upTo) || upTo.length > 40) continue;
      add(n);
    }
  }

  // 3) Altrimenti: numeri con un formato di corriere noto, lontani da parole d'ordine.
  if (found.isEmpty) {
    for (final line in lines) {
      if (_orderWords.hasMatch(line)) continue;
      for (final n in extractTrackingNumbers(line)) {
        final strong = RegExp(r'[A-Z]').hasMatch(n) || n.length >= 12;
        if (strong && detectCarriers(n).isNotEmpty) add(n);
      }
    }
  }

  if (found.isEmpty) return const [];
  final shop = detectShop(text: '$from\n$subject\n$body');
  final sent = _sellerWords.hasMatch(all);
  return [
    for (final n in found.take(3))
      EmailCandidate(
        number: n,
        carrierId: () {
          final c = detectCarriers(n, context: all);
          return c.isEmpty ? 'other' : c.first.id;
        }(),
        shop: shop,
        sent: sent,
      ),
  ];
}

/// Il testo di [text] che precede il numero [n] (confrontando senza spazi).
String _prefixBefore(String text, String n) {
  final upper = text.toUpperCase();
  for (var i = 0; i < upper.length; i++) {
    if (normalizeNumber(upper.substring(i)).startsWith(n)) return text.substring(0, i);
  }
  return text;
}
