//**************************************************************************
// Self-contained, 100% offline Slovenian HTML/CSS/JS web form for the     *
// "Prva pomoč" (First Aid) station, served directly by SK-Evidenca's     *
// local HTTP server at GET /prva-pomoc. Zero external CDN dependencies.   *
//**************************************************************************

String buildPrvaPomocHtml({String competitionName = 'LogScore — Prva pomoč'}) {
  final escapedTitle = competitionName
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  return '''<!DOCTYPE html>
<html lang="sl">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <title>$escapedTitle — Prva pomoč</title>
  <style>
    :root {
      --bg: #F7F5EE;
      --surface: #FFFFFF;
      --subtle: #EFECE3;
      --border: #DFDDD4;
      --ink: #161B18;
      --muted: #54635C;
      --primary: #1E5B43;
      --primary-soft: #E4F1EB;
      --accent: #2F855A;
      --warn: #B45309;
      --warn-soft: #FEF3C7;
      --danger: #C0392B;
      --shadow: 0 10px 28px rgba(22, 27, 24, 0.06);
    }
    html[data-theme="dark"] {
      --bg: #0B110F;
      --surface: #121B18;
      --subtle: #18231F;
      --border: #24352F;
      --ink: #EEF4F1;
      --muted: #9AB0A6;
      --primary: #4EC38E;
      --primary-soft: #173126;
      --accent: #74D9A8;
      --warn: #F59E0B;
      --warn-soft: #33250B;
      --danger: #EB6F75;
      --shadow: 0 12px 32px rgba(0, 0, 0, 0.35);
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 0;
      background: var(--bg);
      color: var(--ink);
      font-family: 'Segoe UI', system-ui, -apple-system, Roboto, sans-serif;
      line-height: 1.5;
      transition: background 0.2s ease, color 0.2s ease;
    }
    .topbar {
      position: sticky;
      top: 0;
      z-index: 20;
      background: var(--surface);
      border-bottom: 1px solid var(--border);
      padding: 12px 18px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 10px;
      min-width: 0;
    }
    .brand-icon {
      width: 36px;
      height: 36px;
      border-radius: 10px;
      background: var(--primary);
      color: #fff;
      display: grid;
      place-items: center;
      font-weight: 900;
      font-size: 18px;
      flex-shrink: 0;
    }
    .brand-title {
      font-weight: 800;
      font-size: 15.5px;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }
    .brand-sub {
      font-size: 12px;
      color: var(--muted);
    }
    .btn-icon {
      border: 1px solid var(--border);
      background: var(--subtle);
      color: var(--ink);
      border-radius: 10px;
      padding: 8px 12px;
      font-size: 13px;
      font-weight: 700;
      cursor: pointer;
      transition: transform 0.12s ease, border-color 0.15s ease;
    }
    .btn-icon:active { transform: scale(0.97); }
    .container {
      max-width: 760px;
      margin: 0 auto;
      padding: 18px 16px 48px;
      display: flex;
      flex-direction: column;
      gap: 16px;
    }
    .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 16px;
      padding: 18px;
      box-shadow: var(--shadow);
      animation: fadeUp 0.25s ease-out;
    }
    @keyframes fadeUp {
      from { opacity: 0; transform: translateY(6px); }
      to { opacity: 1; transform: translateY(0); }
    }
    .section-title {
      margin: 0 0 10px;
      font-size: 16px;
      font-weight: 800;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 8px;
    }
    .badge {
      display: inline-flex;
      align-items: center;
      gap: 5px;
      padding: 4px 10px;
      border-radius: 999px;
      font-size: 11.5px;
      font-weight: 800;
      background: var(--primary-soft);
      color: var(--primary);
    }
    .badge.warn {
      background: var(--warn-soft);
      color: var(--warn);
    }
    label {
      display: block;
      font-size: 12.5px;
      font-weight: 700;
      color: var(--muted);
      margin-bottom: 5px;
    }
    input[type="text"], input[type="number"], input[type="password"], textarea {
      width: 100%;
      padding: 11px 13px;
      border-radius: 11px;
      border: 1.2px solid var(--border);
      background: var(--subtle);
      color: var(--ink);
      font-size: 15px;
      font-family: inherit;
      outline: none;
      transition: border-color 0.15s ease, background 0.15s ease;
    }
    input:focus, textarea:focus {
      border-color: var(--primary);
      background: var(--surface);
    }
    .row-2 {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 12px;
    }
    @media (max-width: 600px) {
      .row-2 { grid-template-columns: 1fr; }
    }
    .competitor-list {
      max-height: 240px;
      overflow-y: auto;
      border: 1px solid var(--border);
      border-radius: 12px;
      margin-top: 10px;
      background: var(--subtle);
    }
    .comp-item {
      padding: 10px 12px;
      border-bottom: 1px solid var(--border);
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      cursor: pointer;
      transition: background 0.12s ease;
    }
    .comp-item:last-child { border-bottom: none; }
    .comp-item:hover { background: var(--surface); }
    .comp-item.selected {
      background: var(--primary-soft);
      border-left: 4px solid var(--primary);
    }
    .comp-num {
      width: 32px;
      height: 32px;
      border-radius: 50%;
      background: var(--primary);
      color: #fff;
      display: grid;
      place-items: center;
      font-weight: 800;
      font-size: 13px;
      flex-shrink: 0;
    }
    .comp-meta { flex: 1; min-width: 0; }
    .comp-name { font-weight: 800; font-size: 14px; }
    .comp-team { font-size: 12px; color: var(--muted); }
    .toggle-group {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 8px;
    }
    .toggle-btn {
      padding: 11px 12px;
      border-radius: 11px;
      border: 1.3px solid var(--border);
      background: var(--subtle);
      color: var(--ink);
      font-weight: 700;
      font-size: 13.5px;
      cursor: pointer;
      text-align: center;
      transition: all 0.14s ease;
    }
    .toggle-btn.active-ok {
      background: var(--primary-soft);
      border-color: var(--primary);
      color: var(--primary);
    }
    .toggle-btn.active-no {
      background: rgba(192, 57, 43, 0.13);
      border-color: var(--danger);
      color: var(--danger);
    }
    .sig-wrap {
      border: 1.5px solid var(--border);
      border-radius: 12px;
      background: #FFFFFF;
      overflow: hidden;
      position: relative;
      touch-action: none;
    }
    canvas.sig-pad {
      display: block;
      width: 100%;
      height: 155px;
      cursor: crosshair;
      touch-action: none;
    }
    .sig-header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      margin-bottom: 6px;
    }
    .btn-clear {
      background: transparent;
      border: 1px solid var(--border);
      color: var(--muted);
      border-radius: 8px;
      padding: 4px 10px;
      font-size: 12px;
      font-weight: 700;
      cursor: pointer;
    }
    .btn-primary {
      width: 100%;
      padding: 15px 18px;
      border: none;
      border-radius: 13px;
      background: var(--primary);
      color: #FFFFFF;
      font-size: 16px;
      font-weight: 800;
      cursor: pointer;
      transition: transform 0.12s ease, opacity 0.15s ease;
    }
    .btn-primary:active { transform: scale(0.985); }
    .btn-primary:disabled { opacity: 0.55; cursor: not-allowed; }
    .toast-ok {
      padding: 14px 16px;
      border-radius: 12px;
      background: var(--primary-soft);
      border: 1.3px solid var(--primary);
      color: var(--primary);
      font-weight: 700;
      display: none;
      animation: fadeUp 0.25s ease-out;
    }
    .toast-err {
      padding: 13px 16px;
      border-radius: 12px;
      background: rgba(192, 57, 43, 0.12);
      border: 1.3px solid var(--danger);
      color: var(--danger);
      font-weight: 700;
      display: none;
    }
    .muted-note { font-size: 12px; color: var(--muted); margin-top: 6px; }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="brand">
      <div class="brand-icon">+</div>
      <div>
        <div class="brand-title">Prva pomoč — SK-Evidenca</div>
        <div class="brand-sub" id="clockLabel">Lokalno omrežje • 100 % offline</div>
      </div>
    </div>
    <button type="button" class="btn-icon" id="themeBtn" onclick="toggleTheme()">Temni način</button>
  </header>

  <main class="container">
    <div class="toast-ok" id="okBanner"></div>
    <div class="toast-err" id="errBanner"></div>

    <!-- PIN / Povezava -->
    <section class="card" id="pinCard">
      <div class="section-title">
        <span>Povezava s strežnikom</span>
        <span class="badge" id="connBadge">Preverjam …</span>
      </div>
      <div style="display:flex; gap:10px; align-items:flex-end;">
        <div style="flex:1;">
          <label for="pinInput">Varnostni PIN strežnika</label>
          <input type="password" id="pinInput" placeholder="Vnesite PIN (npr. 1234)">
        </div>
        <button type="button" class="btn-icon" style="padding:11px 16px;" onclick="loadCompetitors()">Poveži in osveži</button>
      </div>
    </section>

    <!-- Izbira tekmovalca -->
    <section class="card">
      <div class="section-title">
        <span>1. Izbira tekmovalca</span>
        <span class="badge" id="selectedBadge">Ni izbran</span>
      </div>
      <label for="searchInput">Išči po štartni številki, imenu ali ekipi</label>
      <input type="text" id="searchInput" placeholder="Npr. 7 ali Luka Kovač …" oninput="renderCompetitors()">
      <div class="competitor-list" id="competitorList">
        <div style="padding:14px; color:var(--muted); font-size:13px;">Nalagam seznam tekmovalcev …</div>
      </div>
    </section>

    <!-- Ocena prve pomoči -->
    <section class="card">
      <div class="section-title">
        <span>2. Pregled in ocena postaje Prve pomoči</span>
      </div>

      <label>Osebna prva pomoč pri tekmovalcu</label>
      <div class="toggle-group" style="margin-bottom:14px;">
        <button type="button" class="toggle-btn active-ok" id="kitYesBtn" onclick="setKit(true)">DA — Ima pri sebi</button>
        <button type="button" class="toggle-btn" id="kitNoBtn" onclick="setKit(false)">NE — Manjka</button>
      </div>

      <label>Status postaje Prva pomoč</label>
      <div class="toggle-group" style="margin-bottom:14px;">
        <button type="button" class="toggle-btn active-ok" id="passYesBtn" onclick="setPass(true)">Opravil uspešno</button>
        <button type="button" class="toggle-btn" id="passNoBtn" onclick="setPass(false)">Ni opravil</button>
      </div>

      <div class="row-2">
        <div>
          <label for="pointsInput">Točke postaje (opcijsko)</label>
          <input type="number" id="pointsInput" min="0" max="200" value="0">
        </div>
        <div>
          <label for="examinerUnitInput">Enota / Ekipa prve pomoči</label>
          <input type="text" id="examinerUnitInput" placeholder="Npr. Rdeči križ / ZGS">
        </div>
      </div>
      <div style="margin-top:12px;">
        <label for="examinerNameInput">Ocenjevalec / odgovorna oseba *</label>
        <input type="text" id="examinerNameInput" placeholder="Ime in priimek ocenjevalca">
      </div>
      <div style="margin-top:12px;">
        <label for="notesInput">Opomba (opcijsko)</label>
        <textarea id="notesInput" rows="2" placeholder="Posebnosti pri oskrbi, manjkajoči povoji ipd."></textarea>
      </div>
    </section>

    <!-- Digitalni podpisi -->
    <section class="card">
      <div class="section-title">
        <span>3. Digitalna podpisa</span>
        <span class="badge">Na dotik / pisalo / miško</span>
      </div>

      <div class="sig-header">
        <label style="margin:0;">Podpis tekmovalca *</label>
        <button type="button" class="btn-clear" onclick="padComp.clear()">Počisti</button>
      </div>
      <div class="sig-wrap" style="margin-bottom:14px;">
        <canvas class="sig-pad" id="sigComp"></canvas>
      </div>

      <div class="sig-header">
        <label style="margin:0;">Podpis ocenjevalca (se ohrani za naslednje)</label>
        <button type="button" class="btn-clear" onclick="padExam.clear()">Počisti</button>
      </div>
      <div class="sig-wrap">
        <canvas class="sig-pad" id="sigExam"></canvas>
      </div>
      <div class="muted-note">Podpis tekmovalca se po vsaki oddaji samodejno počisti, podpis ocenjevalca pa ostane pripravljen za hitrejše delo.</div>
    </section>

    <button type="button" class="btn-primary" id="submitBtn" onclick="submitForm()">Shrani zapisnik Prve pomoči</button>
  </main>

  <script>
    // Tema (svetli/temni način)
    function applyTheme(theme) {
      document.documentElement.setAttribute('data-theme', theme);
      localStorage.setItem('pp_theme', theme);
      document.getElementById('themeBtn').textContent = theme === 'dark' ? 'Svetli način' : 'Temni način';
    }
    function toggleTheme() {
      const cur = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
      applyTheme(cur);
    }
    applyTheme(localStorage.getItem('pp_theme') || 'light');

    // Časovna ura v glavi
    function updateClock() {
      const now = new Date();
      document.getElementById('clockLabel').textContent =
        'Lokalni strežnik • ' + now.toLocaleTimeString('sl-SI', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
    }
    updateClock();
    setInterval(updateClock, 1000);

    // Preberi ?pin= iz URL ali localStorage
    const params = new URLSearchParams(window.location.search);
    const initialPin = params.get('pin') || localStorage.getItem('pp_pin') || '';
    document.getElementById('pinInput').value = initialPin;
    document.getElementById('examinerNameInput').value = localStorage.getItem('pp_examiner_name') || '';
    document.getElementById('examinerUnitInput').value = localStorage.getItem('pp_examiner_unit') || '';

    let competitors = [];
    let selectedComp = null;
    let hasKit = true;
    let hasPassed = true;

    function setKit(val) {
      hasKit = val;
      document.getElementById('kitYesBtn').className = 'toggle-btn' + (val ? ' active-ok' : '');
      document.getElementById('kitNoBtn').className = 'toggle-btn' + (!val ? ' active-no' : '');
    }
    function setPass(val) {
      hasPassed = val;
      document.getElementById('passYesBtn').className = 'toggle-btn' + (val ? ' active-ok' : '');
      document.getElementById('passNoBtn').className = 'toggle-btn' + (!val ? ' active-no' : '');
    }

    function showErr(msg) {
      const el = document.getElementById('errBanner');
      el.textContent = msg;
      el.style.display = msg ? 'block' : 'none';
      if (msg) document.getElementById('okBanner').style.display = 'none';
    }
    function showOk(msg) {
      const el = document.getElementById('okBanner');
      el.textContent = msg;
      el.style.display = msg ? 'block' : 'none';
      if (msg) document.getElementById('errBanner').style.display = 'none';
    }

    // Kompaktni vektorski podpisni okvir na HTML5 canvasu
    class SignaturePad {
      constructor(canvasId) {
        this.canvas = document.getElementById(canvasId);
        this.ctx = this.canvas.getContext('2d');
        this.strokes = [];
        this.active = null;
        this.resize();
        window.addEventListener('resize', () => this.resize());
        this.canvas.addEventListener('pointerdown', (e) => this.onDown(e));
        this.canvas.addEventListener('pointermove', (e) => this.onMove(e));
        window.addEventListener('pointerup', () => this.onUp());
      }
      resize() {
        const rect = this.canvas.getBoundingClientRect();
        const dpr = Math.min(window.devicePixelRatio || 1, 2);
        this.w = Math.max(240, Math.round(rect.width || 300));
        this.h = 155;
        this.canvas.width = this.w * dpr;
        this.canvas.height = this.h * dpr;
        this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        this.redraw();
      }
      pointFrom(e) {
        const rect = this.canvas.getBoundingClientRect();
        return [
          Math.round((e.clientX - rect.left) * 10) / 10,
          Math.round((e.clientY - rect.top) * 10) / 10
        ];
      }
      onDown(e) {
        e.preventDefault();
        this.canvas.setPointerCapture(e.pointerId);
        this.active = [this.pointFrom(e)];
        this.strokes.push(this.active);
        this.redraw();
      }
      onMove(e) {
        if (!this.active) return;
        const p = this.pointFrom(e);
        const last = this.active[this.active.length - 1];
        if (Math.hypot(p[0] - last[0], p[1] - last[1]) >= 2.2) {
          this.active.push(p);
          this.redraw();
        }
      }
      onUp() { this.active = null; }
      clear() {
        this.strokes = [];
        this.active = null;
        this.redraw();
      }
      isEmpty() { return this.strokes.length === 0; }
      redraw() {
        this.ctx.clearRect(0, 0, this.w, this.h);
        // Podpisna črta
        this.ctx.strokeStyle = '#DCE3DE';
        this.ctx.lineWidth = 1.2;
        this.ctx.beginPath();
        this.ctx.moveTo(16, this.h - 26);
        this.ctx.lineTo(this.w - 16, this.h - 26);
        this.ctx.stroke();

        this.ctx.strokeStyle = '#161B18';
        this.ctx.lineWidth = 2.6;
        this.ctx.lineCap = 'round';
        this.ctx.lineJoin = 'round';
        for (const s of this.strokes) {
          if (s.length === 0) continue;
          this.ctx.beginPath();
          this.ctx.moveTo(s[0][0], s[0][1]);
          for (let i = 1; i < s.length; i++) {
            this.ctx.lineTo(s[i][0], s[i][1]);
          }
          if (s.length === 1) this.ctx.lineTo(s[0][0] + 0.5, s[0][1] + 0.5);
          this.ctx.stroke();
        }
      }
      toVectorJson() {
        if (this.strokes.length === 0) return '';
        return JSON.stringify({ v: 1, w: this.w, h: this.h, s: this.strokes });
      }
    }

    const padComp = new SignaturePad('sigComp');
    const padExam = new SignaturePad('sigExam');

    function makeUuid() {
      if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
      return 'pp-' + Date.now() + '-' + Math.random().toString(16).slice(2, 10);
    }

    async function loadCompetitors() {
      const pin = document.getElementById('pinInput').value.trim();
      localStorage.setItem('pp_pin', pin);
      const badge = document.getElementById('connBadge');
      try {
        const res = await fetch('/api/prva-pomoc/tekmovalci?pin=' + encodeURIComponent(pin), {
          headers: { 'X-Pin': pin }
        });
        if (!res.ok) {
          const err = await res.json().catch(() => ({}));
          badge.textContent = 'Neveljaven PIN';
          badge.className = 'badge warn';
          showErr(err.error || 'Vnesite veljaven PIN za dostop do seznama tekmovalcev.');
          return;
        }
        const data = await res.json();
        competitors = data.tekmovalci || [];
        badge.textContent = 'Povezano (' + competitors.length + ')';
        badge.className = 'badge';
        showErr('');
        renderCompetitors();
      } catch (e) {
        badge.textContent = 'Brez povezave';
        badge.className = 'badge warn';
        showErr('Napaka pri povezavi s strežnikom SK-Evidenca.');
      }
    }

    function renderCompetitors() {
      const q = (document.getElementById('searchInput').value || '').trim().toLowerCase();
      const box = document.getElementById('competitorList');
      const filtered = competitors.filter(c => {
        if (!q) return true;
        return String(c.startnaSt) === q ||
          (c.ime + ' ' + c.priimek).toLowerCase().includes(q) ||
          (c.ekipa || '').toLowerCase().includes(q);
      });
      if (filtered.length === 0) {
        box.innerHTML = '<div style="padding:14px; color:var(--muted); font-size:13px;">Ni najdenih tekmovalcev.</div>';
        return;
      }
      box.innerHTML = '';
      for (const c of filtered) {
        const div = document.createElement('div');
        div.className = 'comp-item' + (selectedComp && selectedComp.id === c.id ? ' selected' : '');
        const statusBadge = c.prvaPomocOpravljena
          ? '<span class="badge">Opravil (' + (c.prvaPomocTocke || 0) + ' t)</span>'
          : (c.imaPrvoPomoc
              ? '<span class="badge">Oprema OK</span>'
              : '<span class="badge warn">Čaka pregled</span>');
        div.innerHTML =
          '<div class="comp-num">' + c.startnaSt + '</div>' +
          '<div class="comp-meta">' +
            '<div class="comp-name">' + escapeHtml(c.ime + ' ' + c.priimek) + '</div>' +
            '<div class="comp-team">' + escapeHtml(c.ekipa || 'Brez ekipe') + '</div>' +
          '</div>' + statusBadge;
        div.onclick = () => selectCompetitor(c);
        box.appendChild(div);
      }
    }

    function escapeHtml(s) {
      return String(s).replace(/[&<>"']/g, m => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
      }[m]));
    }

    function selectCompetitor(c) {
      selectedComp = c;
      document.getElementById('selectedBadge').textContent = '#' + c.startnaSt + ' ' + c.ime + ' ' + c.priimek;
      setKit(c.imaPrvoPomoc !== false);
      renderCompetitors();
    }

    async function submitForm() {
      if (!selectedComp) {
        showErr('Najprej izberite tekmovalca s seznama.');
        return;
      }
      const examinerName = document.getElementById('examinerNameInput').value.trim();
      const examinerUnit = document.getElementById('examinerUnitInput').value.trim();
      if (!examinerName) {
        showErr('Vnesite ime in priimek ocenjevalca.');
        return;
      }
      if (padComp.isEmpty()) {
        showErr('Tekmovalec se mora najprej podpisati na zgornje platno.');
        return;
      }
      localStorage.setItem('pp_examiner_name', examinerName);
      localStorage.setItem('pp_examiner_unit', examinerUnit);

      const pin = document.getElementById('pinInput').value.trim();
      const btn = document.getElementById('submitBtn');
      btn.disabled = true;
      btn.textContent = 'Shranjujem zapisnik …';

      try {
        const payload = {
          client_uuid: makeUuid(),
          pin: pin,
          tekmovalecId: selectedComp.id,
          startnaSt: selectedComp.startnaSt,
          tekmovalecIme: selectedComp.ime + ' ' + selectedComp.priimek,
          imaOsebnoPrvoPomoc: hasKit,
          opravil: hasPassed,
          tocke: parseInt(document.getElementById('pointsInput').value || '0', 10) || 0,
          ocenjevalecIme: examinerName,
          ocenjevalecEnota: examinerUnit,
          opomba: document.getElementById('notesInput').value.trim(),
          podpisTekmovalca: padComp.toVectorJson(),
          podpisOcenjevalca: padExam.toVectorJson(),
          casVpisa: new Date().toISOString()
        };

        const res = await fetch('/api/prva-pomoc', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'X-Pin': pin
          },
          body: JSON.stringify(payload)
        });
        const data = await res.json().catch(() => ({}));
        if (!res.ok) {
          showErr(data.error || 'Shranjevanje ni uspelo.');
          return;
        }
        showOk('Zapisnik Prve pomoči uspešno shranjen za #' + selectedComp.startnaSt + ' ' + selectedComp.ime + ' ' + selectedComp.priimek + '.');
        // Priprava na naslednjega tekmovalca: počisti podpis tekmovalca in izbiro
        padComp.clear();
        document.getElementById('notesInput').value = '';
        document.getElementById('pointsInput').value = '0';
        selectedComp = null;
        document.getElementById('selectedBadge').textContent = 'Ni izbran';
        await loadCompetitors();
        window.scrollTo({ top: 0, behavior: 'smooth' });
      } catch (e) {
        showErr('Napaka pri pošiljanju podatkov na strežnik.');
      } finally {
        btn.disabled = false;
        btn.textContent = 'Shrani zapisnik Prve pomoči';
      }
    }

    loadCompetitors();
  </script>
</body>
</html>
''';
}
