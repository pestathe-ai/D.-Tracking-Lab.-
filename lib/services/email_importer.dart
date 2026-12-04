import 'dart:convert';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/email_scan.dart';

class EmailImportException implements Exception {
  const EmailImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Legge le email di spedizione da Gmail (IMAP, sola lettura) con una
/// "password per le app" di Google. La password resta cifrata sul telefono.
class EmailImporter {
  static const _storage = FlutterSecureStorage();
  static const _kUser = 'mail_user';
  static const _kPass = 'mail_app_password';

  String? user;
  DateTime? lastScan;
  int lastAdded = 0;
  String? lastError;
  final Set<int> _seenUids = {};

  bool get connected => user != null && user!.isNotEmpty;

  Future<void> load() async {
    try {
      user = await _storage.read(key: _kUser);
    } catch (_) {
      user = null;
    }
    final p = await SharedPreferences.getInstance();
    lastScan = DateTime.tryParse(p.getString('mail_lastScan') ?? '');
    lastAdded = p.getInt('mail_lastAdded') ?? 0;
    lastError = p.getString('mail_lastError');
    _seenUids
      ..clear()
      ..addAll((jsonDecode(p.getString('mail_seen') ?? '[]') as List).map((e) => (e as num).toInt()));
  }

  Future<void> _saveState() async {
    final p = await SharedPreferences.getInstance();
    if (lastScan != null) await p.setString('mail_lastScan', lastScan!.toIso8601String());
    await p.setInt('mail_lastAdded', lastAdded);
    if (lastError == null) {
      await p.remove('mail_lastError');
    } else {
      await p.setString('mail_lastError', lastError!);
    }
    // Teniamo solo gli ultimi 500 messaggi già letti.
    final seen = _seenUids.toList()..sort();
    await p.setString('mail_seen', jsonEncode(seen.length > 500 ? seen.sublist(seen.length - 500) : seen));
  }

  /// Prova l'accesso e, se va bene, salva le credenziali.
  Future<void> connect(String email, String appPassword) async {
    final e = email.trim();
    final pass = appPassword.replaceAll(' ', '').trim();
    if (!e.contains('@')) throw const EmailImportException('Indirizzo email non valido.');
    if (pass.length < 16) {
      throw const EmailImportException(
          'La password per le app è di 16 lettere (es. "abcd efgh ijkl mnop").');
    }
    final client = await _open(e, pass);
    await _close(client);
    await _storage.write(key: _kUser, value: e);
    await _storage.write(key: _kPass, value: pass);
    user = e;
    lastError = null;
    _seenUids.clear();
    await _saveState();
  }

  Future<void> disconnect() async {
    await _storage.delete(key: _kUser);
    await _storage.delete(key: _kPass);
    user = null;
    lastScan = null;
    lastError = null;
    _seenUids.clear();
    final p = await SharedPreferences.getInstance();
    for (final k in ['mail_lastScan', 'mail_lastAdded', 'mail_lastError', 'mail_seen']) {
      await p.remove(k);
    }
  }

  Future<ImapClient> _open(String email, String pass) async {
    final client = ImapClient(isLogEnabled: false);
    try {
      await client.connectToServer('imap.gmail.com', 993, isSecure: true);
    } catch (_) {
      throw const EmailImportException('Non riesco a raggiungere Gmail: controlla la connessione.');
    }
    try {
      await client.login(email, pass);
    } catch (_) {
      await _close(client);
      throw const EmailImportException(
          'Accesso a Gmail non riuscito: controlla l\'indirizzo e la password per le app.');
    }
    return client;
  }

  Future<void> _close(ImapClient c) async {
    try {
      await c.logout();
    } catch (_) {}
    try {
      await c.disconnect();
    } catch (_) {}
  }

  /// Cerca le email di spedizione nuove. [days]: quanto indietro guardare.
  Future<List<EmailCandidate>> scan({int days = 21}) async {
    if (!connected) return const [];
    final pass = await _storage.read(key: _kPass);
    if (pass == null) throw const EmailImportException('Password non trovata: ricollega Gmail.');
    final client = await _open(user!, pass);
    final out = <EmailCandidate>[];
    try {
      await client.selectInbox();
      final res = await client.uidSearchMessages(searchCriteria: 'X-GM-RAW "${gmailQuery(days)}"');
      final uids = (res.matchingSequence?.toList() ?? const <int>[])
          .where((u) => !_seenUids.contains(u))
          .toList()
        ..sort();
      // Le più recenti per prime, al massimo 40 per volta.
      final batch = uids.reversed.take(40).toList();
      if (batch.isNotEmpty) {
        final fetched =
            await client.uidFetchMessages(MessageSequence.fromIds(batch, isUid: true), 'BODY.PEEK[]');
        for (final m in fetched.messages) {
          try {
            final date = m.decodeDate();
            out.addAll(scanEmail(
              from: [m.fromEmail ?? '', ...?m.from?.map((a) => a.personalName ?? '')].join(' '),
              subject: m.decodeSubject() ?? '',
              plain: m.decodeTextPlainPart(),
              html: m.decodeTextHtmlPart(),
            ).map((c) => c.withDate(date)));
          } catch (_) {
            // Un'email illeggibile non deve fermare le altre.
          }
          if (m.uid != null) _seenUids.add(m.uid!);
        }
        _seenUids.addAll(batch);
      }
      lastError = null;
    } on EmailImportException {
      rethrow;
    } catch (e) {
      lastError = 'Lettura delle email non riuscita. Riprova più tardi.';
      throw EmailImportException(lastError!);
    } finally {
      await _close(client);
      lastScan = DateTime.now();
      await _saveState();
    }
    return out;
  }

  Future<void> recordResult(int added) async {
    lastAdded = added;
    await _saveState();
  }
}
