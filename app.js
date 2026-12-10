/**
 * WAVE - Gesture Control Web App
 * MediaPipe HandLandmarker + Virtual Cursor + Voice Feedback
 * Single-file ES Module - No Build Step Required
 */

// ============================================================
// CONFIGURATION & CONSTANTS
// ============================================================

const CONFIG = {
  // MediaPipe Model
  modelPath: 'https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task',
  delegate: 'GPU', // 'CPU' | 'GPU'

  // Hand Detection
  maxHands: 1,
  minHandDetectionConfidence: 0.5,
  minHandPresenceConfidence: 0.5,
  minTrackingConfidence: 0.5,

  // Gesture Thresholds
  pinchThreshold: 0.05,        // Distance between thumb tip (4) and index tip (8)
  fingerExtendedThreshold: 0.5, // Y difference for extended fingers (normalized)
  thumbExtendedThreshold: 0.3,  // X difference for thumb extension

  // Smoothing & Debouncing
  smoothingFactor: 0.3,        // EMA smoothing for cursor position (0-1)
  debounceMs: 300,             // Gesture debounce time
  holdDurationMs: 1500,        // Hold duration for WAVE MODE toggle

  // Calibration
  calibrationDurationMs: 2000, // Time to hold open palm for calibration
  calibrationSamples: 30,      // Number of samples to average

  // UI
  fpsUpdateInterval: 500,      // FPS counter update interval
  logMaxEntries: 50,           // Maximum action log entries

  // View Modes
  viewMode: 'preview',         // 'preview' | 'tracking' | 'combined'

  // Speech
  speechRate: 1.0,
  speechPitch: 1.0,
  speechVolume: 0.8,
};

// Gesture Definitions
const GESTURES = {
  OPEN_PALM: { id: 'open_palm', name: 'Open Palm', icon: 'pan_tool', description: 'Move — cursor follows index fingertip', action: 'move' },
  PINCH: { id: 'pinch', name: 'Pinch', icon: 'tap_and_play', description: 'Click — thumb + index pinch', action: 'click' },
  PINCH_DRAG: { id: 'pinch_drag', name: 'Pinch + Drag', icon: 'drag_pan', description: 'Drag / scroll — vertical movement scrolls', action: 'drag' },
  PEACE: { id: 'peace', name: 'Peace Sign', icon: 'self_improvement', description: 'Scroll up — index + middle extended', action: 'scroll_up' },
  FIST: { id: 'fist', name: 'Fist', icon: 'gpp_bad', description: 'Pause — all fingers curled', action: 'pause' },
  THUMBS_UP: { id: 'thumbs_up', name: 'Thumbs Up', icon: 'thumb_up', description: 'Enter — thumb extended up', action: 'enter' },
  WAVE_MODE: { id: 'wave_mode', name: 'Wave Mode', icon: 'waves', description: 'Toggle wave mode — hold open palm 1.5s', action: 'toggle_wave_mode' },
};

// Landmark Indices (MediaPipe Hand Landmarker)
const LANDMARKS = {
  WRIST: 0,
  THUMB_CMC: 1, THUMB_MCP: 2, THUMB_IP: 3, THUMB_TIP: 4,
  INDEX_MCP: 5, INDEX_PIP: 6, INDEX_DIP: 7, INDEX_TIP: 8,
  MIDDLE_MCP: 9, MIDDLE_PIP: 10, MIDDLE_DIP: 11, MIDDLE_TIP: 12,
  RING_MCP: 13, RING_PIP: 14, RING_DIP: 15, RING_TIP: 16,
  PINKY_MCP: 17, PINKY_PIP: 18, PINKY_DIP: 19, PINKY_TIP: 20,
};

// Finger landmark groups for extension detection
const FINGERS = {
  thumb: [LANDMARKS.THUMB_CMC, LANDMARKS.THUMB_MCP, LANDMARKS.THUMB_IP, LANDMARKS.THUMB_TIP],
  index: [LANDMARKS.INDEX_MCP, LANDMARKS.INDEX_PIP, LANDMARKS.INDEX_DIP, LANDMARKS.INDEX_TIP],
  middle: [LANDMARKS.MIDDLE_MCP, LANDMARKS.MIDDLE_PIP, LANDMARKS.MIDDLE_DIP, LANDMARKS.MIDDLE_TIP],
  ring: [LANDMARKS.RING_MCP, LANDMARKS.RING_PIP, LANDMARKS.RING_DIP, LANDMARKS.RING_TIP],
  pinky: [LANDMARKS.PINKY_MCP, LANDMARKS.PINKY_PIP, LANDMARKS.PINKY_DIP, LANDMARKS.PINKY_TIP],
};

// ============================================================
// STATE MANAGEMENT
// ============================================================

const state = {
  // MediaPipe
  handLandmarker: null,
  video: null,
  canvas: null,
  ctx: null,
  animationFrameId: null,
  lastFrameTime: 0,
  fps: 0,
  frameCount: 0,

  // Detection Results
  latestResults: null,
  handConfidence: 0,

  // View Mode
  viewMode: 'preview', // 'preview' | 'tracking' | 'combined'
  trackingActive: false,

  // Calibration
  isCalibrating: false,
  calibrationStartTime: 0,
  calibrationSamples: [],
  handScale: 1.0, // Normalized hand size from calibration
  calibrationLoaded: false,

  // Gesture State
  currentGesture: null,
  previousGesture: null,
  gestureStartTime: 0,
  gestureHoldStartTime: 0,
  lastGestureChangeTime: 0,
  debouncedGesture: null,
  waveModeActive: false,

  // Cursor
  cursorPosition: { x: 0, y: 0 },
  smoothedCursorPosition: { x: 0, y: 0 },
  cursorVisible: false,
  isDragging: false,
  dragStartPosition: { x: 0, y: 0 },
  lastScrollY: 0,

  // Smoothing History
  positionHistory: [],
  maxHistoryLength: 5,

  // Speech
  speechSynthesis: window.speechSynthesis,
  speechQueue: [],
  isSpeaking: false,
  lastSpokenGesture: null,
  speechCooldown: 1000, // Min time between speech

  // Settings (from localStorage)
  sensitivity: 0.5,
  cameraEnabled: false,

  // DOM Elements (cached)
  elements: {},
};

// ============================================================
// UTILITY FUNCTIONS
// ============================================================

// Distance between two 3D landmarks
function getDistance(lm1, lm2) {
  const dx = lm1.x - lm2.x;
  const dy = lm1.y - lm2.y;
  const dz = lm1.z - lm2.z;
  return Math.sqrt(dx * dx + dy * dy + dz * dz);
}

// Distance between two 2D points (normalized coordinates)
function getDistance2D(p1, p2) {
  const dx = p1.x - p2.x;
  const dy = p1.y - p2.y;
  return Math.sqrt(dx * dx + dy * dy);
}

// Check if finger is extended (tip is significantly above PIP joint in Y)
function isFingerExtended(landmarks, fingerName, threshold = CONFIG.fingerExtendedThreshold) {
  const indices = FINGERS[fingerName];
  if (!indices) return false;

  const tip = landmarks[indices[3]];
  const pip = landmarks[indices[1]];
  const mcp = landmarks[indices[0]];

  // For thumb, check X distance from MCP (horizontal extension)
  if (fingerName === 'thumb') {
    const tipX = tip.x;
    const mcpX = mcp.x;
    const wristX = landmarks[LANDMARKS.WRIST].x;
    // Thumb extended if tip is further from wrist than MCP
    return Math.abs(tipX - wristX) > Math.abs(mcpX - wristX) * (1 + threshold);
  }

  // For other fingers, check Y position (tip above PIP = extended)
  // Note: Y increases downward in image coordinates
  return (pip.y - tip.y) > threshold * (pip.y - mcp.y);
}

// Get all finger extension states
function getFingerStates(landmarks) {
  return {
    thumb: isFingerExtended(landmarks, 'thumb'),
    index: isFingerExtended(landmarks, 'index'),
    middle: isFingerExtended(landmarks, 'middle'),
    ring: isFingerExtended(landmarks, 'ring'),
    pinky: isFingerExtended(landmarks, 'pinky'),
  };
}

// Count extended fingers
function countExtendedFingers(fingerStates) {
  return Object.values(fingerStates).filter(Boolean).length;
}

// Exponential Moving Average smoothing
function emaSmooth(current, target, factor) {
  return {
    x: current.x + (target.x - current.x) * factor,
    y: current.y + (target.y - current.y) * factor,
  };
}

// Clamp value between min and max
function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

// Format timestamp for log
function formatTime(date = new Date()) {
  return date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false });
}

// Generate unique ID for log entries
function generateId() {
  return `${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
}

// Debounce function
function debounce(fn, delay) {
  let timeoutId;
  return (...args) => {
    clearTimeout(timeoutId);
    timeoutId = setTimeout(() => fn(...args), delay);
  };
}

// Throttle function
function throttle(fn, limit) {
  let inThrottle;
  return (...args) => {
    if (!inThrottle) {
      fn(...args);
      inThrottle = true;
      setTimeout(() => (inThrottle = false), limit);
    }
  };
}

// ============================================================
// LOCALSTORAGE PERSISTENCE
// ============================================================

const STORAGE_KEY = 'wave_settings';

function loadSettings() {
  try {
    const stored = localStorage.getItem(STORAGE_KEY);
    if (stored) {
      const settings = JSON.parse(stored);
      state.sensitivity = settings.sensitivity ?? CONFIG.pinchThreshold;
      state.handScale = settings.handScale ?? 1.0;
      state.calibrationLoaded = settings.calibrated ?? false;
      state.waveModeActive = settings.waveModeActive ?? false;
      console.log('[WAVE] Settings loaded:', settings);
    }
  } catch (e) {
    console.warn('[WAVE] Failed to load settings:', e);
  }
}

function saveSettings() {
  try {
    const settings = {
      sensitivity: state.sensitivity,
      handScale: state.handScale,
      calibrated: state.calibrationLoaded,
      waveModeActive: state.waveModeActive,
      timestamp: Date.now(),
    };
    localStorage.setItem(STORAGE_KEY, JSON.stringify(settings));
    console.log('[WAVE] Settings saved:', settings);
  } catch (e) {
    console.warn('[WAVE] Failed to save settings:', e);
  }
}

// ============================================================
// SPEECH SYNTHESIS
// ============================================================

function speak(text, options = {}) {
  if (!state.speechSynthesis) return;

  // Cooldown to prevent spam
  const now = Date.now();
  if (state.lastSpokenGesture && now - state.lastSpokenGesture < state.speechCooldown) {
    return;
  }

  // Cancel any pending speech
  state.speechSynthesis.cancel();

  const utterance = new SpeechSynthesisUtterance(text);
  utterance.rate = options.rate ?? CONFIG.speechRate;
  utterance.pitch = options.pitch ?? CONFIG.speechPitch;
  utterance.volume = options.volume ?? CONFIG.speechVolume;
  utterance.lang = 'en-US';

  // Prefer a more natural voice if available
  const voices = state.speechSynthesis.getVoices();
  const preferredVoice = voices.find(v => v.name.includes('Google') || v.name.includes('Microsoft') || v.name.includes('Samantha') || v.name.includes('Alex'));
  if (preferredVoice) utterance.voice = preferredVoice;

  utterance.onstart = () => { state.isSpeaking = true; };
  utterance.onend = () => { state.isSpeaking = false; };
  utterance.onerror = () => { state.isSpeaking = false; };

  state.lastSpokenGesture = now;
  state.speechSynthesis.speak(utterance);
}

// ============================================================
// GESTURE DETECTION LOGIC
// ============================================================

function detectGesture(landmarks) {
  if (!landmarks || landmarks.length < 21) return null;

  const fingerStates = getFingerStates(landmarks);
  const extendedCount = countExtendedFingers(fingerStates);
  const pinchDistance = getDistance(landmarks[LANDMARKS.THUMB_TIP], landmarks[LANDMARKS.INDEX_TIP]);

  // Scale threshold by calibrated hand size
  const scaledPinchThreshold = CONFIG.pinchThreshold * state.handScale * (1 + (0.5 - state.sensitivity));

  // Gesture: FIST - No fingers extended
  if (extendedCount === 0) {
    return { ...GESTURES.FIST, confidence: 0.95, raw: { pinchDistance, extendedCount, fingerStates } };
  }

  // Gesture: THUMBS_UP - Only thumb extended, pointing up
  if (extendedCount === 1 && fingerStates.thumb) {
    const thumbTip = landmarks[LANDMARKS.THUMB_TIP];
    const wrist = landmarks[LANDMARKS.WRIST];
    // Thumb tip should be above wrist (Y smaller = higher up)
    if (thumbTip.y < wrist.y - 0.05) {
      return { ...GESTURES.THUMBS_UP, confidence: 0.9, raw: { pinchDistance, extendedCount, fingerStates } };
    }
  }

  // Gesture: PEACE - Index and middle extended, others curled
  if (extendedCount === 2 && fingerStates.index && fingerStates.middle && !fingerStates.ring && !fingerStates.pinky) {
    return { ...GESTURES.PEACE, confidence: 0.9, raw: { pinchDistance, extendedCount, fingerStates } };
  }

  // Gesture: PINCH - Thumb + Index tips close, others curled
  if (pinchDistance < scaledPinchThreshold) {
    const otherExtended = fingerStates.middle || fingerStates.ring || fingerStates.pinky;
    if (!otherExtended) {
      // Check if it's a drag (movement while pinching)
      const isDrag = state.isDragging || (state.currentGesture?.id === 'pinch' && state.cursorVisible);
      return {
        ...(isDrag ? GESTURES.PINCH_DRAG : GESTURES.PINCH),
        confidence: 0.95,
        raw: { pinchDistance, extendedCount, fingerStates, isDrag }
      };
    }
  }

  // Gesture: OPEN_PALM - All fingers extended (or at least 4)
  if (extendedCount >= 4) {
    return { ...GESTURES.OPEN_PALM, confidence: 0.85, raw: { pinchDistance, extendedCount, fingerStates } };
  }

  return null;
}

// Debounced gesture detection
function updateDebouncedGesture(detectedGesture) {
  const now = Date.now();

  if (detectedGesture) {
    // New gesture detected
    if (!state.currentGesture || state.currentGesture.id !== detectedGesture.id) {
      state.currentGesture = detectedGesture;
      state.gestureStartTime = now;
      state.gestureHoldStartTime = now;
    } else {
      // Same gesture continuing
      // Check for hold (WAVE MODE toggle)
      if (detectedGesture.id === 'open_palm' && now - state.gestureHoldStartTime >= CONFIG.holdDurationMs) {
        if (!state.waveModeTriggered) {
          state.waveModeTriggered = true;
          toggleWaveMode();
        }
      } else if (detectedGesture.id !== 'open_palm') {
        state.waveModeTriggered = false;
        state.gestureHoldStartTime = now;
      }
    }

    // Debounce: only commit after debounceMs
    if (now - state.lastGestureChangeTime >= CONFIG.debounceMs) {
      if (state.debouncedGesture !== detectedGesture.id) {
        state.debouncedGesture = detectedGesture.id;
        state.lastGestureChangeTime = now;
        onGestureConfirmed(detectedGesture);
      }
    }
  } else {
    // No hand / no gesture
    if (state.currentGesture) {
      state.currentGesture = null;
      state.gestureStartTime = 0;
      state.waveModeTriggered = false;
    }
    state.debouncedGesture = null;
  }
}

// Handle confirmed gesture
function onGestureConfirmed(gesture) {
  console.log('[WAVE] Gesture confirmed:', gesture.name, gesture.confidence);

  // Execute gesture action
  executeGestureAction(gesture);

  // Speak gesture name (only for major gestures, not move)
  if (gesture.action !== 'move') {
    speak(gesture.name);
  }

  // Add to action log
  addToActionLog(gesture);

  // Update UI
  updateGestureUI(gesture);

  // Highlight gesture reference
  highlightGestureReference(gesture.id);
}

// Execute gesture action
function executeGestureAction(gesture) {
  const { action } = gesture;

  switch (action) {
    case 'move':
      // Cursor movement handled in updateCursor()
      break;

    case 'click':
      simulateClick();
      break;

    case 'drag':
      if (!state.isDragging) {
        state.isDragging = true;
        state.dragStartPosition = { ...state.smoothedCursorPosition };
        state.lastScrollY = window.scrollY;
        showClickAnimation();
      }
      handleDrag();
      break;

    case 'scroll_up':
      window.scrollBy({ top: -300, behavior: 'smooth' });
      break;

    case 'pause':
      // Pause tracking - hide cursor
      state.cursorVisible = false;
      break;

    case 'enter':
      simulateEnter();
      break;

    case 'toggle_wave_mode':
      // Handled in toggleWaveMode()
      break;
  }
}

// Simulate mouse click at cursor position
function simulateClick() {
  const x = state.smoothedCursorPosition.x * window.innerWidth;
  const y = state.smoothedCursorPosition.y * window.innerHeight;

  const event = new MouseEvent('click', {
    view: window,
    bubbles: true,
    cancelable: true,
    clientX: x,
    clientY: y,
  });

  const target = document.elementFromPoint(x, y);
  if (target) {
    target.dispatchEvent(event);
  }

  showClickAnimation();
}

// Simulate Enter key press
function simulateEnter() {
  const event = new KeyboardEvent('keydown', {
    key: 'Enter',
    code: 'Enter',
    keyCode: 13,
    which: 13,
    bubbles: true,
    cancelable: true,
  });
  document.dispatchEvent(event);

  // Also try on active element
  if (document.activeElement && document.activeElement !== document.body) {
    document.activeElement.dispatchEvent(event);
  }
}

// Handle drag/scroll
function handleDrag() {
  if (!state.isDragging) return;

  const currentY = state.smoothedCursorPosition.y * window.innerHeight;
  const deltaY = currentY - state.dragStartPosition.y * window.innerHeight;

  // Scroll based on vertical movement
  if (Math.abs(deltaY) > 5) {
    window.scrollBy({ top: deltaY * 0.5, behavior: 'auto' });
    state.dragStartPosition.y = state.smoothedCursorPosition.y;
  }
}

// End drag
function endDrag() {
  if (state.isDragging) {
    state.isDragging = false;
  }
}

// Show click animation on cursor
function showClickAnimation() {
  const anim = state.elements.clickAnimation;
  if (anim) {
    anim.classList.remove('animate-click-pulse');
    void anim.offsetWidth; // Force reflow
    anim.classList.add('animate-click-pulse');
  }
}

// Toggle Wave Mode
function toggleWaveMode() {
  state.waveModeActive = !state.waveModeActive;
  saveSettings();
  updateWaveModeUI();
  speak(state.waveModeActive ? 'Wave mode activated' : 'Wave mode deactivated');
  addToActionLog({ name: state.waveModeActive ? 'Wave Mode On' : 'Wave Mode Off', action: 'toggle_wave_mode', confidence: 1.0 });
}

// Add entry to action log
function addToActionLog(gesture) {
  const log = state.elements.actionLog;
  if (!log) return;

  // Remove placeholder if present
  const placeholder = log.querySelector('.log-placeholder');
  if (placeholder) placeholder.remove();

  const entry = document.createElement('div');
  entry.className = 'log-entry animate-slide-up';
  entry.dataset.id = generateId();

  const time = formatTime();
  const confidence = Math.round((gesture.confidence || 0) * 100);

  entry.innerHTML = `
    <span class="log-entry time">${time}</span>
    <span class="log-entry gesture">${gesture.name}</span>
    <span class="log-entry action">${gesture.action?.toUpperCase() || '—'}</span>
    <span class="log-entry confidence">${confidence}%</span>
  `;

  // Add to top
  log.insertBefore(entry, log.firstChild);

  // Limit entries
  while (log.children.length > CONFIG.logMaxEntries) {
    log.removeChild(log.lastChild);
  }
}

// ============================================================
// CURSOR MANAGEMENT
// ============================================================

function updateCursor(landmarks) {
  if (!landmarks || landmarks.length < 21) return;

  const indexTip = landmarks[LANDMARKS.INDEX_TIP];

  // Convert normalized coordinates to screen coordinates
  // Landmarks are in normalized image coordinates (0-1), mirrored
  // We need to map to viewport coordinates
  const rawX = 1 - indexTip.x; // Flip X because video is mirrored
  const rawY = indexTip.y;

  state.cursorPosition = { x: rawX, y: rawY };

  // Apply smoothing (EMA)
  state.smoothedCursorPosition = emaSmooth(
    state.smoothedCursorPosition,
    state.cursorPosition,
    CONFIG.smoothingFactor
  );

  // Update cursor DOM position
  const cursor = state.elements.virtualCursor;
  if (cursor && state.cursorVisible) {
    const x = state.smoothedCursorPosition.x * 100; // Percentage
    const y = state.smoothedCursorPosition.y * 100;
    cursor.style.transform = `translate(${x}vw, ${y}vh)`;
  }
}

function setCursorVisible(visible) {
  state.cursorVisible = visible;
  const cursor = state.elements.virtualCursor;
  if (cursor) {
    cursor.style.display = visible ? 'block' : 'none';
    if (visible) {
      cursor.classList.add('animate-fade-in');
    }
  }
}

// ============================================================
// VIEW MODE MANAGEMENT
// ============================================================

function setViewMode(mode) {
  const validModes = ['preview', 'tracking', 'combined'];
  if (!validModes.includes(mode)) return;

  state.viewMode = mode;
  updateViewModeUI();
  updateTrackingStatus();

  // If switching to tracking or combined, ensure hand landmarker is initialized
  if ((mode === 'tracking' || mode === 'combined') && !state.handLandmarker) {
    initHandLandmarker().catch(e => {
      console.error('[WAVE] Failed to init hand landmarker:', e);
      speak('Failed to load tracking model');
    });
  }
}

function updateViewModeUI() {
  const buttons = {
    preview: state.elements.viewPreview,
    tracking: state.elements.viewTracking,
    combined: state.elements.viewCombined,
  };

  const video = state.elements.webcamVideo;
  const canvas = state.elements.overlayCanvas;
  const previewOverlay = state.elements.previewOverlay;
  const trackingIndicator = state.elements.trackingIndicator;

  // Update button states
  Object.entries(buttons).forEach(([mode, btn]) => {
    if (!btn) return;
    if (mode === state.viewMode) {
      btn.classList.remove('text-wave-text-muted');
      btn.classList.add('text-wave-text', 'bg-wave-accent/10', 'border', 'border-wave-accent/30');
      btn.setAttribute('aria-selected', 'true');
    } else {
      btn.classList.add('text-wave-text-muted');
      btn.classList.remove('text-wave-text', 'bg-wave-accent/10', 'border', 'border-wave-accent/30');
      btn.setAttribute('aria-selected', 'false');
    }
  });

  // Update view visibility
  if (state.viewMode === 'preview') {
    // Show only video, hide canvas and tracking overlay
    if (video) video.style.display = 'block';
    if (canvas) canvas.classList.add('hidden');
    if (previewOverlay) previewOverlay.classList.remove('hidden');
    if (trackingIndicator) trackingIndicator.classList.add('hidden');
    state.trackingActive = false;
  } else if (state.viewMode === 'tracking') {
    // Show only canvas (skeleton), hide video
    if (video) video.style.display = 'none';
    if (canvas) canvas.classList.remove('hidden');
    if (previewOverlay) previewOverlay.classList.add('hidden');
    if (trackingIndicator) trackingIndicator.classList.remove('hidden');
    state.trackingActive = true;
  } else if (state.viewMode === 'combined') {
    // Show both video and canvas overlay
    if (video) video.style.display = 'block';
    if (canvas) canvas.classList.remove('hidden');
    if (previewOverlay) previewOverlay.classList.add('hidden');
    if (trackingIndicator) trackingIndicator.classList.remove('hidden');
    state.trackingActive = true;
  }

  // Enable/disable tracking buttons based on camera state
  const trackingBtn = state.elements.viewTracking;
  const combinedBtn = state.elements.viewCombined;
  if (trackingBtn && combinedBtn) {
    const disabled = !state.cameraEnabled;
    trackingBtn.disabled = disabled;
    combinedBtn.disabled = disabled;
    if (disabled) {
      trackingBtn.classList.add('opacity-50', 'cursor-not-allowed');
      combinedBtn.classList.add('opacity-50', 'cursor-not-allowed');
    } else {
      trackingBtn.classList.remove('opacity-50', 'cursor-not-allowed');
      combinedBtn.classList.remove('opacity-50', 'cursor-not-allowed');
    }
  }

  // Update preview toggle button
  const previewToggle = state.elements.previewToggle;
  if (previewToggle) {
    previewToggle.disabled = !state.cameraEnabled;
    if (!state.cameraEnabled) {
      previewToggle.classList.add('opacity-50', 'cursor-not-allowed');
    } else {
      previewToggle.classList.remove('opacity-50', 'cursor-not-allowed');
    }
  }
}

function updateTrackingStatus() {
  const dot = state.elements.trackingDot;
  const text = state.elements.trackingText;
  const indicatorDot = state.elements.trackingIndicatorDot;
  const indicatorText = state.elements.trackingIndicatorText;

  if (state.trackingActive && state.handLandmarker) {
    if (dot) {
      dot.classList.remove('bg-wave-danger');
      dot.classList.add('bg-wave-success');
    }
    if (text) text.textContent = 'Tracking: active';
    if (indicatorDot) {
      indicatorDot.classList.remove('bg-wave-danger');
      indicatorDot.classList.add('bg-wave-success');
    }
    if (indicatorText) indicatorText.textContent = 'Active';
  } else if (state.trackingActive && !state.handLandmarker) {
    if (dot) {
      dot.classList.remove('bg-wave-danger');
      dot.classList.add('bg-wave-warning');
    }
    if (text) text.textContent = 'Tracking: loading...';
    if (indicatorDot) {
      indicatorDot.classList.remove('bg-wave-danger', 'bg-wave-success');
      indicatorDot.classList.add('bg-wave-warning');
    }
    if (indicatorText) indicatorText.textContent = 'Loading...';
  } else {
    if (dot) {
      dot.classList.remove('bg-wave-success', 'bg-wave-warning');
      dot.classList.add('bg-wave-danger');
    }
    if (text) text.textContent = 'Tracking: idle';
    if (indicatorDot) {
      indicatorDot.classList.remove('bg-wave-success', 'bg-wave-warning');
      indicatorDot.classList.add('bg-wave-danger');
    }
    if (indicatorText) indicatorText.textContent = 'Idle';
  }
}

// ============================================================
// CALIBRATION
// ============================================================

function startCalibration() {
  if (state.isCalibrating) return;

  state.isCalibrating = true;
  state.calibrationSamples = [];
  state.calibrationStartTime = Date.now();

  const overlay = state.elements.calibrationOverlay;
  if (overlay) {
    overlay.classList.remove('hidden');
    overlay.classList.add('animate-fade-in');
  }

  updateCalibrationUI();
  speak('Calibration started. Show open palm.');
}

function processCalibration(landmarks) {
  if (!state.isCalibrating) return;

  const now = Date.now();
  const elapsed = now - state.calibrationStartTime;

  // Check if hand is open palm
  const fingerStates = getFingerStates(landmarks);
  const extendedCount = countExtendedFingers(fingerStates);

  if (extendedCount >= 4) {
    // Valid sample - calculate hand scale (distance from wrist to middle fingertip)
    const wrist = landmarks[LANDMARKS.WRIST];
    const middleTip = landmarks[LANDMARKS.MIDDLE_TIP];
    const handSize = getDistance(wrist, middleTip);
    state.calibrationSamples.push(handSize);
  }

  // Update progress
  const progress = Math.min(100, (elapsed / CONFIG.calibrationDurationMs) * 100);
  updateCalibrationProgress(progress, state.calibrationSamples.length);

  // Check if calibration complete
  if (elapsed >= CONFIG.calibrationDurationMs) {
    finishCalibration();
  }
}

function finishCalibration() {
  state.isCalibrating = false;

  if (state.calibrationSamples.length >= 5) {
    // Average the samples
    const sum = state.calibrationSamples.reduce((a, b) => a + b, 0);
    state.handScale = sum / state.calibrationSamples.length;
    state.calibrationLoaded = true;
    saveSettings();
    speak('Calibration complete');
    console.log('[WAVE] Calibration complete. Hand scale:', state.handScale);
  } else {
    speak('Calibration failed. Not enough samples.');
    console.warn('[WAVE] Calibration failed. Samples:', state.calibrationSamples.length);
  }

  const overlay = state.elements.calibrationOverlay;
  if (overlay) {
    overlay.classList.add('hidden');
    overlay.classList.remove('animate-fade-in');
  }

  updateCalibrationUI();
}

// Update calibration UI
function updateCalibrationUI() {
  const statusEl = state.elements.calibrationStatus;
  const progressEl = state.elements.calibrationProgress;

  if (state.isCalibrating) {
    if (statusEl) statusEl.textContent = 'Hold open palm...';
  } else if (state.calibrationLoaded) {
    if (statusEl) statusEl.textContent = `Calibrated (scale: ${state.handScale.toFixed(3)})`;
  } else {
    if (statusEl) statusEl.textContent = 'Not calibrated';
  }
}

function updateCalibrationProgress(percent, samples) {
  const progressEl = state.elements.calibrationProgress;
  const statusEl = state.elements.calibrationStatus;

  if (progressEl) progressEl.style.width = `${percent}%`;
  if (statusEl) statusEl.textContent = `Sampling... ${samples}/${CONFIG.calibrationSamples} (${Math.round(percent)}%)`;
}

// ============================================================
// MEDIAPIPE HAND LANDMARKER
// ============================================================

async function initHandLandmarker() {
  const { HandLandmarker, FilesetResolver } = window.vision;

  if (!HandLandmarker) {
    throw new Error('MediaPipe Tasks Vision not loaded');
  }

  // Use the vision bundle which includes WASM
  const vision = await FilesetResolver.forVisionTasks(
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.17/wasm'
  );

  state.handLandmarker = await HandLandmarker.createFromOptions(vision, {
    baseOptions: {
      modelAssetPath: CONFIG.modelPath,
      delegate: CONFIG.delegate,
    },
    runningMode: 'VIDEO',
    numHands: CONFIG.maxHands,
    minHandDetectionConfidence: CONFIG.minHandDetectionConfidence,
    minHandPresenceConfidence: CONFIG.minHandPresenceConfidence,
    minTrackingConfidence: CONFIG.minTrackingConfidence,
  });

  console.log('[WAVE] HandLandmarker initialized');
  updateModelStatus(true);
}

// Detect hands from video frame
async function detectHands() {
  if (!state.handLandmarker || !state.video || state.video.readyState < 2) return null;

  try {
    const startTime = performance.now();
    const results = state.handLandmarker.detectForVideo(state.video, startTime);
    state.latestResults = results;
    return results;
  } catch (e) {
    console.error('[WAVE] Detection error:', e);
    return null;
  }
}

// Draw hand landmarks on canvas
function drawLandmarks(results) {
  if (!state.ctx || !state.canvas || !results || !results.landmarks.length) return;

  const { ctx, canvas } = state;
  const landmarks = results.landmarks[0]; // First hand only

  // Clear canvas
  ctx.clearRect(0, 0, canvas.width, canvas.height);

  // Set styles
  ctx.strokeStyle = '#00d4ff';
  ctx.lineWidth = 2;
  ctx.fillStyle = '#00d4ff';
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';

  // Draw connections (hand skeleton)
  const connections = [
    // Thumb
    [0, 1], [1, 2], [2, 3], [3, 4],
    // Index
    [0, 5], [5, 6], [6, 7], [7, 8],
    // Middle
    [0, 9], [9, 10], [10, 11], [11, 12],
    // Ring
    [0, 13], [13, 14], [14, 15], [15, 16],
    // Pinky
    [0, 17], [17, 18], [18, 19], [19, 20],
    // Palm connections
    [5, 9], [9, 13], [13, 17], [17, 0]
  ];

  // Scale landmarks to canvas size
  const scaleX = canvas.width;
  const scaleY = canvas.height;

  // Draw connections
  ctx.beginPath();
  connections.forEach(([from, to]) => {
    const p1 = landmarks[from];
    const p2 = landmarks[to];
    if (p1 && p2) {
      ctx.moveTo((1 - p1.x) * scaleX, p1.y * scaleY);
      ctx.lineTo((1 - p2.x) * scaleX, p2.y * scaleY);
    }
  });
  ctx.stroke();

  // Draw landmarks
  landmarks.forEach((landmark, index) => {
    const x = (1 - landmark.x) * scaleX;
    const y = landmark.y * scaleY;

    // Highlight key points
    let radius = 4;
    let color = '#00d4ff';

    if ([4, 8, 12, 16, 20].includes(index)) {
      // Fingertips
      radius = 6;
      color = '#4cb782';
    } else if (index === 0) {
      // Wrist
      radius = 8;
      color = '#d7a642';
    }

    ctx.beginPath();
    ctx.arc(x, y, radius, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();

    // Outer glow
    ctx.beginPath();
    ctx.arc(x, y, radius + 2, 0, Math.PI * 2);
    ctx.strokeStyle = color + '80';
    ctx.lineWidth = 1;
    ctx.stroke();
  });
}

// ============================================================
// VIDEO / CAMERA MANAGEMENT
// ============================================================

async function startCamera() {
  if (state.cameraEnabled) return;

  try {
    const stream = await navigator.mediaDevices.getUserMedia({
      video: {
        width: { ideal: 1280 },
        height: { ideal: 720 },
        facingMode: 'user',
      },
      audio: false,
    });

    state.video.srcObject = stream;
    await state.video.play();

    // Set canvas size to match video
    state.video.addEventListener('loadedmetadata', () => {
      state.canvas.width = state.video.videoWidth;
      state.canvas.height = state.video.videoHeight;
    });

    state.cameraEnabled = true;
    updateCameraUI(true);
    speak('Camera started');

    // Start detection loop
    requestAnimationFrame(detectionLoop);
  } catch (e) {
    console.error('[WAVE] Camera error:', e);
    speak('Camera access denied');
    updateCameraUI(false);
  }
}

function stopCamera() {
  if (!state.cameraEnabled) return;

  if (state.video.srcObject) {
    const tracks = state.video.srcObject.getTracks();
    tracks.forEach(track => track.stop());
    state.video.srcObject = null;
  }

  if (state.animationFrameId) {
    cancelAnimationFrame(state.animationFrameId);
    state.animationFrameId = null;
  }

  state.cameraEnabled = false;
  state.cursorVisible = false;
  updateCameraUI(false);
  speak('Camera stopped');
}

function updateCameraUI(enabled) {
  const video = state.elements.webcamVideo;
  const overlay = state.elements.cameraOffOverlay;
  const toggleBtn = state.elements.cameraToggle;
  const statusDot = state.elements.cameraStatusDot;
  const statusText = state.elements.cameraStatusText;
  const previewToggle = state.elements.previewToggle;

  if (enabled) {
    if (overlay) overlay.classList.add('hidden');
    if (toggleBtn) {
      toggleBtn.innerHTML = `
        <span class="material-symbols-outlined text-wave-danger" aria-hidden="true">videocam_off</span>
        <span class="font-medium text-sm">Stop Camera</span>
      `;
      toggleBtn.setAttribute('aria-label', 'Stop Camera');
    }
    if (statusDot) {
      statusDot.classList.add('active');
      statusDot.classList.remove('bg-wave-danger');
    }
    if (statusText) statusText.textContent = 'Camera active';
    if (previewToggle) {
      previewToggle.disabled = false;
      previewToggle.classList.remove('opacity-50', 'cursor-not-allowed');
    }
  } else {
    if (overlay) overlay.classList.remove('hidden');
    if (toggleBtn) {
      toggleBtn.innerHTML = `
        <span class="material-symbols-outlined text-wave-accent" aria-hidden="true">videocam</span>
        <span class="font-medium text-sm">Start Camera</span>
      `;
      toggleBtn.setAttribute('aria-label', 'Start Camera');
    }
    if (statusDot) {
      statusDot.classList.remove('active');
      statusDot.classList.add('bg-wave-danger');
    }
    if (statusText) statusText.textContent = 'Camera off';
    if (previewToggle) {
      previewToggle.disabled = true;
      previewToggle.classList.add('opacity-50', 'cursor-not-allowed');
    }
  }

  // Update view mode buttons
  updateViewModeUI();
}

// ============================================================
// MAIN DETECTION LOOP
// ============================================================

async function detectionLoop() {
  if (!state.cameraEnabled) return;

  const now = performance.now();

  // FPS calculation
  state.frameCount++;
  if (now - state.lastFrameTime >= CONFIG.fpsUpdateInterval) {
    state.fps = Math.round((state.frameCount * 1000) / (now - state.lastFrameTime));
    state.frameCount = 0;
    state.lastFrameTime = now;
    updateFPSUI();
  }

  // Only run detection if tracking is active
  if (state.trackingActive && state.handLandmarker) {
    // Detect hands
    const results = await detectHands();

    if (results && results.landmarks.length > 0) {
      const landmarks = results.landmarks[0];

      // Update hand confidence
      state.handConfidence = results.handedness[0]?.[0]?.score || 0;
      updateConfidenceUI();

      // Process calibration if active
      if (state.isCalibrating) {
        processCalibration(landmarks);
      }

      // Detect gesture
      const detectedGesture = detectGesture(landmarks);
      updateDebouncedGesture(detectedGesture);

      // Update cursor if in move mode (open palm or wave mode)
      const shouldTrackCursor = state.waveModeActive ||
        (detectedGesture && detectedGesture.id === 'open_palm');

      if (shouldTrackCursor) {
        setCursorVisible(true);
        updateCursor(landmarks);
      } else if (detectedGesture?.id === 'fist') {
        setCursorVisible(false);
      }

      // Handle drag end
      if (state.isDragging && (!detectedGesture || detectedGesture.id !== 'pinch_drag')) {
        endDrag();
      }

      // Draw landmarks (only in tracking or combined mode)
      if (state.viewMode === 'tracking' || state.viewMode === 'combined') {
        drawLandmarks(results);
      }

      // Update landmark info (debug)
      updateLandmarkInfo(landmarks);

      // Update tracking indicator
      const indicatorDot = state.elements.trackingIndicatorDot;
      const indicatorText = state.elements.trackingIndicatorText;
      if (indicatorDot) {
        indicatorDot.classList.remove('bg-wave-danger', 'bg-wave-warning');
        indicatorDot.classList.add('bg-wave-success');
      }
      if (indicatorText) indicatorText.textContent = 'Tracking';
    } else {
      // No hand detected
      state.handConfidence = 0;
      updateConfidenceUI();
      state.currentGesture = null;
      state.debouncedGesture = null;
      setCursorVisible(false);
      if (state.isDragging) endDrag();
      clearLandmarkOverlay();

      // Update tracking indicator
      const indicatorDot = state.elements.trackingIndicatorDot;
      const indicatorText = state.elements.trackingIndicatorText;
      if (indicatorDot) {
        indicatorDot.classList.remove('bg-wave-success');
        indicatorDot.classList.add('bg-wave-warning');
      }
      if (indicatorText) indicatorText.textContent = 'No hand detected';
    }
  } else if (state.trackingActive && !state.handLandmarker) {
    // Tracking requested but model not loaded yet
    const indicatorDot = state.elements.trackingIndicatorDot;
    const indicatorText = state.elements.trackingIndicatorText;
    if (indicatorDot) {
      indicatorDot.classList.remove('bg-wave-success', 'bg-wave-danger');
      indicatorDot.classList.add('bg-wave-warning');
    }
    if (indicatorText) indicatorText.textContent = 'Loading model...';
  }

  // Continue loop
  state.animationFrameId = requestAnimationFrame(detectionLoop);
}

// ============================================================
// UI UPDATE FUNCTIONS
// ============================================================

function cacheElements() {
  state.elements = {
    // Video & Canvas
    webcamVideo: document.getElementById('webcamVideo'),
    overlayCanvas: document.getElementById('overlayCanvas'),
    cameraOffOverlay: document.getElementById('cameraOffOverlay'),
    calibrationOverlay: document.getElementById('calibrationOverlay'),
    previewOverlay: document.getElementById('previewOverlay'),
    trackingIndicator: document.getElementById('trackingIndicator'),
    trackingIndicatorDot: document.getElementById('trackingIndicatorDot'),
    trackingIndicatorText: document.getElementById('trackingIndicatorText'),

    // View Mode Buttons
    viewPreview: document.getElementById('viewPreview'),
    viewTracking: document.getElementById('viewTracking'),
    viewCombined: document.getElementById('viewCombined'),
    trackingDot: document.getElementById('trackingDot'),
    trackingText: document.getElementById('trackingText'),

    // Cursor
    virtualCursor: document.getElementById('virtualCursor'),
    clickAnimation: document.getElementById('clickAnimation'),

    // Header Controls
    cameraToggle: document.getElementById('cameraToggle'),
    previewToggle: document.getElementById('previewToggle'),
    sensitivity: document.getElementById('sensitivity'),
    sensitivityValue: document.getElementById('sensitivityValue'),
    calibrateBtn: document.getElementById('calibrateBtn'),

    // Status
    fpsCounter: document.getElementById('fpsCounter'),
    confidenceCounter: document.getElementById('confidenceCounter'),
    cameraStatusDot: document.getElementById('cameraStatusDot'),
    cameraStatusText: document.getElementById('cameraStatusText'),

    // Gesture Panel
    gestureIcon: document.getElementById('gestureIcon'),
    gestureName: document.getElementById('gestureName'),
    gestureDescription: document.getElementById('gestureDescription'),
    gestureConfidence: document.getElementById('gestureConfidence'),
    confidenceBar: document.getElementById('confidenceBar'),

    // Calibration
    calibrationProgress: document.getElementById('calibrationProgress'),
    calibrationStatus: document.getElementById('calibrationStatus'),

    // Log
    actionLog: document.getElementById('actionLog'),
    clearLog: document.getElementById('clearLog'),

    // Wave Mode
    waveModeIndicator: document.getElementById('waveModeIndicator'),
    waveModeDot: document.getElementById('waveModeDot'),

    // Model Status
    modelStatus: document.getElementById('modelStatus'),

    // Debug
    landmarkCount: document.getElementById('landmarkCount'),
    indexTipPos: document.getElementById('indexTipPos'),
    thumbTipPos: document.getElementById('thumbTipPos'),
  };

  state.ctx = state.elements.overlayCanvas?.getContext('2d');
  state.video = state.elements.webcamVideo;
  state.canvas = state.elements.overlayCanvas;
}

function updateFPSUI() {
  const el = state.elements.fpsCounter;
  if (el) el.textContent = state.fps;
}

function updateConfidenceUI() {
  const counter = state.elements.confidenceCounter;
  if (counter) counter.textContent = `${Math.round(state.handConfidence * 100)}%`;
}

function updateGestureUI(gesture) {
  const iconEl = state.elements.gestureIcon;
  const nameEl = state.elements.gestureName;
  const descEl = state.elements.gestureDescription;
  const confEl = state.elements.gestureConfidence;
  const barEl = state.elements.confidenceBar;

  if (iconEl) {
    iconEl.querySelector('.material-symbols-outlined').textContent = gesture.icon;
    iconEl.className = 'w-24 h-24 mx-auto mb-4 flex items-center justify-center';
    if (gesture.confidence > 0.8) iconEl.classList.add('recognized');
    else iconEl.classList.add('active');
  }

  if (nameEl) nameEl.textContent = gesture.name.toUpperCase();
  if (descEl) descEl.textContent = gesture.description;
  if (confEl) confEl.textContent = `${Math.round(gesture.confidence * 100)}%`;
  if (barEl) barEl.style.width = `${gesture.confidence * 100}%`;
}

function clearLandmarkOverlay() {
  if (state.ctx && state.canvas) {
    state.ctx.clearRect(0, 0, state.canvas.width, state.canvas.height);
  }
}

function updateLandmarkInfo(landmarks) {
  const countEl = state.elements.landmarkCount;
  const indexEl = state.elements.indexTipPos;
  const thumbEl = state.elements.thumbTipPos;

  if (countEl) countEl.textContent = landmarks.length;
  if (indexEl) {
    const tip = landmarks[LANDMARKS.INDEX_TIP];
    indexEl.textContent = `${(tip.x * 100).toFixed(1)}%, ${(tip.y * 100).toFixed(1)}%`;
  }
  if (thumbEl) {
    const tip = landmarks[LANDMARKS.THUMB_TIP];
    thumbEl.textContent = `${(tip.x * 100).toFixed(1)}%, ${(tip.y * 100).toFixed(1)}%`;
  }
}

function updateWaveModeUI() {
  const indicator = state.elements.waveModeIndicator;
  const dot = state.elements.waveModeDot;

  if (state.waveModeActive) {
    indicator?.classList.add('active');
    dot?.classList.add('active');
    const text = indicator?.querySelector('span:last-child');
    if (text) text.textContent = 'Wave mode: on';
  } else {
    indicator?.classList.remove('active');
    dot?.classList.remove('active');
    const text = indicator?.querySelector('span:last-child');
    if (text) text.textContent = 'Wave mode: off';
  }
}

function updateModelStatus(loaded) {
  const status = state.elements.modelStatus;
  if (status) {
    if (loaded) {
      status.classList.add('loaded');
      status.querySelector('span:last-child').textContent = 'Model: Ready';
    } else {
      status.classList.remove('loaded');
      status.querySelector('span:last-child').textContent = 'Model: Loading...';
    }
  }
}

function populateGestureReference() {
  const container = document.getElementById('gestureReference');
  if (!container) return;

  Object.values(GESTURES).forEach(gesture => {
    const item = document.createElement('div');
    item.className = 'gesture-ref-item';
    item.dataset.gesture = gesture.id;
    item.innerHTML = `
      <div class="gesture-icon">
        <span class="material-symbols-outlined text-base">${gesture.icon}</span>
      </div>
      <span class="gesture-name">${gesture.name}</span>
      <span class="gesture-desc">${gesture.description}</span>
    `;
    container.appendChild(item);
  });
}

function highlightGestureReference(gestureId) {
  document.querySelectorAll('.gesture-ref-item').forEach(item => {
    if (item.dataset.gesture === gestureId) {
      item.classList.add('active');
    } else {
      item.classList.remove('active');
    }
  });
}

// ============================================================
// EVENT HANDLERS
// ============================================================

function setupEventListeners() {
  // Camera Toggle
  state.elements.cameraToggle?.addEventListener('click', () => {
    if (state.cameraEnabled) {
      stopCamera();
    } else {
      startCamera();
    }
  });

  // Preview Toggle Button
  state.elements.previewToggle?.addEventListener('click', () => {
    if (state.viewMode === 'preview') {
      setViewMode('tracking');
    } else {
      setViewMode('preview');
    }
  });

  // View Mode Buttons
  state.elements.viewPreview?.addEventListener('click', () => setViewMode('preview'));
  state.elements.viewTracking?.addEventListener('click', () => setViewMode('tracking'));
  state.elements.viewCombined?.addEventListener('click', () => setViewMode('combined'));

  // Sensitivity Slider
  state.elements.sensitivity?.addEventListener('input', (e) => {
    state.sensitivity = parseFloat(e.target.value);
    if (state.elements.sensitivityValue) {
      state.elements.sensitivityValue.textContent = state.sensitivity.toFixed(2);
    }
    saveSettings();
  });

  // Calibration Button
  state.elements.calibrateBtn?.addEventListener('click', startCalibration);

  // Clear Log
  state.elements.clearLog?.addEventListener('click', () => {
    const log = state.elements.actionLog;
    if (log) {
      log.innerHTML = `
        <div class="log-placeholder text-center text-wave-text-muted/50 py-8 text-sm">
          <span class="material-symbols-outlined text-2xl block mb-2" aria-hidden="true">history</span>
          Gesture actions appear here
        </div>
      `;
    }
  });

  // Keyboard shortcuts
  document.addEventListener('keydown', (e) => {
    // Space to toggle camera
    if (e.code === 'Space' && e.target === document.body) {
      e.preventDefault();
      if (state.cameraEnabled) stopCamera(); else startCamera();
    }
    // C to calibrate
    if (e.key === 'c' || e.key === 'C') {
      startCalibration();
    }
    // W to toggle wave mode
    if (e.key === 'w' || e.key === 'W') {
      toggleWaveMode();
    }
    // V to toggle view mode
    if (e.key === 'v' || e.key === 'V') {
      if (state.cameraEnabled) {
        const modes = ['preview', 'tracking', 'combined'];
        const currentIndex = modes.indexOf(state.viewMode);
        const nextIndex = (currentIndex + 1) % modes.length;
        setViewMode(modes[nextIndex]);
      }
    }
    // Escape to stop drag
    if (e.key === 'Escape') {
      endDrag();
      setCursorVisible(false);
    }
  });

  // Visibility change - pause when tab hidden
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && state.cameraEnabled) {
      // Optionally pause detection
    }
  });

  // Window resize - update canvas
  window.addEventListener('resize', () => {
    if (state.video && state.canvas) {
      state.canvas.width = state.video.videoWidth;
      state.canvas.height = state.video.videoHeight;
    }
  });
}

// ============================================================
// INITIALIZATION
// ============================================================

async function init() {
  console.log('[WAVE] Initializing...');

  // Load settings first
  loadSettings();

  // Cache DOM elements
  cacheElements();

  // Populate gesture reference
  populateGestureReference();

  // Set initial UI values
  if (state.elements.sensitivity) {
    state.elements.sensitivity.value = state.sensitivity;
  }
  if (state.elements.sensitivityValue) {
    state.elements.sensitivityValue.textContent = state.sensitivity.toFixed(2);
  }

  // Setup event listeners
  setupEventListeners();

  // Initialize view mode UI
  updateViewModeUI();
  updateTrackingStatus();

  // Initialize MediaPipe (lazy load - only when tracking is enabled)
  // We don't load it immediately to save resources in preview mode

  // Update wave mode UI
  updateWaveModeUI();

  // Apply initial calibration status
  updateCalibrationUI();

  console.log('[WAVE] Ready');
  speak('WAVE initialized');
}

// ============================================================
// START APP
// ============================================================

// Wait for DOM and MediaPipe to load
if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init);
} else {
  init();
}

// Export for debugging
window.WAVE = {
  state,
  CONFIG,
  GESTURES,
  startCamera,
  stopCamera,
  startCalibration,
  toggleWaveMode,
  speak,
};