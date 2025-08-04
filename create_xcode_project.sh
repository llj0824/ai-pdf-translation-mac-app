#!/bin/bash

# PDF Translator - Xcode Project Creator
# This script creates a proper Xcode project from our Swift files

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🏗️ Creating Xcode Project for PDF Translator${NC}"
echo -e "${BLUE}============================================${NC}"

print_status() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
APP_NAME="PDFTranslator"

cd "$PROJECT_DIR"

# Remove any existing project files
rm -rf "$APP_NAME.xcodeproj"
rm -rf Package.swift
rm -rf Tests

print_status "Cleaned up old project files"

# Create the Xcode project using Swift Package Manager first, then convert
echo -e "${BLUE}📦 Creating Swift Package structure...${NC}"

# Create Package.swift
cat > Package.swift << 'EOF'
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PDFTranslator",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "PDFTranslator", targets: ["PDFTranslator"])
    ],
    targets: [
        .executableTarget(
            name: "PDFTranslator",
            path: "Sources"
        )
    ]
)
EOF

# Create Sources directory and move our code
mkdir -p Sources
print_status "Created Sources directory"

# Copy all Swift files to Sources, maintaining some structure
echo -e "${BLUE}📁 Organizing Swift files...${NC}"

# Copy main app file
cp PDFTranslator/PDFTranslatorApp.swift Sources/
print_status "Copied main app file"

# Copy all Swift files from subdirectories
find PDFTranslator -name "*.swift" -not -path "*/PDFTranslatorApp.swift" | while read -r file; do
    filename=$(basename "$file")
    cp "$file" "Sources/"
    echo "  Copied: $filename"
done

print_status "Copied all Swift source files"

# Generate Xcode project
echo -e "${BLUE}🔨 Generating Xcode project...${NC}"
swift package generate-xcodeproj

if [ -d "$APP_NAME.xcodeproj" ]; then
    print_status "Xcode project created successfully"
else
    print_error "Failed to create Xcode project"
    exit 1
fi

# Clean up the Sources directory (we'll use the original structure)
rm -rf Sources
print_status "Cleaned up temporary Sources directory"

print_status "Xcode project generation complete!"

echo ""
echo -e "${GREEN}🎉 Success! Xcode project created${NC}"
echo -e "${GREEN}Project: $APP_NAME.xcodeproj${NC}"
echo ""
echo -e "${BLUE}Next steps:${NC}"
echo "1. Run: ./build_dmg.sh"
echo "2. Or open in Xcode: open $APP_NAME.xcodeproj"
echo ""
echo -e "${YELLOW}Note: You may need to configure the project settings in Xcode:${NC}"
echo "- Set deployment target to macOS 12.0+"
echo "- Configure code signing"
echo "- Add any missing frameworks"