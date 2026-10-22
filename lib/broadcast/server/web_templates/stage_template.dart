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
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%;
      height: 100%;
      background: #0B0F17;
      color: #F8FAFC;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      overflow: hidden;
    }
    #stage-app {
      display: flex;
      flex-direction: column;
      height: 100vh;
      padding: 16px 24px;
      gap: 16px;
    }
    /* Top Bar: Clock, Title, Status */
    .top-bar {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #131B2A;
      border: 1px solid #1E293B;
      border-radius: 10px;
      padding: 12px 20px;
    }
    .status-group {
      display: flex;
      align-items: center;
      gap: 12px;
    }
    .status-dot {
      width: 10px;
      height: 10px;
      border-radius: 50%;
      background: #EF4444;
      box-shadow: 0 0 8px rgba(239, 68, 68, 0.6);
    }
    .status-dot.online {
      background: #4BE277;
      box-shadow: 0 0 8px rgba(75, 226, 119, 0.6);
    }
    .stage-title {
      font-size: 14px;
      font-weight: 700;
      letter-spacing: 1.5px;
      color: #94A3B8;
      text-transform: uppercase;
    }
    .live-clock {
      font-family: monospace;
      font-size: 26px;
      font-weight: 700;
      color: #4BE277;
      letter-spacing: 1px;
    }
    /* Alert Banner */
    .alert-banner {
      display: none;
      background: #991B1B;
      border: 1px solid #EF4444;
      border-radius: 8px;
      padding: 10px 16px;
      color: #FFFFFF;
      font-weight: 700;
      font-size: 16px;
      text-align: center;
      letter-spacing: 0.5px;
      animation: pulse 1.5s infinite;
    }
    @keyframes pulse {
      0%, 100% { opacity: 1; }
      50% { opacity: 0.7; }
    }
    /* Main Display Layout: Current Slide & Up Next */
    .content-grid {
      display: grid;
      grid-template-columns: 2.2fr 1fr;
      gap: 16px;
      flex: 1;
      min-height: 0;
    }
    @media (max-width: 768px) {
      .content-grid {
        grid-template-columns: 1fr;
        grid-template-rows: 2fr 1fr;
      }
    }
    /* Current Slide Card */
    .slide-card {
      background: #131B2A;
      border: 1px solid #1E293B;
      border-radius: 12px;
      padding: 24px 32px;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      overflow: hidden;
      box-shadow: 0 8px 24px rgba(0,0,0,0.4);
    }
    .slide-card.blanked {
      background: #070A0F;
      border-color: #334155;
      opacity: 0.4;
    }
    .card-label {
      font-size: 12px;
      font-weight: 700;
      letter-spacing: 1px;
      color: #64748B;
      text-transform: uppercase;
      margin-bottom: 8px;
    }
    .slide-header {
      font-size: 16px;
      font-weight: 700;
      color: #4BE277;
      text-transform: uppercase;
      letter-spacing: 0.8px;
    }
    .slide-body {
      flex: 1;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: 32px;
      line-height: 1.4;
      font-weight: 600;
      text-align: center;
      white-space: pre-wrap;
      word-break: break-word;
      padding: 12px 0;
    }
    .slide-footer {
      font-size: 12px;
      color: #64748B;
      text-align: right;
    }
    /* Up Next Card */
    .up-next-card {
      background: #0E1522;
      border: 1px solid #1A2434;
      border-radius: 12px;
      padding: 20px 24px;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      overflow: hidden;
    }
    .up-next-label {
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 1px;
      color: #F59E0B;
      text-transform: uppercase;
      margin-bottom: 8px;
    }
    .up-next-header {
      font-size: 13px;
      font-weight: 600;
      color: #CBD5E1;
      text-transform: uppercase;
    }
    .up-next-body {
      flex: 1;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: 20px;
      line-height: 1.35;
      font-weight: 500;
      color: #94A3B8;
      text-align: center;
      white-space: pre-wrap;
      padding: 12px 0;
    }
    /* Chords in Lyrics */
    .chord {
      color: #38BDF8;
      font-weight: 700;
      font-family: monospace;
      font-size: 0.85em;
      vertical-align: super;
      margin-right: 2px;
    }
  </style>
</head>
<body>
  <div id="stage-app">
    <!-- Top Bar -->
    <div class="top-bar">
      <div class="status-group">
        <div id="statusDot" class="status-dot"></div>
        <div class="stage-title">CONFIDENCE DISPLAY</div>
      </div>
      <div id="clock" class="live-clock">--:--:--</div>
    </div>

    <!-- Alert Banner -->
    <div id="alertBanner" class="alert-banner"></div>

    <!-- Main Content Area -->
    <div class="content-grid">
      <!-- Current Slide -->
      <div id="currentCard" class="slide-card">
        <div>
          <div class="card-label">CURRENT SLIDE</div>
          <div id="currentHeader" class="slide-header">READY</div>
        </div>
        <div id="currentBody" class="slide-body">No Slide Projected</div>
        <div id="currentFooter" class="slide-footer">Zestage Studio</div>
      </div>

      <!-- Up Next Slide -->
      <div class="up-next-card">
        <div>
          <div class="up-next-label">UP NEXT</div>
          <div id="nextHeader" class="up-next-header">--</div>
        </div>
        <div id="nextBody" class="up-next-body">End of Item</div>
        <div class="slide-footer">Coming Down Pipeline</div>
      </div>
    </div>
  </div>

  <script>
    const statusDot = document.getElementById('statusDot');
    const clock = document.getElementById('clock');
    const alertBanner = document.getElementById('alertBanner');
    const currentCard = document.getElementById('currentCard');
    const currentHeader = document.getElementById('currentHeader');
    const currentBody = document.getElementById('currentBody');
    const currentFooter = document.getElementById('currentFooter');
    const nextHeader = document.getElementById('nextHeader');
    const nextBody = document.getElementById('nextBody');

    // Real-time digital clock
    function updateClock() {
      const now = new Date();
      const h = String(now.getHours()).padStart(2, '0');
      const m = String(now.getMinutes()).padStart(2, '0');
      const s = String(now.getSeconds()).padStart(2, '0');
      clock.textContent = `\${h}:\${m}:\${s}`;
    }
    setInterval(updateClock, 1000);
    updateClock();

    function escapeHtml(s) {
      return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    function formatTextWithChords(rawText) {
      if (!rawText) return '';
      const safe = escapeHtml(rawText);
      // Convert [G] or [D/F#] brackets to styled span
      return safe.replace(/\\[([A-G][b#]?(?:[mM0-9]|maj|min|sus|aug|dim|add|\\/[A-G][b#]?)?)\\]/g, '<span class="chord">\$1</span>');
    }

    function updateState(packet) {
      if (!packet) return;

      if (packet.alert) {
        alertBanner.textContent = packet.alert;
        alertBanner.style.display = 'block';
      } else {
        alertBanner.style.display = 'none';
      }

      const state = (packet.screenState || '').toUpperCase();
      const isBlanked = state !== 'DISPLAYED';
      if (isBlanked) {
        currentCard.classList.add('blanked');
      } else {
        currentCard.classList.remove('blanked');
      }

      if (packet.slide) {
        currentHeader.textContent = packet.slide.header || 'ZESTAGE WORSHIP';
        currentBody.innerHTML = formatTextWithChords(packet.slide.body);
        currentFooter.textContent = packet.slide.footer || '';
      } else {
        currentHeader.textContent = 'STAGE READY';
        currentBody.textContent = 'Waiting for cue...';
        currentFooter.textContent = '';
      }

      if (packet.nextSlide) {
        nextHeader.textContent = packet.nextSlide.header || 'NEXT SLIDE';
        nextBody.innerHTML = formatTextWithChords(packet.nextSlide.body);
      } else {
        nextHeader.textContent = 'END OF ITEM';
        nextBody.textContent = 'Next item in run of show';
      }
    }

    function connectWs() {
      const wsUrl = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws/live';
      const ws = new WebSocket(wsUrl);

      ws.onopen = () => {
        statusDot.classList.add('online');
      };

      ws.onmessage = (event) => {
        try {
          const packet = JSON.parse(event.data);
          const rawType = (packet.type || '').toUpperCase();
          const normalized = rawType.replace(/_/g, '');

          if (rawType === 'SLIDE_UPDATE' || normalized === 'SLIDEUPDATE' || rawType === 'ALERT') {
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
