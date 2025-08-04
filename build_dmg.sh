#!/bin/bash

# PDF Translator - Complete Build and DMG Creation Script
# This script compiles the app and creates a distributable DMG

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
APP_NAME="PDFTranslator"
SCHEME_NAME="PDFTranslator"
CONFIGURATION="Release"
ARCHIVE_PATH="$PROJECT_DIR/${APP_NAME}.xcarchive"
EXPORT_PATH="$PROJECT_DIR/Export"
DMG_OUTPUT_DIR="$PROJECT_DIR/Distribution"
XCODE_PROJECT="$PROJECT_DIR/${APP_NAME}.xcodeproj"

echo -e "${BLUE}🚀 PDF Translator - Build and DMG Creation Script${NC}"
echo -e "${BLUE}=================================================${NC}"

# Function to print status
print_status() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

# Check if we're in the right directory
if [ ! -d "$PROJECT_DIR" ]; then
    print_error "Project directory not found: $PROJECT_DIR"
    exit 1
fi

cd "$PROJECT_DIR"
print_status "Changed to project directory: $PROJECT_DIR"

# Check if Xcode project exists
if [ ! -f "${XCODE_PROJECT}/project.pbxproj" ]; then
    print_error "Xcode project not found: ${XCODE_PROJECT}"
    exit 1
fi

print_status "Found Xcode project"

# Check if Xcode (not just command line tools) is installed
if ! xcodebuild -version > /dev/null 2>&1; then
    print_error "Xcode is required but not found or not configured properly."
    echo -e "${YELLOW}Please install Xcode from the Mac App Store and run:${NC}"
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
    exit 1
fi

XCODE_VERSION=$(xcodebuild -version | head -1 | sed 's/Xcode //')
print_status "Using Xcode version: $XCODE_VERSION"

# Clean previous builds
echo -e "${BLUE}🧹 Cleaning previous builds...${NC}"
rm -rf "$ARCHIVE_PATH"
rm -rf "$EXPORT_PATH"
rm -rf "$DMG_OUTPUT_DIR"
mkdir -p "$EXPORT_PATH"
mkdir -p "$DMG_OUTPUT_DIR"

# Create ExportOptions.plist if it doesn't exist
EXPORT_OPTIONS_PLIST="$PROJECT_DIR/ExportOptions.plist"
if [ ! -f "$EXPORT_OPTIONS_PLIST" ]; then
    print_status "Creating ExportOptions.plist"
    cat > "$EXPORT_OPTIONS_PLIST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>teamID</key>
    <string></string>
    <key>destination</key>
    <string>export</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>thinning</key>
    <string>&lt;none&gt;</string>
    <key>compileBitcode</key>
    <false/>
    <key>uploadSymbols</key>
    <false/>
    <key>uploadBitcode</key>
    <false/>
</dict>
</plist>
EOF
fi

# Make build scripts executable
if [ -f "PDFTranslator/Scripts/package_dmg.sh" ]; then
    chmod +x PDFTranslator/Scripts/package_dmg.sh
    print_status "Made package_dmg.sh executable"
fi

if [ -f "PDFTranslator/Scripts/notarize.sh" ]; then
    chmod +x PDFTranslator/Scripts/notarize.sh
    print_status "Made notarize.sh executable"
fi

# Build the project
echo -e "${BLUE}🔨 Building ${APP_NAME} for release...${NC}"
print_status "Configuration: $CONFIGURATION"
print_status "Architecture: Universal (Apple Silicon + Intel)"

xcodebuild clean -project "$XCODE_PROJECT" -scheme "$SCHEME_NAME" -configuration "$CONFIGURATION"
print_status "Project cleaned"

# Archive the project
echo -e "${BLUE}📦 Creating archive...${NC}"
xcodebuild archive \
    -project "$XCODE_PROJECT" \
    -scheme "$SCHEME_NAME" \
    -configuration "$CONFIGURATION" \
    -archivePath "$ARCHIVE_PATH" \
    -destination "generic/platform=macOS" \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO

if [ $? -eq 0 ]; then
    print_status "Archive created successfully"
else
    print_error "Archive failed"
    exit 1
fi

# Export the app
echo -e "${BLUE}📤 Exporting application...${NC}"
xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_PATH" \
    -exportOptionsPlist "$EXPORT_OPTIONS_PLIST"

# Check if export was successful
APP_PATH="$EXPORT_PATH/${APP_NAME}.app"
if [ -d "$APP_PATH" ]; then
    print_status "App exported successfully to: $APP_PATH"
else
    print_error "App export failed - app not found at expected location"
    exit 1
fi

# Get app info
APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist" 2>/dev/null || echo "1.0")
APP_BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP_PATH/Contents/Info.plist" 2>/dev/null || echo "1")

print_status "App Version: $APP_VERSION"
print_status "App Build: $APP_BUILD"

# Create DMG
echo -e "${BLUE}💿 Creating DMG...${NC}"

DMG_NAME="${APP_NAME}-v${APP_VERSION}"
DMG_PATH="$DMG_OUTPUT_DIR/${DMG_NAME}.dmg"
TEMP_DMG_PATH="$DMG_OUTPUT_DIR/temp_${DMG_NAME}.dmg"

# Create temporary DMG
hdiutil create -srcfolder "$APP_PATH" -volname "$APP_NAME" -fs HFS+ -fsargs "-c c=64,a=16,e=16" -format UDRW -size 200m "$TEMP_DMG_PATH"

# Mount the temporary DMG
MOUNT_DIR="/Volumes/$APP_NAME"
hdiutil attach "$TEMP_DMG_PATH" -readwrite -mount required

# Wait for mount
sleep 2

# Create Applications symlink
ln -sf /Applications "$MOUNT_DIR/Applications"

# Set up DMG appearance
echo '
   tell application "Finder"
     tell disk "'$APP_NAME'"
           open
           set current view of container window to icon view
           set toolbar visible of container window to false
           set statusbar visible of container window to false
           set the bounds of container window to {400, 100, 900, 400}
           set theViewOptions to the icon view options of container window
           set arrangement of theViewOptions to not arranged
           set icon size of theViewOptions to 128
           make new alias file at container window to POSIX file "/Applications" with properties {name:"Applications"}
           set position of item "'$APP_NAME'.app" of container window to {150, 150}
           set position of item "Applications" of container window to {350, 150}
           update without registering applications
           delay 5
           close
     end tell
   end tell
' | osascript

# Unmount the temporary DMG
hdiutil detach "$MOUNT_DIR"

# Convert to final DMG
hdiutil convert "$TEMP_DMG_PATH" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH"

# Clean up temporary DMG
rm "$TEMP_DMG_PATH"

# Verify DMG was created
if [ -f "$DMG_PATH" ]; then
    DMG_SIZE=$(du -h "$DMG_PATH" | cut -f1)
    print_status "DMG created successfully: $DMG_PATH"
    print_status "DMG size: $DMG_SIZE"
else
    print_error "DMG creation failed"
    exit 1
fi

# Final summary
echo ""
echo -e "${GREEN}🎉 Build Complete!${NC}"
echo -e "${GREEN}==================${NC}"
echo -e "${GREEN}✓${NC} App built successfully: $APP_PATH"
echo -e "${GREEN}✓${NC} DMG created: $DMG_PATH"
echo ""
echo -e "${BLUE}📋 Next Steps:${NC}"
echo "1. Test the app by double-clicking: $APP_PATH"
echo "2. Install from DMG by double-clicking: $DMG_PATH"
echo "3. Share the DMG with others for installation"
echo ""
if [ -f "Scripts/notarize.sh" ]; then
    echo -e "${YELLOW}🔐 For distribution outside your organization:${NC}"
    echo "   Run: ./Scripts/notarize.sh \"$APP_PATH\""
    echo "   (Requires Apple Developer ID)"
fi
echo ""
echo -e "${GREEN}Happy translating! 🌍📄${NC}"