import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/store.dart';
import '../services/track17.dart';
import 'place_picker.dart';
import 'style.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final ShipmentStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _key;
  bool _checking = false;
  String? _keyInfo;
  final _mailUser = TextEditingController();
  final _mailPass = TextEditingController();
  bool _mailBusy = false;
  String? _mailInfo;

  @override
  void initState() {
    super.initState();
    _key = TextEditingController(text: widget.store.apiKey);
  }

  @override
  void dispose() {
    _key.dispose();
    _mailUser.dispose();
    _mailPass.dispose();
    super.dispose();
  }

  Future<void> _connectMail() async {
    setState(() {
      _mailBusy = true;
      _mailInfo = null;
    });
    try {
      await widget.store.mail.connect(_mailUser.text, _mailPass.text);
      _mailPass.clear();
      final n = await widget.store.importFromEmail();
      _mailInfo = widget.store.mail.lastError ??
          (n == 0
              ? 'Collegato. Nessuna nuova email di spedizione nelle ultime 2 settimane.'
              : 'Collegato. Aggiunti $n pacchi dalle email.');
    } catch (e) {
      _mailInfo = e.toString();
    }
    if (mounted) setState(() => _mailBusy = false);
  }

  Future<void> _scanMailNow() async {
    setState(() => _mailBusy = true);
    final n = await widget.store.importFromEmail();
    _mailInfo = widget.store.mail.lastError ??
        (n == 0 ? 'Nessuna nuova email di spedizione.' : 'Aggiunti $n pacchi dalle email.');
    if (mounted) setState(() => _mailBusy = false);
  }

  Widget _mailSection(ThemeData theme, TextStyle? muted) {
    final mail = widget.store.mail;
    if (mail.connected) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.mark_email_read_outlined),
              const SizedBox(width: 10),
              Expanded(child: Text('Collegato a ${mail.user}', style: theme.textTheme.titleSmall)),
            ]),
            const SizedBox(height: 6),
            Text(
              mail.lastScan == null
                  ? 'Mai controllato.'
                  : 'Ultimo controllo: ${formatWhen(mail.lastScan!)}. Si ricontrolla quando apri l\'app '
                      '(al massimo ogni 15 minuti) e quando tiri giù la lista.',
              style: muted,
            ),
            if (mail.lastError != null) ...[
              const SizedBox(height: 6),
              Text(mail.lastError!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _mailBusy ? null : _scanMailNow,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(_mailBusy ? 'Cerco…' : 'Controlla ora'),
              ),
              TextButton(
                onPressed: _mailBusy
                    ? null
                    : () async {
                        await mail.disconnect();
                        setState(() => _mailInfo = 'Gmail scollegato. La password è stata cancellata dal telefono.');
                      },
                child: const Text('Scollega'),
              ),
            ]),
            if (_mailInfo != null) ...[
              const SizedBox(height: 8),
              Text(_mailInfo!, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'L\'app legge solo le email di spedizione (Vinted, eBay, Subito, Amazon, negozi) '
            'e aggiunge da sola i pacchi con negozio e corriere. Non modifica né invia nulla.\n\n'
            'Come fare (una volta sola):\n'
            '1. Attiva la verifica in due passaggi sul tuo account Google, se non c\'è già.\n'
            '2. Apri "Password per le app", scrivi un nome (es. D. Tracking lab) e tocca Crea.\n'
            '3. Copia la password di 16 lettere e incollala qui sotto.',
            style: muted?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://myaccount.google.com/apppasswords'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Apri "Password per le app" di Google'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _mailUser,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Indirizzo Gmail',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _mailPass,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Password per le app (16 lettere)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.key_rounded),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _mailBusy ? null : _connectMail,
            icon: const Icon(Icons.link_rounded),
            label: Text(_mailBusy ? 'Collego e cerco…' : 'Collega e cerca i pacchi'),
          ),
          if (_mailInfo != null) ...[
            const SizedBox(height: 8),
            Text(_mailInfo!, style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }

  Future<void> _saveAndCheck() async {
    final key = _key.text.trim();
    await widget.store.setApiKey(key);
    if (key.isEmpty) {
      setState(() => _keyInfo = 'Chiave rimossa: l\'app usa solo la lettura gratuita delle pagine.');
      return;
    }
    setState(() {
      _checking = true;
      _keyInfo = null;
    });
    try {
      final q = await Track17Client(key).quota();
      _keyInfo = 'Chiave valida: ${q.remaining} spedizioni rimaste su ${q.total}.';
    } catch (e) {
      _keyInfo = 'Verifica non riuscita: $e';
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text(t,
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Impostazioni')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            section('Come si aggiornano i pacchi'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Gratis e senza account: per BRT, DPD (consegnato da BRT), InPost, Poste, SDA e Amazon l\'app chiede '
                'lo stato direttamente ai servizi pubblici del corriere e ti mostra qui stato e passaggi. '
                'Si aggiorna quando apri l\'app (al massimo ogni 30 minuti) o quando tiri giù la lista.\n'
                'Alcuni corrieri (DHL, UPS, GLS) vietano la lettura automatica del loro sito: '
                'per loro puoi aprire la pagina dentro l\'app o usare la chiave 17TRACK qui sotto.',
                style: muted,
              ),
            ),
            SwitchListTile(
              title: const Text('Proponi i codici copiati'),
              subtitle: const Text(
                  'All\'apertura controlla gli appunti e ti propone di aggiungere il numero copiato.'),
              value: widget.store.checkClipboard,
              onChanged: (v) => widget.store.setCheckClipboard(v),
            ),
            section('Luoghi di consegna'),
            if (widget.store.places.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text('Nessun luogo ancora. Scegline uno quando aggiungi o modifichi un pacco.',
                    style: muted),
              ),
            for (final p in widget.store.places)
              ListTile(
                leading: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => pickPlaceColor(context, widget.store, p),
                  child: CircleAvatar(radius: 14, backgroundColor: placeColor(widget.store.placeColorIndex(p))),
                ),
                title: Text(p),
                subtitle: const Text('Tocca il pallino per cambiare colore'),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'rename') {
                      final n = await askPlaceName(context, initial: p, title: 'Rinomina luogo');
                      if (n != null) await widget.store.renamePlace(p, n);
                    } else if (v == 'remove') {
                      await widget.store.removePlace(p);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Rinomina')),
                    PopupMenuItem(value: 'remove', child: Text('Elimina')),
                  ],
                ),
              ),
            section('Pacchi dalle email (Gmail)'),
            _mailSection(theme, muted),
            section('Scorciatoie dalle altre app'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                '• Tieni premuto sul numero di tracking in qualsiasi app, poi scegli '
                '"Aggiungi a D. Tracking lab" nel menu (a volte è sotto i tre puntini).\n'
                '• Da un\'email o da un\'app di un negozio: Condividi → D. Tracking lab.\n'
                'Se arrivi da un\'app di un negozio (Amazon, Zalando, Shein, Temu…) o da un\'email '
                'di conferma, il negozio viene riconosciuto da solo.',
                style: muted?.copyWith(height: 1.5),
              ),
            ),
            section('Precisione extra (facoltativa)'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Se un corriere non si legge bene, puoi aggiungere una chiave gratuita di 17TRACK: '
                'le prime 200 spedizioni sono gratis, poi il servizio è a pagamento. '
                'Quando le spedizioni finiscono, l\'app torna da sola alla lettura gratuita.',
                style: muted,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: TextField(
                controller: _key,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Chiave 17TRACK (facoltativa)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  FilledButton(
                    onPressed: _checking ? null : _saveAndCheck,
                    child: Text(_checking ? 'Verifico…' : 'Salva e verifica'),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => launchUrl(Uri.parse('https://www.17track.net/en/api'),
                        mode: LaunchMode.externalApplication),
                    child: const Text('Crea una chiave'),
                  ),
                ],
              ),
            ),
            if (_keyInfo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text(_keyInfo!, style: theme.textTheme.bodyMedium),
              ),
            const SizedBox(height: 32),
            Center(child: Text('D. Tracking lab · versione 0.7.1', style: muted)),
            const SizedBox(height: 4),
            Center(child: Text('un\'app Dom Studio', style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }
}
