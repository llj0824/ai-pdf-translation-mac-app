#!/bin/bash

# PDF Translator - Project Validation Script
# This script validates the project structure without requiring Xcode

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔍 PDF Translator - Project Validation${NC}"
echo -e "${BLUE}=====================================${NC}"

# Function to print status
print_check() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
ERROR_COUNT=0

# Check project directory
if [ -d "$PROJECT_DIR" ]; then
    print_check "Project directory exists: $PROJECT_DIR"
else
    print_error "Project directory not found: $PROJECT_DIR"
    ((ERROR_COUNT++))
fi

cd "$PROJECT_DIR"

# Check for essential files
FILES_TO_CHECK=(
    "readme.md"
    "setup.md"
    "plan.md"
    "build_dmg.sh"
    "quick_build.sh"
    "PDFTranslator.xcodeproj/project.pbxproj"
)

echo -e "\n${BLUE}📁 Checking essential files:${NC}"
for file in "${FILES_TO_CHECK[@]}"; do
    if [ -f "$file" ]; then
        print_check "$file"
    else
        print_error "Missing: $file"
        ((ERROR_COUNT++))
    fi
done

# Check PDFTranslator source directory structure
REQUIRED_DIRS=(
    "PDFTranslator/Views"
    "PDFTranslator/ViewModels"
    "PDFTranslator/Services"
    "PDFTranslator/Models"
    "PDFTranslator/Security"
    "PDFTranslator/Configuration"
    "PDFTranslator/Scripts"
    "PDFTranslator/Shared/Models"
    "PDFTranslator/Shared/Protocols"
)

echo -e "\n${BLUE}📂 Checking source directories:${NC}"
for dir in "${REQUIRED_DIRS[@]}"; do
    if [ -d "$dir" ]; then
        print_check "$dir/"
    else
        print_error "Missing directory: $dir/"
        ((ERROR_COUNT++))
    fi
done

# Check key Swift files
KEY_SWIFT_FILES=(
    "PDFTranslator/PDFTranslatorApp.swift"
    "PDFTranslator/Views/ContentView.swift"
    "PDFTranslator/Views/DropZoneView.swift"
    "PDFTranslator/Services/TranslationService.swift"
    "PDFTranslator/Services/PDFProcessor.swift"
    "PDFTranslator/Security/KeychainManager.swift"
)

echo -e "\n${BLUE}🔧 Checking key Swift files:${NC}"
for file in "${KEY_SWIFT_FILES[@]}"; do
    if [ -f "$file" ]; then
        print_check "$(basename "$file")"
    else
        print_error "Missing: $file"
        ((ERROR_COUNT++))
    fi
done

# Check script permissions
echo -e "\n${BLUE}🔐 Checking script permissions:${NC}"
SCRIPTS=("build_dmg.sh" "quick_build.sh")
for script in "${SCRIPTS[@]}"; do
    if [ -x "$script" ]; then
        print_check "$script is executable"
    else
        print_warning "$script is not executable (will be fixed when run)"
    fi
done

# Check for Xcode installation
echo -e "\n${BLUE}🛠️ Checking development environment:${NC}"
if command -v xcode-select >/dev/null 2>&1; then
    DEVELOPER_DIR=$(xcode-select -p 2>/dev/null || echo "not set")
    if [[ "$DEVELOPER_DIR" == *"Xcode.app"* ]]; then
        print_check "Xcode is properly configured"
        if command -v xcodebuild >/dev/null 2>&1; then
            XCODE_VERSION=$(xcodebuild -version 2>/dev/null | head -1 || echo "unknown")
            print_check "Xcode version: $XCODE_VERSION"
        fi
    elif [[ "$DEVELOPER_DIR" == *"CommandLineTools"* ]]; then
        print_warning "Only Command Line Tools installed - full Xcode required for building"
        print_warning "Install Xcode from Mac App Store and run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
    else
        print_warning "Xcode configuration unclear: $DEVELOPER_DIR"
    fi
else
    print_error "Xcode Command Line Tools not installed"
    ((ERROR_COUNT++))
fi

# Check for Swift
if command -v swift >/dev/null 2>&1; then
    SWIFT_VERSION=$(swift --version 2>/dev/null | head -1 | sed 's/.*Swift version //' | sed 's/ .*//')
    print_check "Swift version: $SWIFT_VERSION"
else
    print_error "Swift not found"
    ((ERROR_COUNT++))
fi

# Summary
echo -e "\n${BLUE}📊 Validation Summary:${NC}"
if [ $ERROR_COUNT -eq 0 ]; then
    echo -e "${GREEN}🎉 All checks passed! Project structure is complete.${NC}"
    echo -e "${GREEN}✓ Ready for building (once Xcode is properly installed)${NC}"
    echo ""
    echo -e "${BLUE}Next steps:${NC}"
    echo "1. Install Xcode from Mac App Store (if not already installed)"
    echo "2. Configure Xcode: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
    echo "3. Run: ./build_dmg.sh"
else
    echo -e "${RED}❌ Found $ERROR_COUNT error(s) in project structure${NC}"
    echo -e "${YELLOW}Please check the missing files/directories above${NC}"
fi

echo ""
echo -e "${BLUE}Project Statistics:${NC}"
echo "• Swift files: $(find PDFTranslator -name "*.swift" | wc -l | tr -d ' ')"
echo "• Total files: $(find PDFTranslator -type f | wc -l | tr -d ' ')"
echo "• Directories: $(find PDFTranslator -type d | wc -l | tr -d ' ')"

exit $ERROR_COUNT