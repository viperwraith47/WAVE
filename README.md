# WAVE — Gesture Control Web App

A futuristic, Jarvis/Iron Man-style gesture control interface built with **MediaPipe HandLandmarker**, **Tailwind CSS**, and vanilla JavaScript. Control your browser with hand gestures — no build step required.

![WAVE Demo](https://img.shields.io/badge/WAVE-Gesture_Control-00d4ff?style=for-the-badge&logo=data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjMDBkNGZmIiBzdHJva2Utd2lkdGg9IjIiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCIgc3Ryb2tlLWxpbmVqb2luPSJyb3VuZCI+PHBhdGggZD0iTTIgMTJjMC01LjUgNC41LTEwIDEwLTEwczEwIDQuNSAxMCAxMC00LjUgMTAtMTAgMTBTMiAxNy41IDIgMTJ6Ii8+PHBhdGggZD0iTTEyIDJhMTAgMTAgMCAwIDAgMCAyMCIvPjxwYXRoIGQ9Ik0xMiAyYTEwIDEwIDAgMCAxIDAgMjAiLz48L3N2Zz4=)

## ✨ Features

| Feature | Description |
|---------|-------------|
| 🎯 **7 Gestures** | Open Palm, Pinch, Pinch+Drag, Peace Sign, Fist, Thumbs Up, Wave Mode Toggle |
| 🖱️ **Virtual Cursor** | Smooth index-finger tracking with EMA smoothing |
| 🎤 **Voice Feedback** | Web Speech API announces each gesture |
| 🎛️ **Calibration** | Hold Open Palm for 2s to set personal hand scale |
| 💾 **Persistence** | Settings saved to localStorage (sensitivity, calibration, wave mode) |
| 📊 **Live Stats** | FPS counter, hand confidence, gesture confidence bar |
| 🌙 **Dark UI** | Neon cyan, glassmorphism, Iron Man aesthetic |
| ⚡ **No Build** | Single HTML file + CDN dependencies |

## 🚀 Quick Start

### Option 1: Python (Recommended)
```bash
cd WAVE
python3 -m http.server 8080
```
Open http://localhost:8080

### Option 2: Node.js
```bash
cd WAVE
npx serve .
```
Open the URL shown (typically http://localhost:3000)

### Option 3: VS Code Live Server
1. Install "Live Server" extension
2. Right-click `index.html` → "Open with Live Server"

### Option 4: Any Static Server
```bash
# PHP
php -S localhost:8080

# Ruby
ruby -run -e httpd . -p 8080

# Go
go run github.com/gaoel/makeweb@latest -port 8080
```

## 🎮 Gesture Reference

| Gesture | Hand Pose | Action | Description |
|---------|-----------|--------|-------------|
| **Open Palm** | ✋ All fingers extended | **MOVE / WAKE** | Virtual cursor follows index fingertip |
| **Pinch** | 🤏 Thumb + Index tips touch (< 5cm) | **CLICK** | Simulates mouse click at cursor position |
| **Pinch + Drag** | 🤏➡️ Hold pinch, move vertically | **DRAG / SCROLL** | Vertical movement scrolls page |
| **Peace Sign** | ✌️ Index + Middle extended | **SCROLL UP** | Scrolls page up smoothly |
| **Fist** | ✊ All fingers curled | **PAUSE / STOP** | Hides cursor, pauses tracking |
| **Thumbs Up** | 👍 Thumb extended upward | **SEND / ENTER** | Simulates Enter key press |
| **Wave Mode** | ✋ Hold Open Palm 1.5s | **TOGGLE** | Enables/disables continuous cursor tracking |

## ⌨️ Keyboard Shortcuts

| Key | Action |
|-----|--------|
| `Space` | Start/Stop Camera |
| `C` | Start Calibration |
| `W` | Toggle Wave Mode |
| `Escape` | Stop drag, hide cursor |

## ⚙️ Configuration

Adjust in `app.js` → `CONFIG` object:

```javascript
const CONFIG = {
  // Detection thresholds
  pinchThreshold: 0.05,           // Pinch distance (normalized)
  fingerExtendedThreshold: 0.5,   // Finger extension sensitivity

  // Smoothing
  smoothingFactor: 0.3,           // Cursor EMA (0-1, lower = smoother)
  debounceMs: 300,                // Gesture debounce time
  holdDurationMs: 1500,           // Wave mode hold time

  // Calibration
  calibrationDurationMs: 2000,    // Calibration hold time
  calibrationSamples: 30,         // Samples to average

  // Speech
  speechRate: 1.0,
  speechPitch: 1.0,
  speechVolume: 0.8,
};
```

## 🔧 Technical Details

### Architecture
```
index.html    → Structure, Tailwind config, CDN imports
style.css     → Jarvis theme, animations, glassmorphism
app.js        → MediaPipe integration, gesture logic, state management
```

### MediaPipe HandLandmarker
- **Model**: `hand_landmarker.task` (float16, 21 landmarks)
- **Delegate**: GPU (WebGL) for real-time performance
- **Running Mode**: VIDEO (frame-by-frame with timestamps)
- **Max Hands**: 1 (optimized for single-user control)

### Gesture Detection Algorithm
1. **Landmark Extraction** → 21 3D points per frame
2. **Finger State Analysis** → Extended/curled per finger (tip vs PIP/MCP)
3. **Geometric Checks** → Distances, angles, relative positions
4. **Temporal Smoothing** → EMA for cursor, debounce for gestures
5. **Action Execution** → DOM events, scroll, speech

### Browser Compatibility
| Browser | Support |
|---------|---------|
| Chrome 88+ | ✅ Full |
| Edge 88+ | ✅ Full |
| Firefox 78+ | ✅ Full |
| Safari 14+ | ✅ Full* |
| Mobile Chrome | ✅ Full |

*Safari requires HTTPS for camera access

### Performance Targets
- **FPS**: 30+ on modern hardware (GPU delegate)
- **Latency**: <100ms gesture-to-action
- **Memory**: <50MB typical

## 🛡️ Privacy & Security

- **No data leaves your browser** — all processing local
- **Camera access** requires explicit user permission
- **localStorage** only stores preferences (no biometrics)
- **No tracking, analytics, or network requests** after initial CDN loads

## 🐛 Troubleshooting

### Camera not starting
- ✅ Allow camera permission in browser
- ✅ Use HTTPS or `localhost` (required for `getUserMedia`)
- ✅ Check no other app is using camera
- ✅ Try `navigator.mediaDevices.enumerateDevices()` in console

### Low FPS / Laggy
- 🔧 Reduce video resolution in `getUserMedia` constraints
- 🔧 Switch delegate to `'CPU'` in CONFIG if GPU issues
- 🔧 Close other GPU-heavy tabs
- 🔧 Ensure hardware acceleration enabled in browser

### Gestures not detecting
- 🔧 Run **Calibration** (hold Open Palm 2s)
- 🔧 Adjust **Sensitivity** slider
- 🔧 Ensure good lighting, plain background
- 🔧 Keep hand 30-80cm from camera

### No voice feedback
- 🔧 Click page once to enable Web Speech API (autoplay policy)
- 🔧 Check system volume & browser mute
- 🔧 Try different voice in `speechSynthesis.getVoices()`

### Model fails to load
- 🔧 Check network (CDN may be blocked)
- 🔧 Open DevTools → Network → filter "mediapipe"
- 🔧 Try VPN if Google storage blocked in region

## 📁 Project Structure

```
WAVE/
├── index.html      # Main HTML + Tailwind config
├── style.css       # Jarvis theme, animations, utilities
├── app.js          # Core logic (ES Module)
└── README.md       # This file
```

## 🔮 Roadmap

- [ ] Multi-hand support
- [ ] Custom gesture recording
- [ ] WebSocket relay for remote control
- [ ] Electron/Tauri desktop wrapper
- [ ] Gesture macros (sequences → actions)
- [ ] Eye tracking integration (MediaPipe FaceLandmarker)

## 📄 License

MIT License — Free for personal and commercial use.

## 🙏 Acknowledgments

- **MediaPipe** — Google's ML pipeline for hand tracking
- **Tailwind CSS** — Utility-first styling
- **Inter Font** — Rasmus Andersson
- **Material Symbols** — Google Fonts
- **Inspiration** — Iron Man JARVIS UI concepts

---

**Built with 🤘 for the future of human-computer interaction**

*Wave your hand. Control the web.*