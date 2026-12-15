// ============================================================================
// FILE: lib/frontend/dialogs/competitor_registration_dialog.dart
// ROLE: 3-stopenjski pogovorni čarovnik za digitalno prijavo in urejanje
//       tekmovalca:
//       1. Osnovni podatki, preverjanje identitete in soglasje zakonitega
//          zastopnika za mladoletne (< 18 let na datum tekmovanja).
//       2. Digitalna Izjava o lastni odgovornosti (kBesediloIzjaveOdgovornosti)
//          s podpisnim platnom SignaturePadWidget ali potrditvijo papirnega podpisa.
//       3. Tehnični pregled motorne žage in opreme (20 točk kPreglednica2Tocke,
//          skupina žage, število matic, osebna prva pomoč).
// LAYER & APP: SK-Evidenca, Frontend (Dialog)
// INBOUND CONNECTIONS:
//   - lib/frontend/screens/home_screen.dart (NovaTekmaZaslon._dodajTekmovalcaDigitalno)
//   - lib/frontend/screens/vnos_tab.dart (ZavihekVnos._odpriRegistracijskiDialog za nov vnos ali urejanje obstoječega tekmovalca)
// OUTBOUND CONNECTIONS:
//   - lib/backend/models.dart (Tekmovalec, TehnicniPregledZage; primerjaj z Tekmovalec.jeMladoletenNaDatum)
//   - lib/backend/pravilnik_presets.dart (KategorijaTekmovalca, VrstaDokumenta, kBesediloIzjaveOdgovornosti, kPreglednica2Tocke)
//   - lib/frontend/widgets/tactical_widgets.dart (TacticalStatusBadge, SignaturePadWidget)
// CROSS-APP LINKS:
//   - Izvoženi Tekmovalec (skupinaZage, steviloMatic, imaPrvoPomoc, izjavaPodpisana,
//     blokiranNastop) se prek GET /api/tekmovalci prenese v ZGS-Sodnik za terensko
//     opozarjanje in pravila ocenjevanja (npr. časovna meja Zaseka glede na skupino žage).
// ============================================================================
//**************
// lib/frontend/dialogs/competitor_registration_dialog.dart *
// Popolnoma digitalna prijava in urejanje tekmovalca v 3 korakih: *
// 1. Osnovni podatki & preverjanje identitete (+ mladoletni zastopnik) *
// 2. Digitalna Izjava o lastni odgovornosti s podpisnim platnom *
// 3. Tehnični pregled motorne žage in opreme (Preglednica 2) *
//**************

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../backend/models.dart';
import '../../backend/pravilnik_presets.dart';
import '../widgets/tactical_widgets.dart';

// Pogovorni dialog vrne sestavljen/posodobljen objekt Tekmovalec preko Navigator.pop(context, rezultat),
// ali null ob preklicu. Obstojeci rezultati disciplin in zapisniki se ob urejanju ohranijo.
class CompetitorRegistrationDialog extends StatefulWidget {
  final Tekmovalec? obstojeci;
  final DateTime datumTekme;
  final KonfiguracijaTekmovanja konfiguracija;
  final List<Tekmovalec> obstojeciTekmovalci;
  final int predlaganaStartnaSt;

  const CompetitorRegistrationDialog({
    super.key,
    this.obstojeci,
    required this.datumTekme,
    required this.konfiguracija,
    required this.obstojeciTekmovalci,
    required this.predlaganaStartnaSt,
  });

  @override
  State<CompetitorRegistrationDialog> createState() => _CompetitorRegistrationDialogState();
}

class _CompetitorRegistrationDialogState extends State<CompetitorRegistrationDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Korak 1: Osnovni podatki in identiteta
  late TextEditingController _imeC;
  late TextEditingController _priimekC;
  late TextEditingController _startnaStC;
  late TextEditingController _ekipaC;
  late TextEditingController _emailC;
  late TextEditingController _iceC;
  late TextEditingController _docNumberC;
  late TextEditingController _popisovalecC;
  late TextEditingController _zastopnikImeC;

  late KategorijaTekmovalca _kategorija;
  DateTime? _datumRojstva;
  late VrstaDokumenta _vrstaDokumenta;
  bool _identitetaPreverjena = false;
  DateTime? _casPreverjanja;
  bool _soglasjeZastopnika = false;
  String _podpisZastopnikaBase64 = '';

  // Korak 2: Digitalna izjava o odgovornosti
  bool _potrjenoBranjeIzjave = false;
  bool _podpisanoFizicno = false;
  String _podpisIzjaveBase64 = '';
  DateTime? _casPodpisaIzjave;
  bool _blokiranNastop = false;

  // Korak 3: Tehnični pregled motorne žage (Preglednica 2)
  late TehnicniPregledZage _tehnicni;
  late TextEditingController _modelZageC;
  late TextEditingController _komisarC;
  late TextEditingController _opombaTehC;
  TextEditingController? _ekipaFieldCtrl;
  VoidCallback? _ekipaFieldListener;
  String? _napakaVnosa;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    final t = widget.obstojeci;

    _imeC = TextEditingController(text: t?.ime ?? '');
    _priimekC = TextEditingController(text: t?.priimek ?? '');
    _startnaStC = TextEditingController(
      text: (t != null && t.startnaSt > 0 ? t.startnaSt : widget.predlaganaStartnaSt).toString(),
    );
    _ekipaC = TextEditingController(text: t?.ekipa ?? '');
    _emailC = TextEditingController(text: t?.email ?? '');
    _iceC = TextEditingController(text: t?.iceTelefon ?? '');
    _docNumberC = TextEditingController(text: t?.stevilkaDokumenta ?? '');
    _popisovalecC = TextEditingController(text: t?.imePopisovalca ?? '');
    _zastopnikImeC = TextEditingController(text: t?.imeZastopnika ?? '');

    _kategorija = t?.kategorija ?? KategorijaTekmovalca.domaciClan;
    _datumRojstva = t?.datumRojstva;
    _vrstaDokumenta = t?.vrstaDokumenta ?? VrstaDokumenta.osebnaIzkaznica;
    _identitetaPreverjena = t?.identitetaPreverjena ?? false;
    _casPreverjanja = t?.casPreverjanjaIdentitete;
    _soglasjeZastopnika = t?.soglasjeZastopnika ?? false;
    _podpisZastopnikaBase64 = t?.podpisZastopnikaBase64 ?? '';

    _potrjenoBranjeIzjave = t?.izjavaPodpisana ?? false;
    _podpisIzjaveBase64 = t?.podpisIzjaveBase64 ?? '';
    _casPodpisaIzjave = t?.casPodpisaIzjave;
    _podpisanoFizicno = (t?.izjavaPodpisana ?? false) && _podpisIzjaveBase64.isEmpty;
    _blokiranNastop = t?.blokiranNastop ?? false;

    final srcTeh = t?.tehnicniPregled;
    _tehnicni = srcTeh != null
        ? TehnicniPregledZage(
            skupinaZage: srcTeh.skupinaZage,
            modelZage: srcTeh.modelZage,
            steviloMatic: srcTeh.steviloMatic,
            imaPrvoPomoc: srcTeh.imaPrvoPomoc,
            tockePregleda: List<bool>.from(srcTeh.tockePregleda),
            pregledovalec: srcTeh.pregledovalec,
            casPregleda: srcTeh.casPregleda,
            opomba: srcTeh.opomba,
          )
        : TehnicniPregledZage();
    _modelZageC = TextEditingController(text: _tehnicni.modelZage);
    _komisarC = TextEditingController(text: _tehnicni.pregledovalec);
    _opombaTehC = TextEditingController(text: _tehnicni.opomba);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _imeC.dispose();
    _priimekC.dispose();
    _startnaStC.dispose();
    _ekipaC.dispose();
    _emailC.dispose();
    _iceC.dispose();
    _docNumberC.dispose();
    _popisovalecC.dispose();
    _zastopnikImeC.dispose();
    _modelZageC.dispose();
    _komisarC.dispose();
    _opombaTehC.dispose();
    if (_ekipaFieldCtrl != null && _ekipaFieldListener != null) {
      _ekipaFieldCtrl!.removeListener(_ekipaFieldListener!);
    }
    super.dispose();
  }

  // Izračuna, ali je tekmovalec na dan tekmovanja (widget.datumTekme) mladoleten (< 18 let).
  // Ekvivalentna domenska logika kot Tekmovalec.jeMladoletenNaDatum(datumTekme) v models.dart;
  // če datum rojstva ni vpisan, uporabi kategorijo KategorijaTekmovalca.mladi.
  bool get _jeMladoleten =>
      Tekmovalec.jeMladoleten(_datumRojstva, _kategorija, widget.datumTekme);

  // Izjava velja, če je potrjeno branje in obstaja bodisi digitalni PNG podpis ali fizični podpis na papirju.
  bool get _izjavaVeljavna =>
      _potrjenoBranjeIzjave && (_podpisIzjaveBase64.isNotEmpty || _podpisanoFizicno);

  // Poišče vse proste štartne številke (brez trenutnega tekmovalca) in naključno izžreba eno.
  void _izzrebajProstoStevilko() {
    final zasedene = widget.obstojeciTekmovalci
        .where((e) => e.id != widget.obstojeci?.id)
        .map((e) => e.startnaSt)
        .toSet();
    final maxMeja = max(widget.obstojeciTekmovalci.length + 10, 40);
    final proste = <int>[];
    for (int i = 1; i <= maxMeja; i++) {
      if (!zasedene.contains(i)) proste.add(i);
    }
    if (proste.isNotEmpty) {
      final izbrana = proste[Random().nextInt(proste.length)];
      setState(() => _startnaStC.text = izbrana.toString());
    }
  }

  // Validira obvezna polja (ime, priimek, za mladoletne tudi ime in soglasje zakonitega zastopnika),
  // zapiše meta podatke tehničnega pregleda ter vrne posodobljen Tekmovalec z ohranjenimi točkami in zapisniki.
  void _shraniInZapri() {
    final ime = _imeC.text.trim();
    final priimek = _priimekC.text.trim();
    if (ime.isEmpty || priimek.isEmpty) {
      _tabCtrl.animateTo(0);
      setState(() => _napakaVnosa = 'Ime in priimek sta obvezna podatka.');
      return;
    }

    if (_jeMladoleten && (!_soglasjeZastopnika || _zastopnikImeC.text.trim().isEmpty)) {
      _tabCtrl.animateTo(0);
      setState(() => _napakaVnosa = 'Za mladoletnega tekmovalca sta obvezna ime in soglasje zakonitega zastopnika!');
      return;
    }
    if (_napakaVnosa != null) {
      setState(() => _napakaVnosa = null);
    }

    _tehnicni.modelZage = _modelZageC.text.trim();
    _tehnicni.pregledovalec = _komisarC.text.trim();
    _tehnicni.opomba = _opombaTehC.text.trim();
    if (_tehnicni.vseTockeOk && _tehnicni.casPregleda == null) {
      _tehnicni.casPregleda = DateTime.now();
    }

    final st = int.tryParse(_startnaStC.text.trim()) ?? widget.predlaganaStartnaSt;
    final obst = widget.obstojeci;
    final rezultat = Tekmovalec(
      id: obst?.id ?? '${DateTime.now().microsecondsSinceEpoch}',
      startnaSt: st,
      ime: ime,
      priimek: priimek,
      ekipa: _ekipaC.text.trim(),
      kategorija: _kategorija,
      datumRojstva: _datumRojstva,
      email: _emailC.text.trim(),
      iceTelefon: _iceC.text.trim(),
      vrstaDokumenta: _vrstaDokumenta,
      stevilkaDokumenta: _docNumberC.text.trim(),
      identitetaPreverjena: _identitetaPreverjena,
      imePopisovalca: _popisovalecC.text.trim(),
      casPreverjanjaIdentitete: _identitetaPreverjena ? (_casPreverjanja ?? DateTime.now()) : null,
      soglasjeZastopnika: _soglasjeZastopnika,
      imeZastopnika: _zastopnikImeC.text.trim(),
      podpisZastopnikaBase64: _podpisZastopnikaBase64,
      izjavaPodpisana: _izjavaVeljavna,
      podpisIzjaveBase64: _podpisIzjaveBase64,
      casPodpisaIzjave: _izjavaVeljavna ? (_casPodpisaIzjave ?? DateTime.now()) : null,
      blokiranNastop: _blokiranNastop,
      tehnicniPregled: _tehnicni,
      obrLetve: obst?.obrLetve ?? 0,
      kombRez: obst?.kombRez ?? 0,
      precRez: obst?.precRez ?? 0,
      zasek: obst?.zasek ?? 0,
      klescenje: obst?.klescenje ?? 0,
      balon: obst?.balon ?? 0,
      casObrLetve: obst?.casObrLetve ?? 0.0,
      casKombRez: obst?.casKombRez ?? 0.0,
      casPrecRez: obst?.casPrecRez ?? 0.0,
      casZasek: obst?.casZasek ?? 0.0,
      casKlescenje: obst?.casKlescenje ?? 0.0,
      casBalon: obst?.casBalon ?? 0.0,
      ocenaTezeHlodaKg: obst?.ocenaTezeHlodaKg,
      izgubljenoObracanjeLetve: obst?.izgubljenoObracanjeLetve ?? false,
      razlogIzgubeObrLetve: obst?.razlogIzgubeObrLetve ?? '',
      zapisniki: obst?.zapisniki,
    );
    Navigator.pop(context, rezultat);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final obstojeceEkipe = widget.obstojeciTekmovalci
        .map((e) => e.ekipa.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 760),
        child: Column(
          children: [
            // Zgornja glava registracijskega dialoga
            Container(
              padding: const EdgeInsets.fromLTRB(22, 16, 16, 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.assignment_ind_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.obstojeci == null
                              ? 'Digitalna prijava tekmovalca'
                              : 'Urejanje prijave: ${widget.obstojeci!.ime} ${widget.obstojeci!.priimek}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const Text(
                          'Identiteta • Digitalna izjava o odgovornosti • Tehnični pregled motorne žage',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      alignment: WrapAlignment.end,
                      children: [
                        TacticalStatusBadge(
                          label: _identitetaPreverjena ? 'Identiteta OK' : 'Nepreverjena ID',
                          color: _identitetaPreverjena ? Colors.green : Colors.orange,
                          icon: Icons.badge_outlined,
                        ),
                        TacticalStatusBadge(
                          label: _izjavaVeljavna ? 'Izjava DA' : 'Izjava NE',
                          color: _izjavaVeljavna ? Colors.green : Colors.red,
                          icon: Icons.gavel_rounded,
                        ),
                        TacticalStatusBadge(
                          label: 'Žaga ${_tehnicni.steviloOkTock}/20',
                          color: _tehnicni.tehnicnoBrezhiben ? Colors.green : Colors.amber.shade700,
                          icon: Icons.build_circle_outlined,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            TabBar(
              controller: _tabCtrl,
              tabs: const [
                Tab(icon: Icon(Icons.person_search), text: '1. Osnovni podatki & Identiteta'),
                Tab(icon: Icon(Icons.edit_document), text: '2. Izjava o odgovornosti'),
                Tab(icon: Icon(Icons.handyman), text: '3. Tehnični pregled (20 točk)'),
              ],
            ),

            if (_napakaVnosa != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                color: Colors.red.withValues(alpha: 0.14),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _napakaVnosa!,
                        style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _napakaVnosa = null),
                    ),
                  ],
                ),
              ),

            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _zgradiKorakIdentiteta(obstojeceEkipe),
                  _zgradiKorakIzjava(),
                  _zgradiKorakTehnicniPregled(),
                ],
              ),
            ),

            // Spodnja akcijska vrstica
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (!_izjavaVeljavna || !_tehnicni.imaPrvoPomoc)
                    const TacticalStatusBadge(
                      label: 'Opozorilo: manjka podpisana izjava ali 1. pomoč',
                      color: Colors.redAccent,
                      icon: Icons.warning_amber_rounded,
                    )
                  else
                    const SizedBox.shrink(),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Prekliči'),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Shrani prijavo tekmovalca'),
                        onPressed: _shraniInZapri,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Zgradi 1. zavihek: osnovni podatki, naključni žreb štartne št., ekipa z avtodopolnjevanjem,
  // preverjanje osebnega dokumenta in pogojna kartica zakonitega zastopnika ob _jeMladoleten.
  Widget _zgradiKorakIdentiteta(List<String> obstojeceEkipe) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _imeC,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Ime *', prefixIcon: Icon(Icons.person)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _priimekC,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Priimek *', prefixIcon: Icon(Icons.person_outline)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _startnaStC,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Štartna št.',
                    prefixIcon: const Icon(Icons.tag),
                    suffixIcon: IconButton(
                      tooltip: 'Naključni žreb proste številke',
                      icon: const Icon(Icons.casino_outlined),
                      onPressed: _izzrebajProstoStevilko,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Autocomplete<String>(
                  initialValue: TextEditingValue(text: _ekipaC.text),
                  optionsBuilder: (val) {
                    if (val.text.isEmpty) return obstojeceEkipe;
                    return obstojeceEkipe.where(
                      (e) => e.toLowerCase().contains(val.text.toLowerCase()),
                    );
                  },
                  onSelected: (v) => _ekipaC.text = v,
                  fieldViewBuilder: (ctx, ctrl, focus, onSubmit) {
                    if (_ekipaFieldCtrl != ctrl) {
                      if (_ekipaFieldCtrl != null && _ekipaFieldListener != null) {
                        _ekipaFieldCtrl!.removeListener(_ekipaFieldListener!);
                      }
                      _ekipaFieldCtrl = ctrl;
                      _ekipaFieldListener = () => _ekipaC.text = ctrl.text;
                      ctrl.addListener(_ekipaFieldListener!);
                    }
                    return TextField(
                      controller: ctrl,
                      focusNode: focus,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Ekipa / Društvo',
                        prefixIcon: Icon(Icons.groups),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<KategorijaTekmovalca>(
                  initialValue: _kategorija,
                  decoration: const InputDecoration(
                    labelText: 'Kategorija',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: KategorijaTekmovalca.values
                      .map((k) => DropdownMenuItem(value: k, child: Text(kategorijaNaziv(k))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _kategorija = v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: InkWell(
                  onTap: () async {
                    final pick = await showDatePicker(
                      context: context,
                      initialDate: _datumRojstva ?? DateTime(1995, 1, 1),
                      firstDate: DateTime(1930),
                      lastDate: DateTime.now(),
                    );
                    if (pick != null) setState(() => _datumRojstva = pick);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Datum rojstva',
                      prefixIcon: Icon(Icons.cake_outlined),
                    ),
                    child: Text(
                      _datumRojstva == null
                          ? 'Izberi datum'
                          : '${_datumRojstva!.day}.${_datumRojstva!.month}.${_datumRojstva!.year}',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _emailC,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-pošta / Gmail (za pošiljanje PDF)',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _iceC,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'ICE kontakt v sili (telefon)',
                    prefixIcon: Icon(Icons.emergency_outlined),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.verified_user_outlined, color: Colors.blueAccent),
                      SizedBox(width: 8),
                      Text('Preverjanje identitete tekmovalca', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<VrstaDokumenta>(
                          initialValue: _vrstaDokumenta,
                          decoration: const InputDecoration(labelText: 'Osebni dokument'),
                          items: VrstaDokumenta.values
                              .map((d) => DropdownMenuItem(value: d, child: Text(vrstaDokumentaNaziv(d))))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _vrstaDokumenta = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _docNumberC,
                          decoration: const InputDecoration(
                            labelText: 'Številka ali zadnje 4 št. dokumenta',
                            prefixIcon: Icon(Icons.credit_card),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _popisovalecC,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Ime popisovalca',
                            prefixIcon: Icon(Icons.edit_note),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _identitetaPreverjena,
                    title: const Text(
                      'Identiteta tekmovalca in starost preverjeni s strani organizatorja',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _casPreverjanja != null
                          ? 'Preverjeno: ${_casPreverjanja!.day}.${_casPreverjanja!.month}.${_casPreverjanja!.year} ${_casPreverjanja!.hour.toString().padLeft(2, '0')}:${_casPreverjanja!.minute.toString().padLeft(2, '0')}'
                          : 'Časovni žig se zabeleži ob potrditvi.',
                    ),
                    onChanged: (v) {
                      setState(() {
                        _identitetaPreverjena = v ?? false;
                        _casPreverjanja = _identitetaPreverjena ? DateTime.now() : null;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),

          if (_jeMladoleten) ...[
            const SizedBox(height: 16),
            Card(
              color: Colors.amber.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.family_restroom, color: Colors.amber),
                        SizedBox(width: 8),
                        Text(
                          'Mladoletni tekmovalec — Obvezno soglasje zakonitega zastopnika',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _zastopnikImeC,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Ime in priimek zakonitega zastopnika *',
                        prefixIcon: Icon(Icons.person_pin),
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _soglasjeZastopnika,
                      title: const Text('Zakoniti zastopnik soglaša z udeležbo mladoletnega tekmovalca'),
                      onChanged: (v) => setState(() => _soglasjeZastopnika = v ?? false),
                    ),
                    SignaturePadWidget(
                      initialBase64: _podpisZastopnikaBase64,
                      naslov: 'Podpis zakonitega zastopnika:',
                      height: 120,
                      onSignatureChanged: (b64) => setState(() => _podpisZastopnikaBase64 = b64),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Zgradi 2. zavihek: uradno besedilo kBesediloIzjaveOdgovornosti, potrditev branja,
  // preklop fizičnega podpisa, SignaturePadWidget za PNG base64 podpis ter ročna blokada nastopa.
  Widget _zgradiKorakIzjava() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_izjavaVeljavna)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.redAccent),
              ),
              child: const Row(
                children: [
                  Icon(Icons.gpp_bad_outlined, color: Colors.redAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tekmovalec še nima podpisane izjave o lastni odgovornosti! Brez podpisane izjave nastop ni dovoljen.',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ),

          Container(
            height: 185,
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: const SingleChildScrollView(
              child: Text(
                kBesediloIzjaveOdgovornosti,
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
            ),
          ),
          const SizedBox(height: 12),

          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _potrjenoBranjeIzjave,
            title: const Text(
              'Tekmovalec je prebral izjavo, pozna varnostna pravila ter uporablja predpisano OVO.',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onChanged: (v) {
              setState(() {
                _potrjenoBranjeIzjave = v ?? false;
                if (_izjavaVeljavna && _casPodpisaIzjave == null) {
                  _casPodpisaIzjave = DateTime.now();
                }
              });
            },
          ),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _podpisanoFizicno,
            title: const Text('Izjava podpisana na papirnatem obrazcu (brez digitalnega podpisa na zaslon)'),
            onChanged: (v) => setState(() => _podpisanoFizicno = v),
          ),

          const SizedBox(height: 8),
          SignaturePadWidget(
            initialBase64: _podpisIzjaveBase64,
            naslov: 'Digitalni podpis tekmovalca (PNG base64):',
            height: 155,
            onSignatureChanged: (b64) {
              setState(() {
                _podpisIzjaveBase64 = b64;
                if (b64.isNotEmpty) {
                  _potrjenoBranjeIzjave = true;
                  _casPodpisaIzjave = DateTime.now();
                }
              });
            },
          ),

          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _blokiranNastop,
            activeThumbColor: Colors.redAccent,
            title: const Text('Ročno blokiraj nastop tekmovalca (prepoved štarta na terenu)'),
            onChanged: (v) => setState(() => _blokiranNastop = v),
          ),
        ],
      ),
    );
  }

  // Zgradi 3. zavihek (Preglednica 2): izbira skupine žage (I <=55 cm3, II >=56 cm3),
  // število matic (1/2), model žage, komisar, obvezna osebna prva pomoč ter
  // 20-točkovni interaktivni kontrolni seznam kPreglednica2Tocke.
  Widget _zgradiKorakTehnicniPregled() {
    final cs = Theme.of(context).colorScheme;
    final okCount = _tehnicni.steviloOkTock;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Skupina motorne žage:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('Skupina I (≤ 55 cm³)')),
                        ButtonSegment(value: 2, label: Text('Skupina II (≥ 56 cm³)')),
                      ],
                      selected: {_tehnicni.skupinaZage},
                      onSelectionChanged: (sel) => setState(() => _tehnicni.skupinaZage = sel.first),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Pritrditev letve (pokrov sklopke):', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('1 matica')),
                        ButtonSegment(value: 2, label: Text('2 matici')),
                      ],
                      selected: {_tehnicni.steviloMatic},
                      onSelectionChanged: (sel) => setState(() => _tehnicni.steviloMatic = sel.first),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _modelZageC,
                  decoration: const InputDecoration(
                    labelText: 'Znamka in model žage (npr. Stihl MS 500i / Husqvarna 572 XP)',
                    prefixIcon: Icon(Icons.carpenter),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _komisarC,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Tehnični pregled opravil (komisar / sodnik)',
                    prefixIcon: Icon(Icons.engineering),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Obvezna osebna prva pomoč
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _tehnicni.imaPrvoPomoc
                  ? Colors.green.withValues(alpha: 0.14)
                  : Colors.red.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _tehnicni.imaPrvoPomoc ? Colors.green : Colors.redAccent),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _tehnicni.imaPrvoPomoc,
              title: const Text(
                'Osebna prva pomoč pregledana in prisotna',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                _tehnicni.imaPrvoPomoc
                    ? 'Tekmovalec izpolnjuje pogoj osebne prve pomoči.'
                    : 'OPOZORILO: Brez osebne prve pomoči štart tekmovalca NI dovoljen!',
                style: TextStyle(
                  color: _tehnicni.imaPrvoPomoc ? Colors.green : Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onChanged: (v) => setState(() => _tehnicni.imaPrvoPomoc = v),
            ),
          ),

          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Preglednica 2 — Tehnični pregled ($okCount / 20 točk OK)',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Ponastavi'),
                    onPressed: () => setState(() => _tehnicni.nastaviVseOk(false)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.done_all),
                    label: const Text('Vse OK (20/20)'),
                    onPressed: () => setState(() {
                      _tehnicni.nastaviVseOk(true);
                      _tehnicni.casPregleda = DateTime.now();
                    }),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: okCount / 20.0,
              minHeight: 7,
              valueColor: AlwaysStoppedAnimation<Color>(okCount == 20 ? Colors.green : cs.primary),
            ),
          ),
          const SizedBox(height: 12),

          // Odzivna mreža vseh 20 točk Preglednice 2
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 680 ? 2 : 1;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisExtent: 54,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 6,
                ),
                itemCount: kPreglednica2Tocke.length,
                itemBuilder: (ctx, i) {
              final ok = _tehnicni.tockePregleda[i];
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _tehnicni.tockePregleda[i] = !ok),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: ok ? Colors.green.withValues(alpha: 0.1) : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: ok ? Colors.green.withValues(alpha: 0.5) : Theme.of(context).dividerColor,
                    ),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: ok,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) => setState(() => _tehnicni.tockePregleda[i] = v ?? false),
                      ),
                      Expanded(
                        child: Text(
                          kPreglednica2Tocke[i],
                          style: const TextStyle(fontSize: 12),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _opombaTehC,
            decoration: const InputDecoration(
              labelText: 'Opomba tehnične komisije (neobvezno)',
              prefixIcon: Icon(Icons.note_alt_outlined),
            ),
          ),
        ],
      ),
    );
  }
}
