/// Embedded HTML5/CSS Stage Confidence Monitor web app for platform musicians,
/// vocalists, and speakers.
/// 100% offline, zero external CDN dependencies, self-contained single-page app.
class StageWebTemplate {
  static const String html = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Zestage Stage Confidence Display</title>
  <style>
    :root {
      --bg: #0B0F17;
      --surface: #131B2A;
      --surface-alt: #0E1522;
      --border: #1E293B;
      --text: #F8FAFC;
      --muted: #94A3B8;
      --subtle: #64748B;
      --accent: #4BE277;
      --amber: #F59E0B;
      --red: #EF4444;
      --cyan: #38BDF8;
      --notes-scale: 1;
      --slide-scale: 1;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%;
      height: 100%;
      background: var(--bg);
      color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      overflow: hidden;
    }
    #stage-app {
      display: flex;
      flex-direction: column;
      height: 100vh;
      padding: 14px 20px;
      gap: 12px;
    }
    /* Top Bar: Status, Mode Switcher, Font Controls, Timer, Clock */
    .top-bar {
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      align-items: center;
      gap: 12px;
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 10px 16px;
    }
    .status-group {
      display: flex;
      align-items: center;
      gap: 10px;
    }
    .status-dot {
      width: 10px;
      height: 10px;
      border-radius: 50%;
      background: var(--red);
      box-shadow: 0 0 8px rgba(239, 68, 68, 0.6);
      flex-shrink: 0;
    }
    .status-dot.online {
      background: var(--accent);
      box-shadow: 0 0 8px rgba(75, 226, 119, 0.6);
    }
    .stage-title {
      font-size: 13px;
      font-weight: 700;
      letter-spacing: 1.4px;
      color: var(--muted);
      text-transform: uppercase;
    }
    .toolbar-controls {
      display: flex;
      align-items: center;
      gap: 8px;
      flex-wrap: wrap;
    }
    .mode-group {
      display: inline-flex;
      background: #0B1220;
      border: 1px solid var(--border);
      border-radius: 7px;
      padding: 2px;
      gap: 2px;
    }
    .ctrl-btn {
      background: transparent;
      border: 1px solid transparent;
      color: var(--muted);
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 0.6px;
      text-transform: uppercase;
      padding: 5px 10px;
      border-radius: 5px;
      cursor: pointer;
      transition: all 0.15s ease;
    }
    .ctrl-btn:hover {
      color: var(--text);
      background: rgba(148, 163, 184, 0.12);
    }
    .ctrl-btn.active {
      background: #1E293B;
      color: var(--accent);
      border-color: #334155;
    }
    .icon-btn {
      background: #0B1220;
      border: 1px solid var(--border);
      color: var(--muted);
      font-size: 12px;
      font-weight: 700;
      padding: 5px 9px;
      border-radius: 6px;
      cursor: pointer;
    }
    .icon-btn:hover { color: var(--text); border-color: #475569; }
    .time-group {
      display: flex;
      align-items: center;
      gap: 14px;
    }
    .timer-badge {
      display: flex;
      flex-direction: column;
      gap: 4px;
      background: #1E293B;
      border: 1px solid #334155;
      border-radius: 8px;
      padding: 6px 14px;
      min-width: 170px;
    }
    .timer-row {
      display: flex;
      align-items: baseline;
      justify-content: space-between;
      gap: 10px;
    }
    .timer-label {
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 1.1px;
      color: var(--muted);
      text-transform: uppercase;
    }
    .timer-mode-tag {
      font-size: 9px;
      font-weight: 700;
      letter-spacing: 0.8px;
      color: var(--cyan);
      text-transform: uppercase;
      opacity: 0.85;
    }
    .timer-value {
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: 24px;
      font-weight: 800;
      color: var(--accent);
      letter-spacing: 1px;
      line-height: 1;
    }
    .timer-value.paused { opacity: 0.72; }
    .timer-value.warning { color: var(--amber); }
    .timer-value.critical { color: var(--red); animation: pulse 1s infinite; }
    .timer-value.overtime {
      color: #FFFFFF;
      background: var(--red);
      padding: 2px 8px;
      border-radius: 4px;
      animation: pulse 0.8s infinite;
    }
    .timer-progress-track {
      width: 100%;
      height: 4px;
      background: rgba(255, 255, 255, 0.1);
      border-radius: 999px;
      overflow: hidden;
    }
    .timer-progress-fill {
      height: 100%;
      width: 100%;
      background: var(--accent);
      transition: width 0.35s linear, background-color 0.25s ease;
    }
    .timer-progress-fill.warning { background: var(--amber); }
    .timer-progress-fill.critical,
    .timer-progress-fill.overtime { background: var(--red); }
    .live-clock {
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: 24px;
      font-weight: 700;
      color: var(--text);
      letter-spacing: 1px;
    }
    /* Alert Banner */
    .alert-banner {
      display: none;
      background: #991B1B;
      border: 1px solid var(--red);
      border-radius: 8px;
      padding: 10px 16px;
      color: #FFFFFF;
      font-weight: 800;
      font-size: 18px;
      text-align: center;
      letter-spacing: 0.5px;
      animation: pulse 1.4s infinite;
    }
    @keyframes pulse {
      0%, 100% { opacity: 1; }
      50% { opacity: 0.68; }
    }
    /* Main Display Layouts */
    .content-grid {
      display: grid;
      grid-template-columns: 1.65fr 1fr;
      gap: 14px;
      flex: 1;
      min-height: 0;
    }
    body.mode-pulpit .content-grid {
      grid-template-columns: 1.15fr 1.35fr;
    }
    body.mode-timer .content-grid {
      display: none;
    }
    .timer-focus-view {
      display: none;
      flex: 1;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      gap: 20px;
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 32px;
    }
    body.mode-timer .timer-focus-view {
      display: flex;
    }
    .timer-focus-label {
      font-size: 22px;
      font-weight: 700;
      letter-spacing: 3px;
      color: var(--muted);
      text-transform: uppercase;
    }
    .timer-focus-digits {
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: clamp(72px, 16vw, 196px);
      font-weight: 800;
      color: var(--accent);
      line-height: 1;
      letter-spacing: 3px;
    }
    .timer-focus-digits.warning { color: var(--amber); }
    .timer-focus-digits.critical { color: var(--red); animation: pulse 1s infinite; }
    .timer-focus-digits.overtime {
      color: #FFFFFF;
      background: var(--red);
      padding: 8px 28px;
      border-radius: 14px;
      animation: pulse 0.8s infinite;
    }
    .timer-focus-bar {
      width: min(760px, 88%);
      height: 12px;
      background: rgba(255, 255, 255, 0.1);
      border-radius: 999px;
      overflow: hidden;
    }
    .timer-focus-sub {
      font-size: 18px;
      color: var(--muted);
      text-align: center;
      max-width: 720px;
    }
    @media (max-width: 820px) {
      .content-grid, body.mode-pulpit .content-grid {
        grid-template-columns: 1fr;
        grid-template-rows: 1.2fr 1fr;
      }
    }
    .left-col, .right-col {
      display: flex;
      flex-direction: column;
      gap: 12px;
      min-height: 0;
    }
    /* Current Slide Card */
    .slide-card {
      flex: 1;
      min-height: 0;
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 20px 26px;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      overflow: hidden;
      box-shadow: 0 8px 24px rgba(0, 0, 0, 0.4);
    }
    .slide-card.blanked {
      background: #070A0F;
      border-color: #334155;
      opacity: 0.45;
    }
    .card-top {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 10px;
    }
    .card-label {
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 1px;
      color: var(--subtle);
      text-transform: uppercase;
      margin-bottom: 4px;
    }
    .slide-header {
      font-size: 16px;
      font-weight: 700;
      color: var(--accent);
      text-transform: uppercase;
      letter-spacing: 0.8px;
    }
    .step-pill {
      display: none;
      font-size: 11px;
      font-weight: 700;
      color: var(--cyan);
      background: rgba(56, 189, 248, 0.14);
      border: 1px solid rgba(56, 189, 248, 0.35);
      border-radius: 999px;
      padding: 3px 10px;
      white-space: nowrap;
    }
    .slide-body {
      flex: 1;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      font-size: calc(30px * var(--slide-scale));
      line-height: 1.4;
      font-weight: 600;
      text-align: center;
      white-space: pre-wrap;
      word-break: break-word;
      padding: 12px 0;
      overflow-y: auto;
    }
    .bullet-list {
      width: 100%;
      text-align: left;
      list-style: none;
      display: flex;
      flex-direction: column;
      gap: 10px;
      padding: 0 6px;
    }
    .bullet-item {
      display: flex;
      align-items: flex-start;
      gap: 10px;
      font-size: calc(24px * var(--slide-scale));
      line-height: 1.35;
      color: var(--text);
    }
    .bullet-item.upcoming {
      opacity: 0.38;
      font-style: italic;
    }
    .bullet-dot {
      color: var(--accent);
      font-weight: 800;
      flex-shrink: 0;
    }
    .bullet-item.upcoming .bullet-dot {
      color: var(--amber);
    }
    .slide-footer {
      font-size: 12px;
      color: var(--subtle);
      text-align: right;
    }
    /* Private Speaker Notes Card */
    .speaker-notes-card {
      flex: 1.35;
      min-height: 0;
      background: #101827;
      border: 1px solid #1F2937;
      border-left: 5px solid var(--accent);
      border-radius: 12px;
      padding: 18px 22px;
      display: flex;
      flex-direction: column;
      gap: 10px;
      overflow: hidden;
    }
    body.mode-musician .speaker-notes-card {
      flex: 0 0 auto;
      max-height: 155px;
    }
    .notes-header-row {
      display: flex;
      justify-content: space-between;
      align-items: center;
    }
    .notes-header {
      font-size: 12px;
      font-weight: 800;
      letter-spacing: 1.3px;
      color: var(--accent);
      text-transform: uppercase;
    }
    .notes-privacy {
      font-size: 10px;
      font-weight: 700;
      letter-spacing: 0.8px;
      color: var(--muted);
      background: rgba(148, 163, 184, 0.12);
      border-radius: 4px;
      padding: 2px 7px;
      text-transform: uppercase;
    }
    .speaker-notes-body {
      flex: 1;
      font-size: calc(24px * var(--notes-scale));
      line-height: 1.5;
      color: #F8FAFC;
      white-space: pre-wrap;
      overflow-y: auto;
    }
    .speaker-notes-empty {
      color: var(--subtle);
      font-size: 16px;
      font-style: italic;
    }
    /* Up Next Card */
    .up-next-card {
      flex: 0.85;
      min-height: 110px;
      background: var(--surface-alt);
      border: 1px solid #1A2434;
      border-radius: 12px;
      padding: 16px 20px;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      overflow: hidden;
    }
    body.mode-musician .up-next-card {
      flex: 1.4;
    }
    .up-next-label {
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 1px;
      color: var(--amber);
      text-transform: uppercase;
      margin-bottom: 4px;
    }
    .up-next-header {
      font-size: 13px;
      font-weight: 700;
      color: #CBD5E1;
      text-transform: uppercase;
    }
    .up-next-body {
      flex: 1;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: calc(19px * var(--slide-scale));
      line-height: 1.35;
      font-weight: 500;
      color: var(--muted);
      text-align: center;
      white-space: pre-wrap;
      overflow-y: auto;
      padding: 8px 0;
    }
    /* Chords in Lyrics */
    .chord {
      color: var(--cyan);
      font-weight: 800;
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: 0.82em;
      vertical-align: super;
      margin-right: 2px;
    }
  </style>
</head>
<body class="mode-pulpit">
  <div id="stage-app">
    <!-- Top Bar -->
    <div class="top-bar">
      <div class="status-group">
        <div id="statusDot" class="status-dot"></div>
        <div class="stage-title">STAGE CONFIDENCE</div>
      </div>

      <div class="toolbar-controls">
        <div class="mode-group" role="tablist" aria-label="Stage layout mode">
          <button id="btnPulpit" class="ctrl-btn active" onclick="setMode('pulpit')">Pulpit</button>
          <button id="btnMusician" class="ctrl-btn" onclick="setMode('musician')">Musician</button>
          <button id="btnTimer" class="ctrl-btn" onclick="setMode('timer')">Timer</button>
        </div>
        <button class="icon-btn" title="Decrease font size" onclick="adjustScale(-0.1)">A-</button>
        <button class="icon-btn" title="Increase font size" onclick="adjustScale(0.1)">A+</button>
        <button class="icon-btn" title="Toggle fullscreen" onclick="toggleFullscreen()">&#x26F6;</button>
      </div>

      <div class="time-group">
        <div id="timerContainer" class="timer-badge">
          <div class="timer-row">
            <span id="timerLabel" class="timer-label">SERMON</span>
            <span id="timerModeTag" class="timer-mode-tag">COUNTDOWN</span>
          </div>
          <div class="timer-row">
            <span id="stageTimer" class="timer-value">30:00</span>
          </div>
          <div class="timer-progress-track">
            <div id="timerProgressFill" class="timer-progress-fill"></div>
          </div>
        </div>
        <div id="clock" class="live-clock">--:--:--</div>
      </div>
    </div>

    <!-- Alert Banner -->
    <div id="alertBanner" class="alert-banner"></div>

    <!-- Timer Focus Layout -->
    <div id="timerFocusView" class="timer-focus-view">
      <div id="focusTimerLabel" class="timer-focus-label">SERMON</div>
      <div id="focusTimerDigits" class="timer-focus-digits">30:00</div>
      <div class="timer-focus-bar">
        <div id="focusTimerFill" class="timer-progress-fill"></div>
      </div>
      <div id="focusSlideHint" class="timer-focus-sub">Ready</div>
    </div>

    <!-- Pulpit & Musician Grid -->
    <div class="content-grid">
      <div class="left-col">
        <!-- Current Slide -->
        <div id="currentCard" class="slide-card">
          <div class="card-top">
            <div>
              <div class="card-label">CURRENT SLIDE</div>
              <div id="currentHeader" class="slide-header">READY</div>
            </div>
            <div id="stepPill" class="step-pill"></div>
          </div>
          <div id="currentBody" class="slide-body">No Slide Projected</div>
          <div id="currentFooter" class="slide-footer">Zestage Studio</div>
        </div>
      </div>

      <div class="right-col">
        <!-- Private Speaker Notes -->
        <div id="speakerNotesCard" class="speaker-notes-card">
          <div class="notes-header-row">
            <div class="notes-header">SPEAKER NOTES</div>
            <div class="notes-privacy">STAGE ONLY</div>
          </div>
          <div id="speakerNotesBody" class="speaker-notes-body speaker-notes-empty">
            No private speaker notes for this slide.
          </div>
        </div>

        <!-- Up Next Slide -->
        <div class="up-next-card">
          <div>
            <div class="up-next-label">UP NEXT</div>
            <div id="nextHeader" class="up-next-header">--</div>
          </div>
          <div id="nextBody" class="up-next-body">End of Item</div>
        </div>
      </div>
    </div>
  </div>

  <script>
    const statusDot = document.getElementById('statusDot');
    const clock = document.getElementById('clock');
    const timerLabel = document.getElementById('timerLabel');
    const timerModeTag = document.getElementById('timerModeTag');
    const stageTimer = document.getElementById('stageTimer');
    const timerProgressFill = document.getElementById('timerProgressFill');
    const focusTimerLabel = document.getElementById('focusTimerLabel');
    const focusTimerDigits = document.getElementById('focusTimerDigits');
    const focusTimerFill = document.getElementById('focusTimerFill');
    const focusSlideHint = document.getElementById('focusSlideHint');
    const alertBanner = document.getElementById('alertBanner');
    const currentCard = document.getElementById('currentCard');
    const currentHeader = document.getElementById('currentHeader');
    const currentBody = document.getElementById('currentBody');
    const currentFooter = document.getElementById('currentFooter');
    const stepPill = document.getElementById('stepPill');
    const speakerNotesCard = document.getElementById('speakerNotesCard');
    const speakerNotesBody = document.getElementById('speakerNotesBody');
    const nextHeader = document.getElementById('nextHeader');
    const nextBody = document.getElementById('nextBody');

    const SHARP_NOTES = ['C','C#','D','D#','E','F','F#','G','G#','A','A#','B'];
    const FLAT_MAP = { Db:'C#', Eb:'D#', Gb:'F#', Ab:'G#', Bb:'A#' };

    let textScale = parseFloat(localStorage.getItem('zestage_stage_scale') || '1') || 1;
    function applyScale() {
      textScale = Math.max(0.7, Math.min(1.8, Math.round(textScale * 10) / 10));
      document.documentElement.style.setProperty('--notes-scale', String(textScale));
      document.documentElement.style.setProperty('--slide-scale', String(textScale));
      localStorage.setItem('zestage_stage_scale', String(textScale));
    }
    function adjustScale(delta) {
      textScale += delta;
      applyScale();
    }
    applyScale();

    function setMode(mode) {
      const valid = ['pulpit', 'musician', 'timer'].includes(mode) ? mode : 'pulpit';
      document.body.className = 'mode-' + valid;
      document.getElementById('btnPulpit').classList.toggle('active', valid === 'pulpit');
      document.getElementById('btnMusician').classList.toggle('active', valid === 'musician');
      document.getElementById('btnTimer').classList.toggle('active', valid === 'timer');
      localStorage.setItem('zestage_stage_mode', valid);
    }

    const queryMode = new URLSearchParams(location.search).get('mode');
    setMode(queryMode || localStorage.getItem('zestage_stage_mode') || 'pulpit');

    function toggleFullscreen() {
      if (!document.fullscreenElement) {
        document.documentElement.requestFullscreen?.().catch(() => {});
      } else {
        document.exitFullscreen?.().catch(() => {});
      }
    }

    function updateClock() {
      const now = new Date();
      const h = String(now.getHours()).padStart(2, '0');
      const m = String(now.getMinutes()).padStart(2, '0');
      const s = String(now.getSeconds()).padStart(2, '0');
      clock.textContent = `\${h}:\${m}:\${s}`;
    }
    setInterval(updateClock, 1000);
    updateClock();

    function formatSeconds(sec) {
      const isNegative = sec < 0;
      const absSec = Math.abs(Math.trunc(sec));
      const h = Math.floor(absSec / 3600);
      const m = Math.floor((absSec % 3600) / 60);
      const s = absSec % 60;
      const formatted = h > 0
        ? String(h) + ':' + String(m).padStart(2, '0') + ':' + String(s).padStart(2, '0')
        : String(m).padStart(2, '0') + ':' + String(s).padStart(2, '0');
      return isNegative ? '-' + formatted : formatted;
    }

    function updateTimer(timer) {
      if (!timer) return;
      const label = (timer.label || 'TIMER').toUpperCase();
      const formatted = formatSeconds(timer.remainingSeconds);
      timerLabel.textContent = label;
      focusTimerLabel.textContent = label;
      stageTimer.textContent = formatted;
      focusTimerDigits.textContent = formatted;

      if (timer.targetTimeIso) {
        const d = new Date(timer.targetTimeIso);
        const hh = String(d.getHours()).padStart(2, '0');
        const mm = String(d.getMinutes()).padStart(2, '0');
        timerModeTag.textContent = 'TO ' + hh + ':' + mm;
      } else if (timer.countUp) {
        timerModeTag.textContent = timer.isRunning ? 'STOPWATCH' : 'PAUSED';
      } else {
        timerModeTag.textContent = timer.isRunning ? 'COUNTDOWN' : 'PAUSED';
      }

      let stateClass = '';
      if (!timer.countUp) {
        if (timer.remainingSeconds <= 0) {
          stateClass = 'overtime';
        } else if (timer.remainingSeconds <= (timer.criticalThresholdSeconds || 60)) {
          stateClass = 'critical';
        } else if (timer.remainingSeconds <= (timer.warningThresholdSeconds || 300)) {
          stateClass = 'warning';
        }
      }

      stageTimer.className = 'timer-value' + (stateClass ? ' ' + stateClass : '') + (!timer.isRunning ? ' paused' : '');
      focusTimerDigits.className = 'timer-focus-digits' + (stateClass ? ' ' + stateClass : '');

      const total = Math.max(1, timer.totalSeconds || 1);
      const pct = timer.countUp
        ? Math.min(100, Math.max(0, (timer.remainingSeconds / total) * 100))
        : Math.min(100, Math.max(0, (timer.remainingSeconds / total) * 100));
      const fillWidth = stateClass === 'overtime' ? '100%' : pct.toFixed(1) + '%';
      timerProgressFill.style.width = fillWidth;
      focusTimerFill.style.width = fillWidth;
      timerProgressFill.className = 'timer-progress-fill' + (stateClass ? ' ' + stateClass : '');
      focusTimerFill.className = 'timer-progress-fill' + (stateClass ? ' ' + stateClass : '');
    }

    function escapeHtml(s) {
      return String(s || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
    }

    function transposeNote(note, semitones) {
      if (!semitones) return note;
      const normalized = FLAT_MAP[note] || note;
      const idx = SHARP_NOTES.indexOf(normalized);
      if (idx < 0) return note;
      return SHARP_NOTES[(idx + (semitones % 12) + 12) % 12];
    }

    function transposeChord(chord, semitones) {
      if (!semitones) return chord;
      return chord.replace(/^([A-G][b#]?)(.*?)(?:\\/([A-G][b#]?))?\$/, (_, root, rest, bass) => {
        const nextRoot = transposeNote(root, semitones);
        const nextBass = bass ? '/' + transposeNote(bass, semitones) : '';
        return nextRoot + (rest || '') + nextBass;
      });
    }

    function formatTextWithChords(rawText, semitones = 0) {
      if (!rawText) return '';
      const safe = escapeHtml(rawText);
      return safe.replace(
        /\\[([A-G][b#]?(?:[mM0-9a-zA-Z+#-]*(?:\\/[A-G][b#]?)?))\\]/g,
        (_, ch) => '<span class="chord">' + escapeHtml(transposeChord(ch, semitones)) + '</span>'
      );
    }

    function renderSlideContent(slide) {
      const bullets = Array.isArray(slide.bullets) ? slide.bullets : [];
      const isSong = (slide.category || '').toUpperCase() === 'SONG';
      const semitones = slide.chordTransposeSemitones || 0;
      const formatText = (text) => isSong ? formatTextWithChords(text, semitones) : escapeHtml(text || '');
      if (bullets.length > 0) {
        const progressive = !!slide.isProgressiveReveal;
        const visibleStep = progressive ? Math.max(1, slide.visibleStep || 1) : bullets.length;
        if (progressive) {
          stepPill.textContent = 'STEP ' + Math.min(visibleStep, bullets.length) + ' / ' + bullets.length;
          stepPill.style.display = 'inline-block';
        } else {
          stepPill.style.display = 'none';
        }
        const items = bullets.map((b, i) => {
          const isUpcoming = progressive && i >= visibleStep;
          const marker = isUpcoming ? '&rsaquo;' : '&bull;';
          return '<li class="bullet-item' + (isUpcoming ? ' upcoming' : '') + '">' +
            '<span class="bullet-dot">' + marker + '</span>' +
            '<span>' + formatText(b) + '</span></li>';
        }).join('');
        currentBody.innerHTML = '<ul class="bullet-list">' + items + '</ul>';
      } else {
        stepPill.style.display = 'none';
        currentBody.innerHTML = formatText(slide.body || '');
      }
    }

    function updateState(packet) {
      if (!packet) return;

      if (packet.timer) {
        updateTimer(packet.timer);
      }

      if (typeof packet.alert === 'string' && packet.alert.length > 0) {
        alertBanner.textContent = packet.alert;
        alertBanner.style.display = 'block';
      } else if (typeof packet.alert === 'string') {
        alertBanner.style.display = 'none';
      }

      if (typeof packet.alert === 'string') return;

      const state = (packet.screenState || '').toUpperCase();
      const isBlanked = state !== 'DISPLAYED';
      currentCard.classList.toggle('blanked', isBlanked);

      if (packet.slide) {
        currentHeader.textContent = packet.slide.header || 'ZESTAGE WORSHIP';
        focusSlideHint.textContent = packet.slide.header || 'Live';
        renderSlideContent(packet.slide);
        currentFooter.textContent = packet.slide.footer || '';

        const notes = (packet.slide.speakerNotes || '').trim();
        if (notes.length > 0) {
          speakerNotesBody.textContent = notes;
          speakerNotesBody.classList.remove('speaker-notes-empty');
        } else {
          speakerNotesBody.textContent = 'No private speaker notes for this slide.';
          speakerNotesBody.classList.add('speaker-notes-empty');
        }
      } else {
        currentHeader.textContent = 'STAGE READY';
        currentBody.textContent = 'Waiting for cue...';
        currentFooter.textContent = '';
        stepPill.style.display = 'none';
        speakerNotesBody.textContent = 'No private speaker notes for this slide.';
        speakerNotesBody.classList.add('speaker-notes-empty');
      }

      if (packet.nextSlide) {
        nextHeader.textContent = packet.nextSlide.header || 'NEXT SLIDE';
        const nextBullets = Array.isArray(packet.nextSlide.bullets) ? packet.nextSlide.bullets : [];
        const nextText = nextBullets.length > 0
          ? nextBullets.map(b => '• ' + b).join('\\n')
          : (packet.nextSlide.body || '');
        nextBody.innerHTML = formatTextWithChords(nextText, packet.nextSlide.chordTransposeSemitones || 0);
      } else {
        nextHeader.textContent = 'END OF ITEM';
        nextBody.textContent = 'Next item in run of show';
      }
    }

    function connectWs() {
      const wsUrl = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws/stage';
      const ws = new WebSocket(wsUrl);

      ws.onopen = () => {
        statusDot.classList.add('online');
      };

      ws.onmessage = (event) => {
        try {
          const packet = JSON.parse(event.data);
          const rawType = (packet.type || '').toUpperCase();
          const normalized = rawType.replace(/_/g, '');

          if (rawType === 'TIMER_UPDATE' || normalized === 'TIMERUPDATE') {
            updateTimer(packet.timer);
          } else if (rawType === 'SLIDE_UPDATE' || normalized === 'SLIDEUPDATE' || rawType === 'ALERT') {
            updateState(packet);
          }
        } catch (e) {
          console.error('Error parsing stage packet:', e);
        }
      };

      ws.onclose = () => {
        statusDot.classList.remove('online');
        setTimeout(connectWs, 2000);
      };

      ws.onerror = () => ws.close();
    }

    connectWs();
  </script>
</body>
</html>
''';
}
