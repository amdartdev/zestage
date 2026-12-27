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
      top: 0;
      bottom: 0;
      left: 64px;
      right: 64px;
      display: flex;
      justify-content: center;
      align-items: flex-end;
      pointer-events: none;
      padding: 48px 0;
      box-sizing: border-box;
      transition: align-items 0.28s ease;
    }
    #stage-container.valign-top { align-items: flex-start; }
    #stage-container.valign-center { align-items: center; }
    #stage-container.valign-bottom { align-items: flex-end; }
    .overlay-card {
      position: relative;
      isolation: isolate;
      max-width: 1100px;
      width: 100%;
      background: transparent;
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
      transition: opacity 0.28s ease, transform 0.28s cubic-bezier(0.16, 1, 0.3, 1), background-color 0.25s ease;
    }
    .overlay-card::before {
      content: '';
      position: absolute;
      inset: 0;
      border-radius: inherit;
      background-color: var(--plate-color, rgba(8, 11, 16, 0.94));
      background-image: var(--plate-image, none);
      background-size: cover;
      background-position: center;
      background-repeat: no-repeat;
      opacity: var(--plate-opacity, 1);
      z-index: -1;
      pointer-events: none;
    }
    .overlay-card.visible {
      opacity: 1;
      transform: translateY(0);
    }
    .overlay-card.positioned-regions {
      position: fixed;
      inset: 0;
      max-width: none;
      width: auto;
      padding: 0;
      background: transparent !important;
      border: none !important;
      box-shadow: none !important;
      backdrop-filter: none;
      transform: none;
      isolation: isolate;
    }
    .positioned-regions::before {
      content: '';
      position: absolute;
      inset: auto;
      left: var(--plate-x, 0%);
      top: var(--plate-y, 100%);
      width: var(--plate-w, 0%);
      height: var(--plate-h, 0%);
      box-sizing: border-box;
      border-radius: 1vh 1vh 0.5vh 0.5vh;
      background-color: var(--plate-color, transparent);
      background-image: var(--plate-image, none);
      background-size: cover;
      background-position: center;
      background-repeat: no-repeat;
      opacity: var(--plate-opacity, 1);
      z-index: -1;
      pointer-events: none;
    }
    .positioned-regions::after {
      content: '';
      position: absolute;
      left: var(--plate-x, 0%);
      top: var(--plate-y, 100%);
      width: var(--plate-w, 0%);
      height: var(--plate-h, 0%);
      box-sizing: border-box;
      border-radius: 1vh 1vh 0.5vh 0.5vh;
      border-top: var(--plate-border, none);
      z-index: -1;
      pointer-events: none;
    }
    .plate-shader-canvas {
      position: absolute;
      inset: 0;
      width: 100%;
      height: 100%;
      border-radius: inherit;
      opacity: var(--plate-opacity, 1);
      z-index: -1;
      pointer-events: none;
      display: none;
    }
    .positioned-regions .plate-shader-canvas {
      inset: auto;
      left: var(--plate-x, 0%);
      top: var(--plate-y, 100%);
      width: var(--plate-w, 0%);
      height: var(--plate-h, 0%);
      border-radius: 1vh 1vh 0.5vh 0.5vh;
    }
    .overlay-card.shader-active::before {
      background-color: transparent !important;
      background-image: none !important;
    }
    .positioned-regions > * {
      overflow: hidden;
      box-sizing: border-box;
      align-content: center;
    }
    .positioned-regions .title {
      color: #f5d587;
      font-size: inherit;
    }
    .positioned-regions .footer-text {
      color: #f5f7fa;
      font-size: inherit;
    }
    .header-row {
      display: flex;
      flex-direction: column;
      align-items: flex-start;
      justify-content: center;
      gap: 4px;
    }
    .accent-bar {
      display: block;
      width: 28px;
      height: 2.5px;
      border-radius: 2px;
      background: #bef264;
      box-shadow: 0 0 8px rgba(190, 242, 100, 0.6);
    }
    .title {
      font-size: 13px;
      font-weight: 700;
      letter-spacing: 0.5px;
      color: #f5d587;
      text-transform: uppercase;
    }
    .content-body {
      font-size: 24px;
      line-height: 1.3;
      font-weight: 500;
      color: #FFFFFF;
      text-shadow: 0 2px 8px rgba(0,0,0,0.8);
      white-space: pre-wrap;
      word-break: break-word;
    }
    .content-body.template-key-quote {
      font-style: italic;
      font-weight: 600;
    }
    .content-body.template-scripture-callout {
      border-left: 3.5px solid #bef264;
      padding-left: 14px;
      font-style: italic;
    }
    .bullet-list {
      display: flex;
      flex-direction: column;
      gap: 0.35em;
    }
    .bullet-item {
      display: flex;
      align-items: flex-start;
      gap: 0.35em;
      transition: opacity 0.22s ease;
    }
    .bullet-item.dimmed {
      opacity: 0.35;
    }
    .bullet-marker {
      font-weight: 700;
      flex: 0 0 auto;
    }
    .bullet-item.current .bullet-marker {
      color: #bef264;
    }
    .footer-text {
      font-size: 11px;
      color: #cbd5e1;
      font-style: italic;
    }
    /* Dynamic Annotation Highlighting */
    .annotation-semantic {
      color: #f8d46b;
      font-weight: bold;
      text-decoration: underline;
    }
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

  <div id="stage-container" class="valign-bottom">
    <div id="card" class="overlay-card">
      <canvas id="plateShaderCanvas" class="plate-shader-canvas"></canvas>
      <div id="headerRow" class="header-row">
        <span id="header" class="title"></span>
        <span id="accentBar" class="accent-bar"></span>
      </div>
      <div id="body" class="content-body"></div>
      <div id="footer" class="footer-text"></div>
    </div>
  </div>

  <script>
    const card = document.getElementById('card');
    const plateShaderCanvas = document.getElementById('plateShaderCanvas');
    const accentBar = document.getElementById('accentBar');
    const headerRow = document.getElementById('headerRow');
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
    let currentLayout = null;
    let currentTypography = null;
    let currentPlateShader = null;
    let suppressCueHint = false;
    let isDisplayed = false;
    let isFrozen = false;

    // Lightweight offline WebGL 1 runner for lower-third plate shaders
    const shaderProgramCache = new Map();
    const shaderSourceCache = new Map();
    let shaderGl = null;
    let shaderGlChecked = false;
    let shaderQuadBuffer = null;
    let activeShaderPreset = null;
    let activeShaderProgram = null;
    let shaderRafId = 0;
    let shaderElapsedSec = 0;
    let shaderLastTs = 0;

    const shaderVertexSource = `
      attribute vec2 aPos;
      void main() { gl_Position = vec4(aPos, 0.0, 1.0); }
    `;

    function ensureShaderGl() {
      if (shaderGlChecked) return shaderGl;
      shaderGlChecked = true;
      if (!plateShaderCanvas) return null;
      try {
        const gl = plateShaderCanvas.getContext('webgl', {
          alpha: true,
          antialias: false,
          depth: false,
          stencil: false,
          preserveDrawingBuffer: false
        });
        if (!gl) return null;
        const buf = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, buf);
        gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
        shaderQuadBuffer = buf;
        shaderGl = gl;
        return gl;
      } catch (_) {
        return null;
      }
    }

    function compileWebGlProgram(gl, fragSource) {
      const vs = gl.createShader(gl.VERTEX_SHADER);
      gl.shaderSource(vs, shaderVertexSource);
      gl.compileShader(vs);
      if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
        gl.deleteShader(vs);
        return null;
      }
      const fs = gl.createShader(gl.FRAGMENT_SHADER);
      gl.shaderSource(fs, fragSource);
      gl.compileShader(fs);
      if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
        gl.deleteShader(vs);
        gl.deleteShader(fs);
        return null;
      }
      const prog = gl.createProgram();
      gl.attachShader(prog, vs);
      gl.attachShader(prog, fs);
      gl.linkProgram(prog);
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
        gl.deleteProgram(prog);
        return null;
      }
      return {
        program: prog,
        aPos: gl.getAttribLocation(prog, 'aPos'),
        uResolution: gl.getUniformLocation(prog, 'uResolution'),
        uTime: gl.getUniformLocation(prog, 'uTime'),
        uPrimaryColor: gl.getUniformLocation(prog, 'uPrimaryColor'),
        uSecondaryColor: gl.getUniformLocation(prog, 'uSecondaryColor'),
        uAccentColor: gl.getUniformLocation(prog, 'uAccentColor')
      };
    }

    function argbVec4(value, fallback) {
      const [r, g, b, a] = argbChannels(value, fallback);
      return [r / 255, g / 255, b / 255, a];
    }

    function cssColorFromArgb(value, fallback) {
      const [r, g, b] = argbChannels(value, fallback);
      return `rgb(\${r}, \${g}, \${b})`;
    }

    function stopPlateShader() {
      if (shaderRafId) {
        cancelAnimationFrame(shaderRafId);
        shaderRafId = 0;
      }
      shaderLastTs = 0;
      if (plateShaderCanvas) plateShaderCanvas.style.display = 'none';
      if (card) card.classList.remove('shader-active');
    }

    function drawShaderFrame(ts) {
      shaderRafId = 0;
      if (!shaderGl || !activeShaderProgram || !currentPlateShader || !isDisplayed) return;
      if (shaderLastTs && !isFrozen) {
        const dt = Math.min(0.1, Math.max(0, (ts - shaderLastTs) / 1000));
        const speed = typeof currentPlateShader.speed === 'number' ? currentPlateShader.speed : 1.0;
        shaderElapsedSec += dt * speed;
      }
      shaderLastTs = ts;

      const rect = plateShaderCanvas.getBoundingClientRect();
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const w = Math.min(1920, Math.max(1, Math.round(rect.width * dpr)));
      const h = Math.min(1080, Math.max(1, Math.round(rect.height * dpr)));
      if (w > 1 && h > 1) {
        if (plateShaderCanvas.width !== w || plateShaderCanvas.height !== h) {
          plateShaderCanvas.width = w;
          plateShaderCanvas.height = h;
        }
        const gl = shaderGl;
        const p = activeShaderProgram;
        gl.viewport(0, 0, w, h);
        gl.useProgram(p.program);
        gl.bindBuffer(gl.ARRAY_BUFFER, shaderQuadBuffer);
        gl.enableVertexAttribArray(p.aPos);
        gl.vertexAttribPointer(p.aPos, 2, gl.FLOAT, false, 0, 0);
        if (p.uResolution) gl.uniform2f(p.uResolution, w, h);
        if (p.uTime) gl.uniform1f(p.uTime, shaderElapsedSec);
        const c1 = argbVec4(currentPlateShader.primaryColor, [9, 13, 22, 1]);
        const c2 = argbVec4(currentPlateShader.secondaryColor, [30, 27, 75, 1]);
        const c3 = argbVec4(currentPlateShader.accentColor, [15, 118, 110, 1]);
        if (p.uPrimaryColor) gl.uniform4f(p.uPrimaryColor, c1[0], c1[1], c1[2], c1[3]);
        if (p.uSecondaryColor) gl.uniform4f(p.uSecondaryColor, c2[0], c2[1], c2[2], c2[3]);
        if (p.uAccentColor) gl.uniform4f(p.uAccentColor, c3[0], c3[1], c3[2], c3[3]);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      }

      if (!isFrozen) {
        shaderRafId = requestAnimationFrame(drawShaderFrame);
      }
    }

    async function syncPlateShader() {
      const opacity = currentLayout && currentLayout.cardBackgroundOpacity !== undefined
        ? currentLayout.cardBackgroundOpacity
        : 0.94;
      const wantShader = isDisplayed &&
        currentLayout &&
        currentLayout.plateBackgroundType === 'shader' &&
        currentPlateShader &&
        opacity > 0;
      if (!wantShader) {
        stopPlateShader();
        return;
      }

      const preset = String(currentPlateShader.preset || 'aurora');
      const gl = ensureShaderGl();
      if (!gl) {
        stopPlateShader();
        if (card) {
          const g1 = cssColorFromArgb(currentPlateShader.primaryColor, [9, 13, 22, 1]);
          const g2 = cssColorFromArgb(currentPlateShader.secondaryColor, [30, 27, 75, 1]);
          const g3 = cssColorFromArgb(currentPlateShader.accentColor, [15, 118, 110, 1]);
          card.style.setProperty('--plate-image', `linear-gradient(135deg, \${g1}, \${g2}, \${g3})`);
        }
        return;
      }

      let compiled = shaderProgramCache.get(preset);
      if (!compiled) {
        let source = shaderSourceCache.get(preset);
        if (!source) {
          try {
            const resp = await fetch(`/media/shader/\${encodeURIComponent(preset)}`);
            if (!resp.ok) {
              stopPlateShader();
              return;
            }
            source = await resp.text();
            shaderSourceCache.set(preset, source);
          } catch (_) {
            stopPlateShader();
            return;
          }
        }
        compiled = compileWebGlProgram(gl, source);
        if (!compiled) {
          stopPlateShader();
          return;
        }
        shaderProgramCache.set(preset, compiled);
      }

      if (!isDisplayed || !currentLayout || currentLayout.plateBackgroundType !== 'shader' || !currentPlateShader) {
        stopPlateShader();
        return;
      }

      activeShaderPreset = preset;
      activeShaderProgram = compiled;
      if (plateShaderCanvas) plateShaderCanvas.style.display = 'block';
      if (card) card.classList.add('shader-active');
      shaderLastTs = 0;
      if (!shaderRafId) {
        shaderRafId = requestAnimationFrame(drawShaderFrame);
      }
    }

    function argbChannels(value, fallback) {
      if (typeof value === 'number' && Number.isFinite(value)) {
        const u = value >>> 0;
        return [
          (u >>> 16) & 0xFF,
          (u >>> 8) & 0xFF,
          u & 0xFF,
          ((u >>> 24) & 0xFF) / 255
        ];
      }
      return fallback;
    }

    function plateColor(layout, opacity, colorAlpha) {
      const [r, g, b, a] = argbChannels(layout && layout.plateBackgroundColor, [8, 11, 16, 1]);
      const alpha = Math.max(0, Math.min(1, a * opacity * (colorAlpha === undefined ? 1 : colorAlpha)));
      return `rgba(\${r}, \${g}, \${b}, \${alpha})`;
    }

    function plateBorderColor(layout, alpha) {
      const [r, g, b] = argbChannels(layout && layout.plateBorderColor, [248, 212, 107, 1]);
      return alpha === undefined ? `rgb(\${r}, \${g}, \${b})` : `rgba(\${r}, \${g}, \${b}, \${alpha})`;
    }

    function plateImageUrl(layout) {
      if (!layout || layout.plateBackgroundType !== 'image') return '';
      const path = layout.plateImagePath;
      if (typeof path !== 'string') return '';
      const trimmed = path.trim();
      if (!trimmed) return '';
      const segments = trimmed.split(/[\\\\/]/).filter(Boolean);
      const name = segments.length ? segments[segments.length - 1] : '';
      if (!name || name === '.' || name === '..') return '';
      return `url("/media/plate/\${encodeURIComponent(name)}")`;
    }

    function applyLayout(layout) {
      if (!layout) return;
      currentLayout = layout;

      const container = document.getElementById('stage-container');
      if (container) {
        container.classList.remove('valign-top', 'valign-center', 'valign-bottom');
        const vAlign = (layout.verticalAlignment || (layout.isLowerThird ? 'end' : 'center')).toLowerCase();
        if (vAlign === 'start' || vAlign === 'top') {
          container.classList.add('valign-top');
        } else if (vAlign === 'center') {
          container.classList.add('valign-center');
        } else {
          container.classList.add('valign-bottom');
        }
      }

      const specs = [
        { el: headerRow, spec: layout.titleSpec, isTitle: true },
        { el: body, spec: layout.bodySpec, isTitle: false },
        { el: footer, spec: layout.footerSpec, isTitle: false }
      ];
      const positioned = specs.some(item => item.spec && item.spec.bounds);
      const opacity = Math.max(0, Math.min(1, layout.cardBackgroundOpacity !== undefined ? layout.cardBackgroundOpacity : 0.94));
      const backgroundColor = plateColor(layout, 1);
      const borderColor = plateBorderColor(layout);
      const imageUrl = plateImageUrl(layout);
      const hasBorder = layout.showCardBorder !== false && opacity > 0;
      const widthPct = Math.max(0.2, Math.min(1, layout.contentWidthPercent !== undefined ? layout.contentWidthPercent : 0.92));

      if (card) {
        card.style.backgroundColor = 'transparent';
        card.style.backgroundImage = 'none';
        card.style.maxWidth = positioned ? '' : (widthPct * 100) + '%';
        card.style.backdropFilter = (!positioned && opacity > 0) ? 'blur(16px)' : 'none';
        card.style.webkitBackdropFilter = (!positioned && opacity > 0) ? 'blur(16px)' : 'none';
        if (opacity <= 0) {
          card.style.border = 'none';
          card.style.boxShadow = 'none';
        } else if (!hasBorder) {
          card.style.border = 'none';
          card.style.boxShadow = '0 16px 40px rgba(0, 0, 0, 0.65)';
        } else {
          card.style.border = `1px solid \${borderColor}`;
          card.style.boxShadow = `0 16px 40px rgba(0, 0, 0, 0.65), 0 0 20px \${plateBorderColor(layout, 0.15)}`;
        }
        card.classList.toggle('positioned-regions', positioned);
        card.style.setProperty('--plate-color', backgroundColor);
        card.style.setProperty('--plate-opacity', String(opacity));
        card.style.setProperty('--plate-image', imageUrl || 'none');
        card.style.setProperty('--plate-border', hasBorder ? `2px solid \${borderColor}` : 'none');
      }
      for (const item of specs) {
        const el = item.el;
        const spec = item.spec;
        if (!el || !spec) continue;

        const bounds = positioned ? spec.bounds : null;
        el.style.position = bounds ? 'absolute' : '';
        el.style.left = bounds ? (bounds[0] * 100) + '%' : '';
        el.style.top = bounds ? (bounds[1] * 100) + '%' : '';
        el.style.width = bounds ? (bounds[2] * 100) + '%' : '';
        el.style.height = bounds ? (bounds[3] * 100) + '%' : '';
        el.style.zIndex = bounds ? spec.order : '';

        if (spec.order !== undefined) {
          el.style.order = spec.order;
        }

        el.style.display = spec.visible === false ? 'none' : (item.isTitle ? 'flex' : 'block');

        const align = (spec.alignment || 'left').toLowerCase();
        if (item.isTitle) {
          el.style.alignItems = align === 'center' ? 'center' : (align === 'right' ? 'flex-end' : 'flex-start');
          el.style.textAlign = align;
        } else {
          el.style.textAlign = align;
        }

        if (item.isTitle && accentBar) {
          accentBar.style.display = spec.showAccentBar === false ? 'none' : 'block';
        }

        if (spec.spacingAfter !== undefined) {
          el.style.marginBottom = bounds ? '0' : spec.spacingAfter + 'px';
        }
      }

      updatePlateBounds();
      syncPlateShader();
      if (currentTypography) {
        applyTypography(currentTypography);
      } else {
        fitAllRegions();
      }
    }

    function updatePlateBounds() {
      if (!card || !currentLayout || !card.classList.contains('positioned-regions')) return;
      const specs = [
        { el: headerRow, spec: currentLayout.titleSpec },
        { el: body, spec: currentLayout.bodySpec },
        { el: footer, spec: currentLayout.footerSpec }
      ];
      const visibleBounds = [];
      for (const item of specs) {
        if (!item.el || !item.spec || !item.spec.bounds) continue;
        if (item.spec.visible === false || item.el.style.display === 'none') continue;
        visibleBounds.push(item.spec.bounds);
      }
      if (visibleBounds.length) {
        const x = Math.max(0, Math.min(...visibleBounds.map(b => b[0])) - .01);
        const y = Math.max(0, Math.min(...visibleBounds.map(b => b[1])) - .012);
        const right = Math.min(1, Math.max(...visibleBounds.map(b => b[0] + b[2])) + .01);
        const bottom = Math.min(1, Math.max(...visibleBounds.map(b => b[1] + b[3])) + .012);
        card.style.setProperty('--plate-x', (x * 100) + '%');
        card.style.setProperty('--plate-y', (y * 100) + '%');
        card.style.setProperty('--plate-w', ((right - x) * 100) + '%');
        card.style.setProperty('--plate-h', ((bottom - y) * 100) + '%');
      } else {
        card.style.setProperty('--plate-h', '0%');
      }
    }

    function fitElementToBox(el, baseSizePx, minSizePx) {
      if (!el || el.style.display === 'none') return;
      const maxH = el.clientHeight;
      const maxW = el.clientWidth;
      if (!maxH || !maxW) return;
      el.style.fontSize = baseSizePx + 'px';
      if (el.scrollHeight <= maxH + 1 && el.scrollWidth <= maxW + 1) return;
      let low = minSizePx;
      let high = baseSizePx;
      for (let i = 0; i < 10; i++) {
        const mid = (low + high) / 2;
        el.style.fontSize = mid + 'px';
        if (el.scrollHeight <= maxH + 1 && el.scrollWidth <= maxW + 1) {
          low = mid;
        } else {
          high = mid;
        }
      }
      el.style.fontSize = low + 'px';
    }

    function fitAllRegions() {
      if (!card || !card.classList.contains('positioned-regions')) return;
      const vh = window.innerHeight / 100;
      const baseBodySize = (currentTypography && currentTypography.fontSize) || 24;
      const titleScale = (currentLayout && currentLayout.titleSpec && currentLayout.titleSpec.fontSizeScale) || 0.45;
      const bodyScale = (currentLayout && currentLayout.bodySpec && currentLayout.bodySpec.fontSizeScale) || 1.0;
      const footerScale = (currentLayout && currentLayout.footerSpec && currentLayout.footerSpec.fontSizeScale) || 0.38;
      if (headerRow) {
        fitElementToBox(headerRow, baseBodySize * titleScale * 100 / 204 * vh, 8);
      }
      if (body) {
        fitElementToBox(body, baseBodySize * bodyScale * 100 / 204 * vh, 10);
      }
      if (footer) {
        fitElementToBox(footer, baseBodySize * footerScale * 100 / 204 * vh, 8);
      }
    }

    window.addEventListener('resize', fitAllRegions);

    function stripChords(text) {
      if (!text) return '';
      return text.replace(/\\[[A-G][#b]?(?:m|maj|min|dim|aug|sus|add)?[0-9]*(?:\\/[A-G][#b]?)?\\]/g, '');
    }

    function applyTypography(typo) {
      if (!typo) return;
      currentTypography = typo;

      if (typo.fontFamily && card) {
        card.style.fontFamily = `"\${typo.fontFamily}", -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif`;
      }

      const bodyScale = (currentLayout && currentLayout.bodySpec && currentLayout.bodySpec.fontSizeScale) ? currentLayout.bodySpec.fontSizeScale : 1.0;
      const baseBodySize = typo.fontSize || 24;
      const positioned = card && card.classList.contains('positioned-regions');
      if (header) header.style.fontSize = positioned
        ? ''
        : '';
      if (footer) footer.style.fontSize = positioned
        ? ''
        : '';
      if (body) {
        body.style.fontSize = positioned
          ? (baseBodySize * bodyScale * 100 / 204) + 'vh'
          : Math.round(baseBodySize * bodyScale) + 'px';
        if (typo.isBold !== undefined) {
          body.style.fontWeight = typo.isBold ? '700' : '500';
        }
        if (typo.isItalic !== undefined) {
          body.style.fontStyle = typo.isItalic ? 'italic' : 'normal';
        }
        if (typo.colorHex) {
          let hex = typo.colorHex.replace('#', '');
          if (hex.length === 8) {
            const a = parseInt(hex.substring(0, 2), 16) / 255;
            const r = parseInt(hex.substring(2, 4), 16);
            const g = parseInt(hex.substring(4, 6), 16);
            const b = parseInt(hex.substring(6, 8), 16);
            body.style.color = `rgba(\${r}, \${g}, \${b}, \${a})`;
          } else {
            body.style.color = `#\${hex}`;
          }
        }
      }
      fitAllRegions();
    }

    function renderSlide() {
      if (!currentSlide || !isDisplayed) {
        card.classList.remove('visible');
        stopPlateShader();
        if (cueHint) cueHint.style.display = isObs || suppressCueHint ? 'none' : 'flex';
        return;
      }

      if (cueHint) cueHint.style.display = 'none';
      const headerText = (currentSlide.header || '').trim();
      const footerText = (currentSlide.footer || '').trim();
      const titleVisible = (!currentLayout || !currentLayout.titleSpec || currentLayout.titleSpec.visible !== false) && headerText.length > 0;
      const footerVisible = (!currentLayout || !currentLayout.footerSpec || currentLayout.footerSpec.visible !== false) && footerText.length > 0;
      const bodyVisible = (!currentLayout || !currentLayout.bodySpec || currentLayout.bodySpec.visible !== false) && currentSlide.template !== 'blank_canvas';

      header.textContent = headerText;
      headerRow.style.display = titleVisible ? 'flex' : 'none';
      footer.textContent = footerText;
      footer.style.display = footerVisible ? 'block' : 'none';

      body.classList.remove('template-key-quote', 'template-scripture-callout');
      if (currentSlide.template === 'key_quote') body.classList.add('template-key-quote');
      if (currentSlide.template === 'scripture_callout') body.classList.add('template-scripture-callout');

      const bullets = Array.isArray(currentSlide.bullets) ? currentSlide.bullets : [];
      if (bullets.length > 0) {
        const isProgressive = currentSlide.isProgressiveReveal && currentSlide.visibleStep > 0;
        const visibleCount = isProgressive
          ? Math.max(1, Math.min(currentSlide.visibleStep, bullets.length))
          : bullets.length;
        const itemsHtml = [];
        for (let idx = 0; idx < visibleCount; idx++) {
          const isCurrent = isProgressive && idx === visibleCount - 1;
          const isDimmed = isProgressive && currentSlide.dimPreviousBullets && !isCurrent;
          const marker = currentSlide.numberedBullets ? `\${idx + 1}.` : '•';
          const cls = `bullet-item\${isCurrent ? ' current' : ''}\${isDimmed ? ' dimmed' : ''}`;
          itemsHtml.push(`<div class="\${cls}"><span class="bullet-marker">\${marker}</span><span>\${escapeHtml(bullets[idx])}</span></div>`);
        }
        body.innerHTML = `<div class="bullet-list">\${itemsHtml.join('')}</div>`;
      } else {
        const isSong = (currentSlide.category || '').toUpperCase() === 'SONG';
        const rawText = (!isSong || currentSlide.showChords)
          ? (currentSlide.body || '')
          : stripChords(currentSlide.body || '');
        const displayText = (currentSlide.template === 'key_quote' || currentSlide.template === 'scripture_callout') && rawText
          ? `“\${rawText}”`
          : rawText;
        body.innerHTML = buildAnnotatedHtml(displayText, currentAnnotations);
      }
      body.style.display = bodyVisible && body.textContent.trim().length > 0 ? 'block' : 'none';

      updatePlateBounds();
      card.classList.add('visible');
      syncPlateShader();
      requestAnimationFrame(fitAllRegions);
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
        if (ann.types.includes('markerHighlight')) classes.push(currentLayout?.semanticHighlight !== false ? 'annotation-semantic' : 'annotation-highlight');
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
            isDisplayed = packet.screenState === 'DISPLAYED' || packet.screenState === 'FROZEN';
            isFrozen = packet.screenState === 'FROZEN';
            suppressCueHint = packet.screenState === 'TEXTCLEARED' || packet.screenState === 'BLACKSCREEN' || packet.screenState === 'LOGOSCREEN';
            currentPlateShader = packet.plateShader || null;
            if (packet.layout) applyLayout(packet.layout);
            if (packet.typography) applyTypography(packet.typography);
            renderSlide();
          } else if (rawType === 'ANNOTATION_DELTA' || normalized === 'ANNOTATIONDELTA') {
            currentAnnotations = packet.annotations || [];
            renderSlide();
          } else if (rawType === 'TYPOGRAPHY_UPDATE' || normalized === 'TYPOGRAPHYUPDATE') {
            if (packet.typography) applyTypography(packet.typography);
          } else if (rawType === 'LAYOUT_UPDATE' || normalized === 'LAYOUTUPDATE') {
            currentPlateShader = packet.plateShader || null;
            if (packet.layout) {
              applyLayout(packet.layout);
              if (currentSlide && isDisplayed) renderSlide();
            }
          }
        } catch (e) {
          console.error('Error parsing broadcast packet:', e);
        }
      };

      ws.onclose = () => {
        if (wsStatusDot) wsStatusDot.classList.remove('online');
        if (wsStatusText) wsStatusText.textContent = 'Disconnected';
        card.classList.remove('visible');
        stopPlateShader();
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
