# Broadcast, Multi-Monitor, & Native NDI Specification

---

## 1. Multi-Monitor Projector Window Management

Replacing legacy `VideoPsalm.FormScreen` (`System.Windows.Forms.Form`) across **Windows, Linux, and macOS** requires exact physical monitor coordinate placement and borderless fullscreen lifecycle control.

### 1.1 Display Discovery (`screen_retriever`)
1. On startup (and whenever `DisplayListener.onDisplayAdded` / `onDisplayRemoved` fires), `DisplayManager` enumerates all connected physical displays:
   * `Display.id`, `Display.name`, `Display.size`, `Display.visiblePosition`, `Display.scaleFactor`.
2. If $\ge 2$ displays are detected, `DisplayManager` defaults the **Target Projector Display** to the first non-primary display (Monitor 2).
3. Supports custom overscan/margin offsets (`leftMargin`, `topMargin`, `rightMargin`, `bottomMargin`) matching legacy `FormScreen.SetBoundsCore` for physical projectors with bezel clipping.

### 1.2 Secondary Projector Window Lifecycle (`desktop_multi_window` + `window_manager`)
When the operator toggles **"Projector Live"** (or automatically on startup):
1. Spawn or reuse secondary window via `DesktopMultiWindow.createWindow(jsonEncode({'windowType': 'projector'}))`.
2. Inside the secondary window's entry point:
   * Configure borderless fullscreen on the target monitor bounds:
     ```dart
     await windowManager.ensureInitialized();
     await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
     await windowManager.setSkipTaskbar(true);
     await windowManager.setAlwaysOnTop(true);
     await windowManager.setBounds(targetMonitorRect);
     await windowManager.show();
     ```
3. The secondary window renders `ProjectorOutputApp`, which listens to `BroadcastHub` and renders `VirtualSlideCanvas` at the monitor's native refresh rate (60Hz / 120Hz).

---

## 2. Local Broadcast Hub & Real-Time State Sync Protocol

`BroadcastHub` runs inside the primary Studio process and synchronizes all local and network outputs using a unified state envelope.

### 2.1 Transport Channels
1. **Desktop IPC (`DesktopMultiWindow.invokeMethod`):** Zero-network-stack memory pipe between the Main Studio Window and local Projector / Stage windows (`< 1ms` latency).
2. **Embedded WebSocket Server (`shelf_web_socket` on port `7777`):**
   * `ws://localhost:7777/ws/live` — Pushes real-time slide & annotation updates to OBS Browser Sources and Wi-Fi Stage tablets.
   * `http://localhost:7777/overlay` — Serves a zero-CPU transparent HTML5/Canvas lower-third receiver for OBS Studio.
   * `http://localhost:7777/stage` — Serves a responsive Stage Confidence Monitor web app (Current Slide, Next Slide, Chords, Live Clock, Countdown Timer, Booth Alert Banner).

### 2.2 Wire Protocol Payload (`LiveBroadcastPacket`)
```json
{
  "type": "SLIDE_UPDATE",
  "sequence": 1042,
  "timestamp": 1792108800123,
  "screenState": "DISPLAYED",
  "slide": {
    "id": "bible_kjv_43_3_16",
    "category": "BIBLE",
    "header": "John 3:16 (KJV)",
    "body": "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.",
    "footer": "King James Version (Public Domain)",
    "verseNumber": 16,
    "chordsEnabled": false
  },
  "annotations": [
    {
      "id": "ann_01",
      "startOffset": 3,
      "endOffset": 27,
      "types": ["markerHighlight", "bold", "spotlightDim"],
      "customHighlightColorArgb": 4294286859
    }
  ],
  "background": {
    "type": "SHADER",
    "shaderId": "aurora_flow",
    "primaryColorArgb": 4279183162,
    "secondaryColorArgb": 4280168818
  },
  "transition": {
    "type": "CROSS_FADE",
    "durationMs": 280
  }
}
```
> [!TIP]
> When the operator adds or clears a live verse highlight, we emit an ultra-compact `"type": "ANNOTATION_DELTA"` packet containing **only** the `annotations` array (`< 180 bytes`), triggering an instant 60fps highlight wipe without resetting the slide transition!

---

## 3. Native NDI Broadcast Pipeline (`dart:ffi`)

To integrate directly with pro broadcast switchers (vMix, OBS via NDI, TriCaster, Blackmagic ATEM via NDI converters), the app includes a native `dart:ffi` binding to the royalty-free **NDI SDK (`Processing.NDI.Lib`)**.

### 3.1 Platform Dynamic Libraries
* **Windows:** `Processing.NDI.Lib.x64.dll`
* **macOS:** `libndi.dylib`
* **Linux:** `libndi.so`

*(Graceful Fallback: If the NDI runtime DLL is not present on the machine, the app still runs normally and prompts the user only if they toggle on the NDI Output switch).*

### 3.2 Zero-Jank Dirty-Frame Capture & Double-Buffered Send
Sending 1920×1080 RGBA frames at 60fps blindly would copy `~497 MB/sec` of pixel data. Instead, we use **Dirty-Frame Pacing + Native Double Buffering**:

```mermaid
sequenceDiagram
    participant Canvas as Offscreen NDI RepaintBoundary
    participant Main as Main Isolate (UI Thread)
    participant NDI as NDI Sender Isolate (Background)
    participant C_Lib as Processing.NDI.Lib (Native Thread)

    Note over Canvas,Main: Only captures when Slide, Highlight Animation, or Video Frame ticks!
    Canvas->>Main: boundary.toImage(pixelRatio: 1.0)
    Main->>Main: image.toByteData(format: ImageByteFormat.rawRgba)
    Main->>NDI: TransferableTypedData.fromList([rgbaBytes])
    NDI->>NDI: Copy into inactive Native Buffer (Buffer A or B)
    NDI->>C_Lib: NDIlib_send_send_video_async_v2(sender, &frameStruct)
    Note over C_Lib: NDI compresses & transmits over LAN with full Alpha channel
```

1. **Full Alpha Channel Support (`NDIlib_FourCC_type_RGBA`):**
   * When the operator chooses the **"NDI Lower-Third Overlay"** template, the `BackgroundLayer` is omitted (`Colors.transparent`).
   * The captured `ui.Image` preserves exact per-pixel alpha values (including smooth 8-bit alpha gradients on text drop shadows and semi-transparent marker highlights!).
2. **Dirty-Frame Optimization:**
   * When a static lower-third verse is on screen and its 250ms entrance/highlight animation finishes, `NdiSenderService` **stops calling `boundary.toImage()`** and simply re-submits the existing native pointer at a low keep-alive cadence—dropping NDI GPU/CPU capture overhead to **0%**.
