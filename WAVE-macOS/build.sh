#!/bin/bash

# WAVE macOS Build Script
# Builds the WAVE native macOS app for Apple Silicon (macOS 14+)

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_NAME="WAVE"
BUILD_DIR=".build"
RELEASE_DIR="$BUILD_DIR/release"
APP_BUNDLE="$PROJECT_NAME.app"
BUNDLE_DIR="$RELEASE_DIR/$APP_BUNDLE"
DMG_NAME="$PROJECT_NAME-1.0.0-arm64.dmg"
DMG_DIR="$RELEASE_DIR/dmg"
MACOS_VERSION="14.0"
SWIFT_VERSION="5.9"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  WAVE macOS Build Script${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Check for Xcode
echo -e "${YELLOW}Checking Xcode installation...${NC}"
if ! command -v xcodebuild &> /dev/null; then
    echo -e "${RED}Error: Xcode not found. Please install Xcode 15+ from the App Store.${NC}"
    exit 1
fi

XCODE_VERSION=$(xcodebuild -version | head -n1 | awk '{print $2}')
echo -e "${GREEN}Found Xcode $XCODE_VERSION${NC}"

# Check Swift version
echo -e "${YELLOW}Checking Swift version...${NC}"
SWIFT_VER=$(swift --version | head -n1 | awk '{print $4}')
echo -e "${GREEN}Found Swift $SWIFT_VER${NC}"

# Check macOS version
echo -e "${YELLOW}Checking macOS version...${NC}"
MACOS_VER=$(sw_vers -productVersion)
echo -e "${GREEN}Running macOS $MACOS_VER${NC}"

# Check architecture
ARCH=$(uname -m)
echo -e "${GREEN}Architecture: $ARCH${NC}"
if [[ "$ARCH" != "arm64" ]]; then
    echo -e "${YELLOW}Warning: This script is optimized for Apple Silicon (arm64).${NC}"
fi

# Clean previous builds
echo -e "${YELLOW}Cleaning previous builds...${NC}"
rm -rf "$BUILD_DIR"
rm -rf "$APP_BUNDLE"

# Build with Swift Package Manager
echo -e "${YELLOW}Building with Swift Package Manager (release)...${NC}"
swift build -c release --arch arm64

if [ $? -ne 0 ]; then
    echo -e "${RED}Build failed!${NC}"
    exit 1
fi

echo -e "${GREEN}Build successful!${NC}"

# Create app bundle structure
echo -e "${YELLOW}Creating app bundle...${NC}"
mkdir -p "$BUNDLE_DIR/Contents/MacOS"
mkdir -p "$BUNDLE_DIR/Contents/Resources"

# Copy executable
EXECUTABLE="$RELEASE_DIR/$PROJECT_NAME"
if [ ! -f "$EXECUTABLE" ]; then
    echo -e "${RED}Error: Executable not found at $EXECUTABLE${NC}"
    exit 1
fi

cp "$EXECUTABLE" "$BUNDLE_DIR/Contents/MacOS/"
chmod +x "$BUNDLE_DIR/Contents/MacOS/$PROJECT_NAME"

# Create Info.plist
echo -e "${YELLOW}Creating Info.plist...${NC}"
cat > "$BUNDLE_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>WAVE</string>
    <key>CFBundleExecutable</key>
    <string>$PROJECT_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.wave.gesturecontrol</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>WAVE</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MACOS_VERSION</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2024 WAVE. All rights reserved.</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSCameraUsageDescription</key>
    <string>WAVE needs camera access to track hand gestures for mouse control.</string>
    <key>NSAccessibilityUsageDescription</key>
    <string>WAVE needs accessibility access to control the mouse cursor and simulate clicks.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Create a simple app icon (using SF Symbol)
echo -e "${YELLOW}Creating app icon...${NC}"
cat > "$BUNDLE_DIR/Contents/Resources/AppIcon.icns" << 'EOF'
# This is a placeholder - in production, use a proper .icns file
# For now, we'll create a simple one using sips if available
EOF

# Try to create a proper icon using sips (macOS built-in)
if command -v sips &> /dev/null; then
    # Create a temporary PNG with custom WAVE logo
    cat > /tmp/create_icon.swift << 'SWIFT_EOF'
import AppKit

let size: CGFloat = 512
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

// Background - dark rounded square
NSColor(red: 0.03, green: 0.04, blue: 0.04, alpha: 1.0).setFill()
NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: size, height: size), xRadius: size * 0.22, yRadius: size * 0.22).fill()

// Accent color
let accentColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0) // #5e6ad2
accentColor.set()

// Draw custom WAVE logo:
// Wave path - flowing gesture motion from left to right
let wavePath = NSBezierPath()
let margin = size * 0.15
let centerX = size / 2
let centerY = size / 2
let waveAmplitude = size * 0.22
let waveWidth = size * 0.7

// Start from left
wavePath.move(to: NSPoint(x: margin, y: centerY))

// First curve - up
wavePath.curve(to: NSPoint(x: centerX - waveWidth * 0.15, y: centerY - waveAmplitude),
               controlPoint1: NSPoint(x: margin + waveWidth * 0.2, y: centerY),
               controlPoint2: NSPoint(x: centerX - waveWidth * 0.35, y: centerY - waveAmplitude * 0.3))

// Second curve - down through center
wavePath.curve(to: NSPoint(x: centerX + waveWidth * 0.15, y: centerY + waveAmplitude * 0.6),
               controlPoint1: NSPoint(x: centerX, y: centerY - waveAmplitude * 1.3),
               controlPoint2: NSPoint(x: centerX, y: centerY + waveAmplitude * 0.3))

// Third curve - up to right
wavePath.curve(to: NSPoint(x: size - margin, y: centerY),
               controlPoint1: NSPoint(x: centerX + waveWidth * 0.35, y: centerY + waveAmplitude * 0.9),
               controlPoint2: NSPoint(x: size - margin - waveWidth * 0.2, y: centerY))

wavePath.lineWidth = size * 0.035
wavePath.lineCapStyle = .round
wavePath.lineJoinStyle = .round
wavePath.stroke()

// Index finger tip indicator - filled circle at the wave's peak (first peak)
let fingerTipX = centerX - waveWidth * 0.15
let fingerTipY = centerY - waveAmplitude
let tipRadius = size * 0.035
let tipPath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - tipRadius, y: fingerTipY - tipRadius, width: tipRadius * 2, height: tipRadius * 2))
tipPath.fill()

// Subtle pulse ring around finger tip
let pulseRadius = size * 0.085
let pulsePath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - pulseRadius, y: fingerTipY - pulseRadius, width: pulseRadius * 2, height: pulseRadius * 2))
pulsePath.lineWidth = size * 0.012
NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 0.35).set()
pulsePath.stroke()

image.unlockFocus()

// Save as PNG
if let tiffData = image.tiffRepresentation,
   let bitmap = NSBitmapImageRep(data: tiffData),
   let pngData = bitmap.representation(using: .png, properties: [:]) {
    try? pngData.write(to: URL(fileURLWithPath: "/tmp/AppIcon.png"))
}
SWIFT_EOF

    if swift /tmp/create_icon.swift 2>/dev/null; then
        # Convert PNG to ICNS
        mkdir -p /tmp/AppIcon.iconset
        for sz in 16 32 64 128 256 512; do
            sips -z $sz $sz /tmp/AppIcon.png --out /tmp/AppIcon.iconset/icon_${sz}x${sz}.png 2>/dev/null
            if [ $sz -le 256 ]; then
                sips -z $((sz*2)) $((sz*2)) /tmp/AppIcon.png --out /tmp/AppIcon.iconset/icon_${sz}x${sz}@2x.png 2>/dev/null
            fi
        done
        iconutil -c icns /tmp/AppIcon.iconset -o "$BUNDLE_DIR/Contents/Resources/AppIcon.icns" 2>/dev/null
        echo -e "${GREEN}App icon created with custom WAVE logo${NC}"
    else
        echo -e "${YELLOW}Using default icon (Swift icon creation failed)${NC}"
    fi
fi

# Verify app bundle
echo -e "${YELLOW}Verifying app bundle...${NC}"
if [ -f "$BUNDLE_DIR/Contents/MacOS/$PROJECT_NAME" ] && [ -f "$BUNDLE_DIR/Contents/Info.plist" ]; then
    echo -e "${GREEN}App bundle created successfully!${NC}"
else
    echo -e "${RED}Error: App bundle incomplete${NC}"
    exit 1
fi

# Code sign (ad-hoc for local testing)
echo -e "${YELLOW}Code signing (ad-hoc)...${NC}"
codesign --force --deep --sign - "$BUNDLE_DIR" 2>/dev/null || echo -e "${YELLOW}Warning: Code signing failed (may need developer account for distribution)${NC}"

# Verify signature
codesign --verify --deep --strict "$BUNDLE_DIR" 2>/dev/null && echo -e "${GREEN}Code signature verified${NC}" || echo -e "${YELLOW}Code signature verification failed${NC}"

# Create DMG
echo -e "${YELLOW}Creating DMG installer...${NC}"
rm -rf "$DMG_DIR"
mkdir -p "$DMG_DIR"

# Copy app to DMG staging directory
cp -R "$BUNDLE_DIR" "$DMG_DIR/"

# Create a symlink to Applications folder
ln -s /Applications "$DMG_DIR/Applications"

# Create background image for DMG (optional but nice)
# We'll create a simple one using sips
if command -v sips &> /dev/null; then
    cat > /tmp/create_dmg_bg.swift << 'DMG_BG_EOF'
import AppKit

let size = 600
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

// Background
NSColor(red: 0.03, green: 0.04, blue: 0.04, alpha: 1.0).setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

// Subtle grid pattern
NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 0.03).set()
let gridSize: CGFloat = 40
for x in stride(from: 0, to: size, by: gridSize) {
    NSBezierPath.strokeLine(from: NSPoint(x: x, y: 0), to: NSPoint(x: x, y: size))
}
for y in stride(from: 0, to: size, by: gridSize) {
    NSBezierPath.strokeLine(from: NSPoint(x: 0, y: y), to: NSPoint(x: size, y: y))
}

// WAVE logo centered
let logoSize: CGFloat = 200
let logoX = (size - logoSize) / 2
let logoY = (size - logoSize) / 2 + 30

let accentColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0)
accentColor.set()

let margin = logoSize * 0.15
let centerX = logoX + logoSize / 2
let centerY = logoY + logoSize / 2
let waveAmplitude = logoSize * 0.22
let waveWidth = logoSize * 0.7

let wavePath = NSBezierPath()
wavePath.move(to: NSPoint(x: logoX + margin, y: centerY))
wavePath.curve(to: NSPoint(x: centerX - waveWidth * 0.15, y: centerY - waveAmplitude),
               controlPoint1: NSPoint(x: logoX + margin + waveWidth * 0.2, y: centerY),
               controlPoint2: NSPoint(x: centerX - waveWidth * 0.35, y: centerY - waveAmplitude * 0.3))
wavePath.curve(to: NSPoint(x: centerX + waveWidth * 0.15, y: centerY + waveAmplitude * 0.6),
               controlPoint1: NSPoint(x: centerX, y: centerY - waveAmplitude * 1.3),
               controlPoint2: NSPoint(x: centerX, y: centerY + waveAmplitude * 0.3))
wavePath.curve(to: NSPoint(x: logoX + logoSize - margin, y: centerY),
               controlPoint1: NSPoint(x: centerX + waveWidth * 0.35, y: centerY + waveAmplitude * 0.9),
               controlPoint2: NSPoint(x: logoX + logoSize - margin - waveWidth * 0.2, y: centerY))
wavePath.lineWidth = logoSize * 0.035
wavePath.lineCapStyle = .round
wavePath.lineJoinStyle = .round
wavePath.stroke()

let fingerTipX = centerX - waveWidth * 0.15
let fingerTipY = centerY - waveAmplitude
let tipRadius = logoSize * 0.035
let tipPath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - tipRadius, y: fingerTipY - tipRadius, width: tipRadius * 2, height: tipRadius * 2))
tipPath.fill()

let pulseRadius = logoSize * 0.085
let pulsePath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - pulseRadius, y: fingerTipY - pulseRadius, width: pulseRadius * 2, height: pulseRadius * 2))
pulsePath.lineWidth = logoSize * 0.012
NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 0.35).set()
pulsePath.stroke()

// Version text
let versionText = "Version 1.0.0"
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 14, weight: .medium),
    .foregroundColor: NSColor(white: 0.6, alpha: 1.0)
]
let textSize = versionText.size(withAttributes: attrs)
versionText.draw(at: NSPoint(x: (size - textSize.width) / 2, y: logoY - 25), withAttributes: attrs)

image.unlockFocus()

if let tiffData = image.tiffRepresentation,
   let bitmap = NSBitmapImageRep(data: tiffData),
   let pngData = bitmap.representation(using: .png, properties: [:]) {
    try? pngData.write(to: URL(fileURLWithPath: "/tmp/dmg_background.png"))
}
DMG_BG_EOF

    if swift /tmp/create_dmg_bg.swift 2>/dev/null; then
        # Create .background directory and copy background
        mkdir -p "$DMG_DIR/.background"
        cp /tmp/dmg_background.png "$DMG_DIR/.background/background.png"
        echo -e "${GREEN}DMG background created${NC}"
    fi
fi

# Create the DMG
echo -e "${YELLOW}Building DMG...${NC}"
hdiutil create -volname "$PROJECT_NAME 1.0.0" \
    -srcfolder "$DMG_DIR" \
    -ov -format UDZO \
    -imagekey zlib-level=9 \
    "$RELEASE_DIR/$DMG_NAME" 2>/dev/null

if [ $? -eq 0 ] && [ -f "$RELEASE_DIR/$DMG_NAME" ]; then
    echo -e "${GREEN}DMG created successfully!${NC}"
else
    echo -e "${RED}Error: DMG creation failed${NC}"
    exit 1
fi

# Copy to project root for easy access
cp -R "$BUNDLE_DIR" "./$APP_BUNDLE"
cp "$RELEASE_DIR/$DMG_NAME" "./$DMG_NAME"

echo ""
echo -e "${BLUE}========================================${NC}"
echo -e "${GREEN}Build Complete!${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "App bundle: ${GREEN}$(pwd)/$APP_BUNDLE${NC}"
echo -e "DMG installer: ${GREEN}$(pwd)/$DMG_NAME${NC}"
echo -e "Executable: ${GREEN}$(pwd)/$BUNDLE_DIR/Contents/MacOS/$PROJECT_NAME${NC}"
echo ""
echo -e "${YELLOW}To install:${NC}"
echo -e "  open ./$DMG_NAME"
echo -e "  # Then drag WAVE.app to Applications folder"
echo ""
echo -e "${YELLOW}To run directly:${NC}"
echo -e "  open ./$APP_BUNDLE"
echo -e "  # or"
echo -e "  ./$BUNDLE_DIR/Contents/MacOS/$PROJECT_NAME"
echo ""
echo -e "${YELLOW}Required Permissions:${NC}"
echo -e "  1. Camera: System Settings > Privacy & Security > Camera"
echo -e "  2. Accessibility: System Settings > Privacy & Security > Accessibility"
echo ""
echo -e "${YELLOW}Gesture Controls:${NC}"
echo -e "  ✋ Open Palm  - Move cursor"
echo -e "  🤏 Pinch      - Left click"
echo -e "  🤏➡️ Pinch+Drag - Drag/scroll"
echo -e "  ✌️ Peace Sign - Scroll up"
echo -e "  ✊ Fist       - Pause tracking"
echo -e "  👍 Thumbs Up  - Press Enter"
echo -e "  ✋ Hold 1.5s  - Toggle Wave Mode"
echo ""
echo -e "${BLUE}Menu bar icon will appear after launch.${NC}"