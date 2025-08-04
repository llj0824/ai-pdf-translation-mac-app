#!/bin/bash

# Quick Build Script - Simple wrapper for the main build script
# Just run: ./quick_build.sh

echo "🚀 Starting PDF Translator build process..."
echo ""

# Check if main build script exists
if [ ! -f "build_dmg.sh" ]; then
    echo "❌ build_dmg.sh not found in current directory"
    echo "Make sure you're running this from the ai-pdf-translator-MacApp directory"
    exit 1
fi

# Run the main build script
./build_dmg.sh

echo ""
echo "✅ Build process complete!"
echo "Check the Distribution/ folder for your DMG file."