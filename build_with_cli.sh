#!/bin/bash

# PDF Translator - Command Line Build Script
# This script attempts to build using only Command Line Tools (no full Xcode required)

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
APP_NAME="PDFTranslator"
CONFIGURATION="Release"
BUILD_DIR="$PROJECT_DIR/build"
APP_PATH="$BUILD_DIR/$APP_NAME.app"

echo -e "${BLUE}🔨 PDF Translator - Command Line Build${NC}"
echo -e "${BLUE}=====================================${NC}"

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

cd "$PROJECT_DIR"

# Check if we have Command Line Tools
if ! command -v swift >/dev/null 2>&1; then
    print_error "Swift not found. Please install Xcode Command Line Tools:"
    echo "  xcode-select --install"
    exit 1
fi

SWIFT_VERSION=$(swift --version 2>/dev/null | head -1)
print_status "Found Swift: $SWIFT_VERSION"

# Try to check if we can use swiftc directly
echo -e "${BLUE}🚀 Attempting to build with Swift Package Manager...${NC}"

# Create a basic Package.swift if it doesn't exist
if [ ! -f "Package.swift" ]; then
    print_status "Creating Package.swift for command line build"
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
            path: "PDFTranslator",
            exclude: [
                "Configuration/BuildConfig.xcconfig",
                "Configuration/PDFTranslator.entitlements",
                "Scripts/",
                "README.md",
                "Export_README.md"
            ]
        )
    ]
)
EOF
fi

# Clean build directory
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

print_status "Building with Swift Package Manager..."

# Try building with Swift PM
if swift build --configuration release; then
    print_status "Swift Package Manager build succeeded!"
    
    # Copy the binary
    BUILT_BINARY=$(find .build -name "$APP_NAME" -type f | head -1)
    if [ -f "$BUILT_BINARY" ]; then
        cp "$BUILT_BINARY" "$BUILD_DIR/"
        print_status "Binary copied to: $BUILD_DIR/$APP_NAME"
        
        echo -e "${GREEN}🎉 Build completed successfully!${NC}"
        echo -e "${GREEN}Executable: $BUILD_DIR/$APP_NAME${NC}"
        echo ""
        echo -e "${YELLOW}Note: This is a command-line build. For a proper .app bundle with GUI,${NC}"
        echo -e "${YELLOW}you'll need the full Xcode from the Mac App Store.${NC}"
        echo ""
        echo -e "${BLUE}To run the translator:${NC}"
        echo "  $BUILD_DIR/$APP_NAME"
    else
        print_error "Built binary not found"
        exit 1
    fi
else
    print_error "Swift Package Manager build failed"
    echo ""
    echo -e "${YELLOW}This likely means the code uses features that require full Xcode.${NC}"
    echo -e "${YELLOW}Please install Xcode from the Mac App Store for full functionality.${NC}"
    
    # Alternative: try a minimal compilation
    echo -e "${BLUE}🔄 Attempting minimal compilation...${NC}"
    
    # Create a minimal main.swift for testing
    cat > PDFTranslator/main.swift << 'EOF'
import Foundation

print("PDF Translator - Command Line Version")
print("This is a minimal build test.")
print("For full GUI functionality, please build with Xcode.")

// Basic validation that our imports work
#if canImport(SwiftUI)
print("✓ SwiftUI available")
#else
print("✗ SwiftUI not available")
#endif

#if canImport(PDFKit)
print("✓ PDFKit available")
#else
print("✗ PDFKit not available")
#endif
EOF

    # Try compiling just the main file
    if swiftc -o "$BUILD_DIR/$APP_NAME-minimal" PDFTranslator/main.swift; then
        print_status "Minimal build succeeded"
        echo ""
        echo -e "${GREEN}🎯 Test build completed!${NC}"
        echo -e "${GREEN}Test executable: $BUILD_DIR/$APP_NAME-minimal${NC}"
        echo ""
        echo -e "${BLUE}To test:${NC}"
        echo "  $BUILD_DIR/$APP_NAME-minimal"
        
        # Clean up
        rm PDFTranslator/main.swift
    else
        print_error "Even minimal compilation failed"
        rm -f PDFTranslator/main.swift
        exit 1
    fi
fi

echo ""
echo -e "${BLUE}📋 Next Steps:${NC}"
echo "1. For full GUI app: Install Xcode from Mac App Store"
echo "2. Run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"  
echo "3. Then use: ./build_dmg.sh"