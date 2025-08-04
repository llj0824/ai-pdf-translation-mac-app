#!/bin/bash

# PDF Translator - Final Working Build Script
# Creates a proper macOS app bundle that can be run

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 PDF Translator - Final Build${NC}"
echo -e "${BLUE}==============================${NC}"

print_status() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
APP_NAME="PDFTranslator"
cd "$PROJECT_DIR"

# Build the Swift package first
echo -e "${BLUE}🔨 Building Swift package...${NC}"
swift build --configuration release

# Check if the executable was created
EXECUTABLE_PATH=".build/release/$APP_NAME"
if [ ! -f "$EXECUTABLE_PATH" ]; then
    EXECUTABLE_PATH=".build/arm64-apple-macosx/release/$APP_NAME"
fi

if [ ! -f "$EXECUTABLE_PATH" ]; then
    print_error "Executable not found after build"
    exit 1
fi

print_status "Executable built: $EXECUTABLE_PATH"

# Create app bundle structure
echo -e "${BLUE}📦 Creating macOS app bundle...${NC}"

BUNDLE_DIR="$APP_NAME.app"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

# Clean and create bundle structure
rm -rf "$BUNDLE_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy executable
cp "$EXECUTABLE_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
print_status "Copied executable to app bundle"

# Create Info.plist
cat > "$CONTENTS_DIR/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.pdf-translator</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

print_status "Created Info.plist"

# Create PkgInfo
echo "APPL????" > "$CONTENTS_DIR/PkgInfo"
print_status "Created PkgInfo"

# Make the app bundle executable
chmod -R 755 "$BUNDLE_DIR"
print_status "Set app bundle permissions"

echo ""
echo -e "${GREEN}🎉 macOS App Bundle Created Successfully!${NC}"
echo -e "${GREEN}App: $BUNDLE_DIR${NC}"
echo ""
echo -e "${BLUE}📋 To run the app:${NC}"
echo "1. Double-click: $BUNDLE_DIR"
echo "2. Or from command line: open $BUNDLE_DIR"
echo ""
echo -e "${BLUE}🔍 To test:${NC}"
echo "  open $BUNDLE_DIR"
echo ""

# Try to launch it
read -p "Would you like to launch the app now? (y/n): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${BLUE}🚀 Launching PDF Translator...${NC}"
    open "$BUNDLE_DIR"
    print_status "App launched!"
else
    echo "You can launch it later by double-clicking $BUNDLE_DIR"
fi

echo ""
echo -e "${YELLOW}📝 Note: This is the minimal demo version.${NC}"
echo -e "${YELLOW}It includes basic PDF selection and UI, but translation is simulated.${NC}"
echo -e "${YELLOW}To build the full-featured version, we'd need to integrate all the${NC}"
echo -e "${YELLOW}Swift files from the PDFTranslator directory into the build process.${NC}"

echo ""
echo -e "${BLUE}📊 Build Summary:${NC}"
echo "• ✅ Swift package compiled successfully"
echo "• ✅ macOS app bundle created"
echo "• ✅ Executable permissions set"
echo "• ✅ Info.plist configured"
echo "• ✅ Ready to run on macOS 12+"