#!/bin/bash

# PDF Translator - Xcode Installation Helper
# This script helps install and configure Xcode properly

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}📱 Xcode Installation Helper${NC}"
echo -e "${BLUE}===========================${NC}"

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

print_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

# Check current status
echo -e "${BLUE}🔍 Checking current development environment...${NC}"

CURRENT_DEV_DIR=$(xcode-select -p 2>/dev/null || echo "not set")
print_info "Current developer directory: $CURRENT_DEV_DIR"

if command -v swift >/dev/null 2>&1; then
    SWIFT_VERSION=$(swift --version 2>/dev/null | head -1)
    print_status "Swift available: $SWIFT_VERSION"
else
    print_error "Swift not available"
fi

if command -v xcodebuild >/dev/null 2>&1; then
    print_status "xcodebuild available"
else
    print_error "xcodebuild not available"
fi

# Check for Xcode installations
echo -e "\n${BLUE}🔍 Searching for Xcode installations...${NC}"

XCODE_PATHS=(
    "/Applications/Xcode.app"
    "/Applications/Xcode-beta.app" 
    "/Applications/Xcode_*.app"
)

FOUND_XCODE=""
for path in "${XCODE_PATHS[@]}"; do
    if [ -d "$path" ]; then
        print_status "Found Xcode at: $path"
        FOUND_XCODE="$path"
        break
    fi
done

if [ -z "$FOUND_XCODE" ]; then
    echo -e "\n${YELLOW}❌ No Xcode installation found${NC}"
    echo ""
    echo -e "${BLUE}📥 To install Xcode:${NC}"
    echo ""
    echo -e "${YELLOW}Option 1: Mac App Store (Recommended)${NC}"
    echo "1. Open Mac App Store"
    echo "2. Search for 'Xcode'"
    echo "3. Click 'Get' or 'Install' (this will take 30-60 minutes)"
    echo "4. Wait for download and installation to complete"
    echo ""
    echo -e "${YELLOW}Option 2: Apple Developer Portal${NC}"
    echo "1. Go to: https://developer.apple.com/xcode/"
    echo "2. Download Xcode .xip file"
    echo "3. Double-click to extract (takes time)"
    echo "4. Move Xcode.app to /Applications/"
    echo ""
    echo -e "${BLUE}After installation, run this script again to configure Xcode.${NC}"
    
else
    echo -e "\n${GREEN}✅ Xcode found! Configuring...${NC}"
    
    XCODE_DEV_DIR="$FOUND_XCODE/Contents/Developer"
    
    if [ -d "$XCODE_DEV_DIR" ]; then
        print_status "Xcode developer directory exists: $XCODE_DEV_DIR"
        
        if [ "$CURRENT_DEV_DIR" != "$XCODE_DEV_DIR" ]; then
            echo ""
            echo -e "${YELLOW}🔧 Current developer directory needs to be updated${NC}"
            echo "Current: $CURRENT_DEV_DIR"
            echo "Should be: $XCODE_DEV_DIR"
            echo ""
            echo -e "${BLUE}Run this command to fix it:${NC}"
            echo -e "${GREEN}sudo xcode-select -s \"$XCODE_DEV_DIR\"${NC}"
            echo ""
            
            read -p "Would you like to run this command now? (y/n): " -n 1 -r
            echo
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                echo "Running: sudo xcode-select -s \"$XCODE_DEV_DIR\""
                if sudo xcode-select -s "$XCODE_DEV_DIR"; then
                    print_status "Xcode developer directory updated successfully!"
                else
                    print_error "Failed to update developer directory"
                    exit 1
                fi
            else
                echo "Skipping automatic configuration."
            fi
        else
            print_status "Xcode developer directory already correctly configured"
        fi
        
        # Test the configuration
        echo -e "\n${BLUE}🧪 Testing Xcode configuration...${NC}"
        
        if xcodebuild -version >/dev/null 2>&1; then
            XCODE_VERSION=$(xcodebuild -version | head -1)
            BUILD_VERSION=$(xcodebuild -version | tail -1)
            print_status "Xcode working: $XCODE_VERSION"
            print_status "Build version: $BUILD_VERSION"
            
            echo -e "\n${GREEN}🎉 Xcode is properly installed and configured!${NC}"
            echo ""
            echo -e "${BLUE}📋 Next steps:${NC}"
            echo "1. Run: ./build_dmg.sh"
            echo "2. Or run: ./validate_project.sh to check everything"
            
        else
            print_error "Xcode configuration test failed"
            echo ""
            echo -e "${YELLOW}Try running:${NC}"
            echo "1. Open Xcode.app manually"
            echo "2. Accept any license agreements"
            echo "3. Install any additional components"
            echo "4. Run this script again"
        fi
        
    else
        print_error "Xcode developer directory not found: $XCODE_DEV_DIR"
        print_warning "The Xcode installation may be corrupted"
    fi
fi

echo ""
echo -e "${BLUE}💡 Troubleshooting Tips:${NC}"
echo ""
echo -e "${YELLOW}If you continue having issues:${NC}"
echo "1. Make sure you have enough disk space (Xcode needs ~15GB)"
echo "2. Try restarting your Mac after Xcode installation"
echo "3. Open Xcode manually and accept license agreements"
echo "4. Run: sudo xcodebuild -license accept"
echo ""
echo -e "${BLUE}For more detailed setup instructions, see: setup.md${NC}"