/// Embedded HTML5/CSS Lower-Third OBS Browser Source receiver.
/// 100% offline, zero external CDN dependencies, self-contained single-page app.
class OverlayWebTemplate {
  static const String html = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Zestage OBS Lower-Third Overlay</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100vw;
      height: 100vh;
      overflow: hidden;
      background: transparent;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
    }
    /* Dark transparency checkerboard for testing in regular browsers */
    body.checkerboard-active {
      background-color: #0B0F17;
      background-image: 
        linear-gradient(45deg, #151D2E 25%, transparent 25%), 
        linear-gradient(-45deg, #151D2E 25%, transparent 25%), 
        linear-gradient(45deg, transparent 75%, #151D2E 75%), 
        linear-gradient(-45deg, transparent 75%, #151D2E 75%);
      background-size: 24px 24px;
      background-position: 0 0, 0 12px, 12px -12px, -12px 0px;
    }
    /* Preview Toolbar */
    .preview-toolbar {
      position: absolute;
      top: 14px;
      right: 18px;
      z-index: 9999;
      display: flex;
      gap: 10px;
      align-items: center;
      user-select: none;
    }
    .preview-btn {
      background: rgba(19, 27, 42, 0.88);
      border: 1px solid rgba(255, 255, 255, 0.18);
      color: #94A3B8;
      font-size: 11px;
      font-weight: 600;
      padding: 6px 12px;
      border-radius: 6px;
      cursor: pointer;
      backdrop-filter: blur(8px);
      transition: all 0.2s;
    }
    .preview-btn:hover {
      background: #1E293B;
      color: #F8FAFC;
      border-color: #4BE277;
    }
    .preview-status {
      font-size: 11px;
      color: #94A3B8;
      display: flex;
      align-items: center;
      gap: 6px;
      background: rgba(11, 15, 23, 0.88);
      padding: 6px 12px;
      border-radius: 6px;
      border: 1px solid rgba(255, 255, 255, 0.1);
      backdrop-filter: blur(8px);
    }
    .status-dot {
      width: 7px;
      height: 7px;
      border-radius: 50%;
      background: #EF4444;
    }
    .status-dot.online {
      background: #4BE277;
      box-shadow: 0 0 8px rgba(75, 226, 119, 0.6);
    }
    .empty-cue-hint {
      position: absolute;
      bottom: 64px;
      left: 50%;
      transform: translateX(-50%);
      background: rgba(15, 23, 42, 0.9);
      border: 1px dashed rgba(75, 226, 119, 0.45);
      border-radius: 10px;
      padding: 12px 24px;
      font-size: 13px;
      font-weight: 500;
      color: #94A3B8;
      pointer-events: none;
      backdrop-filter: blur(12px);
      box-shadow: 0 8px 24px rgba(0,0,0,0.5);
      display: flex;
      align-items: center;
      gap: 8px;
    }
    /* When inside OBS Browser Source, strictly hide preview toolbar and hints */
    body.in-obs .preview-toolbar,
    body.in-obs .empty-cue-hint {
      display: none !important;
    }

    #stage-container {
      position: absolute;
      bottom: 48px;
      left: 64px;
      right: 64px;
      display: flex;
      justify-content: center;
      pointer-events: none;
    }
    .overlay-card {
      max-width: 1100px;
      width: 100%;
      background: rgba(11, 17, 28, 0.94);
      backdrop-filter: blur(16px);
      -webkit-backdrop-filter: blur(16px);
      border-radius: 14px;
      border: 1px solid rgba(75, 226, 119, 0.35);
      box-shadow: 0 16px 40px rgba(0, 0, 0, 0.65), 0 0 20px rgba(75, 226, 119, 0.15);
      padding: 20px 28px;
      display: flex;
      flex-direction: column;
      gap: 10px;
      opacity: 0;
      transform: translateY(30px);
      transition: opacity 0.28s ease, transform 0.28s cubic-bezier(0.16, 1, 0.3, 1);
    }
    .overlay-card.visible {
      opacity: 1;
      transform: translateY(0);
    }
    .header-row {
      display: flex;
      align-items: center;
      gap: 10px;
    }
    .badge {
      display: inline-flex;
      align-items: center;
      background: rgba(75, 226, 119, 0.15);
      border: 1px solid rgba(75, 226, 119, 0.45);
      border-radius: 6px;
      padding: 3px 8px;
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 1px;
      text-transform: uppercase;
      color: #4BE277;
    }
    .title {
      font-size: 13px;
      font-weight: 600;
      letter-spacing: 0.5px;
      color: #94A3B8;
      text-transform: uppercase;
    }
    .content-body {
      font-size: 24px;
      line-height: 1.35;
      font-weight: 500;
      color: #FFFFFF;
      text-shadow: 0 2px 8px rgba(0,0,0,0.8);
      white-space: pre-wrap;
    }
    .footer-text {
      font-size: 11px;
      color: #64748B;
      font-style: italic;
    }
    /* Dynamic Annotation Highlighting */
    .annotation-highlight {
      background: rgba(245, 158, 11, 0.4);
      padding: 2px 4px;
      border-radius: 4px;
    }
    .annotation-dimmed {
      opacity: 0.35;
    }
    .annotation-bold { font-weight: 700; }
    .annotation-italic { font-style: italic; }
    .annotation-underline { text-decoration: underline; }
    .annotation-strikethrough { text-decoration: line-through; }
  </style>
</head>
<body>
  <div id="previewToolbar" class="preview-toolbar">
    <div class="preview-status">
      <div id="wsStatusDot" class="status-dot"></div>
      <span id="wsStatusText">Connecting...</span>
    </div>
    <button id="bgToggleBtn" class="preview-btn" title="Toggle dark checkerboard background (Shortcut: B)">
      🏁 Test Background
    </button>
  </div>

  <div id="cueHint" class="empty-cue-hint">
    <span>Ready for live projection • Select or Present a slide in Zestage</span>
  </div>

  <div id="stage-container">
    <div id="card" class="overlay-card">
      <div class="header-row">
        <span id="badge" class="badge">LIVE</span>
        <span id="header" class="title"></span>
      </div>
      <div id="body" class="content-body"></div>
      <div id="footer" class="footer-text"></div>
    </div>
  </div>

  <script>
    const card = document.getElementById('card');
    const badge = document.getElementById('badge');
    const header = document.getElementById('header');
    const body = document.getElementById('body');
    const footer = document.getElementById('footer');
    const cueHint = document.getElementById('cueHint');
    const wsStatusDot = document.getElementById('wsStatusDot');
    const wsStatusText = document.getElementById('wsStatusText');
    const bgToggleBtn = document.getElementById('bgToggleBtn');

    // Detect OBS Studio CEF
    const isObs = window.obsstudio !== undefined;
    if (isObs) {
      document.body.classList.add('in-obs');
    } else {
      const params = new URLSearchParams(window.location.search);
      if (params.get('preview') === '1' || params.get('preview') === 'true' || params.get('bg') === 'dark') {
        document.body.classList.add('checkerboard-active');
      }
    }

    function toggleCheckerboard() {
      if (isObs) return;
      document.body.classList.toggle('checkerboard-active');
    }

    if (bgToggleBtn) {
      bgToggleBtn.addEventListener('click', toggleCheckerboard);
    }
    window.addEventListener('keydown', (e) => {
      if (e.key === 'b' || e.key === 'B') {
        toggleCheckerboard();
      }
    });

    let currentSlide = null;
    let currentAnnotations = [];
    let isDisplayed = false;

    function renderSlide() {
      if (!currentSlide || !isDisplayed) {
        card.classList.remove('visible');
        if (cueHint) cueHint.style.display = isObs ? 'none' : 'flex';
        return;
      }

      if (cueHint) cueHint.style.display = 'none';
      header.textContent = currentSlide.header || 'ZESTAGE';
      footer.textContent = currentSlide.footer || '';
      
      const rawText = currentSlide.body || '';
      body.innerHTML = buildAnnotatedHtml(rawText, currentAnnotations);
      card.classList.add('visible');
    }

    function buildAnnotatedHtml(text, annotations) {
      if (!annotations || annotations.length === 0) {
        return escapeHtml(text);
      }

      // Check if any annotation has spotlightDim
      const hasSpotlight = annotations.some(a => a.types && a.types.includes('spotlightDim'));

      // Sort annotations by startOffset
      const sorted = [...annotations].sort((a, b) => a.startOffset - b.startOffset);
      let result = '';
      let cursor = 0;

      for (const ann of sorted) {
        if (ann.startOffset > cursor) {
          const normalSpan = escapeHtml(text.slice(cursor, ann.startOffset));
          result += hasSpotlight ? `<span class="annotation-dimmed">\${normalSpan}</span>` : normalSpan;
        }

        const classes = [];
        let style = '';
        if (ann.types.includes('markerHighlight')) classes.push('annotation-highlight');
        if (ann.types.includes('bold')) classes.push('annotation-bold');
        if (ann.types.includes('italic')) classes.push('annotation-italic');
        if (ann.types.includes('underline')) classes.push('annotation-underline');
        if (ann.types.includes('strikethrough')) classes.push('annotation-strikethrough');

        if (ann.customTextColorArgb) {
          const hex = (ann.customTextColorArgb & 0x00FFFFFF).toString(16).padStart(6, '0');
          style += `color: #\${hex}; `;
        }
        if (ann.customHighlightColorArgb) {
          const hex = (ann.customHighlightColorArgb & 0x00FFFFFF).toString(16).padStart(6, '0');
          style += `background-color: #\${hex}66; `;
        }

        const annotatedText = escapeHtml(text.slice(ann.startOffset, ann.endOffset));
        result += `<span class="\${classes.join(' ')}" style="\${style}">\${annotatedText}</span>`;
        cursor = ann.endOffset;
      }

      if (cursor < text.length) {
        const remaining = escapeHtml(text.slice(cursor));
        result += hasSpotlight ? `<span class="annotation-dimmed">\${remaining}</span>` : remaining;
      }

      return result;
    }

    function escapeHtml(s) {
      return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    function connectWs() {
      const wsUrl = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws/live';
      const ws = new WebSocket(wsUrl);

      ws.onopen = () => {
        if (wsStatusDot) wsStatusDot.classList.add('online');
        if (wsStatusText) wsStatusText.textContent = 'LIVE';
      };

      ws.onmessage = (event) => {
        try {
          const packet = JSON.parse(event.data);
          const rawType = (packet.type || '').toUpperCase();
          const normalized = rawType.replace(/_/g, '');

          if (rawType === 'SLIDE_UPDATE' || normalized === 'SLIDEUPDATE') {
            currentSlide = packet.slide;
            currentAnnotations = packet.annotations || [];
            isDisplayed = packet.screenState === 'DISPLAYED';
            renderSlide();
          } else if (rawType === 'ANNOTATION_DELTA' || normalized === 'ANNOTATIONDELTA') {
            currentAnnotations = packet.annotations || [];
            renderSlide();
          }
        } catch (e) {
          console.error('Error parsing broadcast packet:', e);
        }
      };

      ws.onclose = () => {
        if (wsStatusDot) wsStatusDot.classList.remove('online');
        if (wsStatusText) wsStatusText.textContent = 'Disconnected';
        card.classList.remove('visible');
        if (cueHint) cueHint.style.display = isObs ? 'none' : 'flex';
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
