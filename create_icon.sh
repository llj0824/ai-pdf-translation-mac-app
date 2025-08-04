#!/bin/bash

# Create a simple PDF Translator icon
echo "🎨 Creating app icon..."

# Create a simple PDF icon using ImageMagick (if available) or create a placeholder
if command -v convert &> /dev/null; then
    # Create PDF-style icon with ImageMagick
    convert -size 512x512 xc:white \
            -fill '#FF6B35' -draw 'rectangle 100,80 412,432' \
            -fill white -font Arial-Bold -pointsize 48 \
            -draw "text 130,200 'PDF'" \
            -fill '#4ECDC4' -draw 'rectangle 150,250 380,280' \
            -draw 'rectangle 150,300 350,330' \
            -draw 'rectangle 150,350 380,380' \
            app_icon.png
    
    # Convert to ICNS
    mkdir -p app_icon.iconset
    
    # Create different sizes for the iconset
    for size in 16 32 64 128 256 512; do
        convert app_icon.png -resize ${size}x${size} app_icon.iconset/icon_${size}x${size}.png
        if [ $size -ne 16 ]; then
            convert app_icon.png -resize $((size*2))x$((size*2)) app_icon.iconset/icon_${size}x${size}@2x.png 2>/dev/null || true
        fi
    done
    
    # Create ICNS file
    iconutil -c icns app_icon.iconset -o AppIcon.icns
    rm -rf app_icon.iconset app_icon.png
    
    echo "✅ Created AppIcon.icns"
else
    echo "⚠️ ImageMagick not found. You'll need to create your own icon."
    echo "💡 You can:"
    echo "   1. Find a PDF icon online and save as AppIcon.icns"
    echo "   2. Use https://iconverticons.com/online/ to convert PNG to ICNS"
    echo "   3. Install ImageMagick: brew install imagemagick"
fi