#!/bin/bash

# package_dmg.sh
# DMG packaging automation script for PDF Translator macOS app
# Creates a professional DMG with custom background, icons, and layout

set -e  # Exit on any error
set -u  # Exit on undefined variables

# MARK: - Configuration

# These can be overridden by environment variables
APP_NAME="${APP_NAME:-PDF Translator}"
APP_PATH="${APP_PATH:-build/Release/PDF Translator.app}"
DMG_NAME="${DMG_NAME:-PDF Translator}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
BACKGROUND_IMAGE="${BACKGROUND_IMAGE:-Assets/dmg-background.png}"
APP_ICON="${APP_ICON:-Assets/AppIcon.icns}"

# DMG Configuration
DMG_WINDOW_WIDTH="${DMG_WINDOW_WIDTH:-600}"
DMG_WINDOW_HEIGHT="${DMG_WINDOW_HEIGHT:-400}"
DMG_ICON_SIZE="${DMG_ICON_SIZE:-80}"
DMG_TEXT_SIZE="${DMG_TEXT_SIZE:-12}"
DMG_BACKGROUND_COLOR="${DMG_BACKGROUND_COLOR:-#f0f0f0}"

# Paths
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"
BUILD_DIR="$PROJECT_ROOT/build"
ASSETS_DIR="$PROJECT_ROOT/Assets"
TEMP_DIR="$BUILD_DIR/dmg_temp"
FINAL_DMG="$BUILD_DIR/$DMG_NAME-$VERSION.dmg"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# MARK: - Utility Functions

log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] ✓${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] ⚠${NC} $1"
}

log_error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ✗${NC} $1"
}

cleanup() {
    log "Cleaning up temporary files..."
    if [ -d "$TEMP_DIR" ]; then
        rm -rf "$TEMP_DIR"
    fi
    
    # Detach any mounted DMGs
    local mounted_dmgs
    mounted_dmgs=$(hdiutil info | grep "$DMG_NAME" | awk '{print $1}' || true)
    for dmg in $mounted_dmgs; do
        hdiutil detach "$dmg" -quiet 2>/dev/null || true
    done
}

# Set up cleanup trap
trap cleanup EXIT

# MARK: - Validation Functions

check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check if app exists
    if [ ! -d "$APP_PATH" ]; then
        log_error "App not found at: $APP_PATH"
        exit 1
    fi
    
    # Check if hdiutil is available
    if ! command -v hdiutil &> /dev/null; then
        log_error "hdiutil is not available"
        exit 1
    fi
    
    # Check if sips is available (for image processing)
    if ! command -v sips &> /dev/null; then
        log_warning "sips is not available, some image processing features may not work"
    fi
    
    # Create necessary directories
    mkdir -p "$BUILD_DIR"
    mkdir -p "$TEMP_DIR"
    
    log_success "Prerequisites check completed"
}

# MARK: - Asset Creation Functions

create_default_background() {
    local bg_path="$TEMP_DIR/background.png"
    
    log "Creating default background image..."
    
    # Create a simple gradient background using sips if available
    if command -v sips &> /dev/null; then
        # Create a simple colored background
        sips --resampleWidth $DMG_WINDOW_WIDTH --resampleHeight $DMG_WINDOW_HEIGHT \
             --setProperty format png \
             /System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns \
             --out "$bg_path" 2>/dev/null || {
            # Fallback: create using built-in tools
            cat > "$bg_path.html" << EOF
<canvas width="$DMG_WINDOW_WIDTH" height="$DMG_WINDOW_HEIGHT" style="background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);"></canvas>
EOF
        }
    fi
    
    # If we still don't have a background, that's OK - we'll proceed without one
    if [ -f "$bg_path" ]; then
        echo "$bg_path"
    else
        echo ""
    fi
}

prepare_background_image() {
    local bg_path=""
    
    # Check if custom background exists
    if [ -f "$BACKGROUND_IMAGE" ]; then
        log "Using custom background: $BACKGROUND_IMAGE"
        bg_path="$BACKGROUND_IMAGE"
    elif [ -f "$ASSETS_DIR/dmg-background.png" ]; then
        log "Using default background: $ASSETS_DIR/dmg-background.png"
        bg_path="$ASSETS_DIR/dmg-background.png"
    else
        log_warning "No background image found, creating default"
        bg_path=$(create_default_background)
    fi
    
    # Copy to temp directory if we have a background
    if [ -n "$bg_path" ] && [ -f "$bg_path" ]; then
        cp "$bg_path" "$TEMP_DIR/background.png"
        echo "$TEMP_DIR/background.png"
    else
        echo ""
    fi
}

create_applications_link() {
    log "Creating Applications folder symlink..."
    ln -sf /Applications "$TEMP_DIR/Applications"
}

# MARK: - DMG Creation Functions

create_temp_dmg() {
    local temp_dmg="$TEMP_DIR/temp.dmg"
    local volume_name="$DMG_NAME"
    
    log "Creating temporary DMG..."
    
    # Calculate required size (app size + 50MB buffer)
    local app_size
    app_size=$(du -sm "$APP_PATH" | cut -f1)
    local dmg_size=$((app_size + 50))
    
    log "App size: ${app_size}MB, DMG size: ${dmg_size}MB"
    
    # Create the DMG
    hdiutil create -srcfolder "$TEMP_DIR" \
                   -volname "$volume_name" \
                   -fs HFS+ \
                   -fsargs "-c c=64,a=16,e=16" \
                   -format UDRW \
                   -size ${dmg_size}m \
                   "$temp_dmg"
    
    echo "$temp_dmg"
}

mount_dmg_for_customization() {
    local temp_dmg="$1"
    
    log "Mounting DMG for customization..."
    
    # Mount the DMG
    local mount_output
    mount_output=$(hdiutil attach "$temp_dmg" -readwrite -noverify -noautoopen)
    
    # Extract mount point
    local mount_point
    mount_point=$(echo "$mount_output" | grep -E '^/dev/' | sed 's/^[^/]*//g' | sed 's/[[:space:]]*$//')
    
    if [ ! -d "$mount_point" ]; then
        log_error "Failed to mount DMG at: $mount_point"
        exit 1
    fi
    
    log "DMG mounted at: $mount_point"
    echo "$mount_point"
}

customize_dmg_appearance() {
    local mount_point="$1"
    local background_image="$2"
    
    log "Customizing DMG appearance..."
    
    # Create .fseventsd to prevent Spotlight indexing issues
    mkdir -p "$mount_point/.fseventsd"
    
    # Copy background image if available
    if [ -n "$background_image" ] && [ -f "$background_image" ]; then
        mkdir -p "$mount_point/.background"
        cp "$background_image" "$mount_point/.background/background.png"
    fi
    
    # Create custom icon positions and window settings using AppleScript
    local applescript="$TEMP_DIR/customize_dmg.applescript"
    
    cat > "$applescript" << EOF
tell application "Finder"
    tell disk "$DMG_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {100, 100, $((100 + DMG_WINDOW_WIDTH)), $((100 + DMG_WINDOW_HEIGHT))}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to $DMG_ICON_SIZE
        set text size of theViewOptions to $DMG_TEXT_SIZE
        
        -- Set background
        $(if [ -n "$background_image" ] && [ -f "$background_image" ]; then
            echo 'set background picture of theViewOptions to file ".background:background.png"'
        else
            echo 'set background color of theViewOptions to {61440, 61440, 61440}'  # Light gray
        fi)
        
        -- Position items
        set position of item "$APP_NAME.app" of container window to {150, 200}
        set position of item "Applications" of container window to {450, 200}
        
        -- Update and close
        update without registering applications
        delay 2
        close
    end tell
end tell
EOF
    
    # Run the AppleScript
    if osascript "$applescript"; then
        log_success "DMG appearance customized"
    else
        log_warning "Failed to customize DMG appearance, continuing anyway"
    fi
    
    # Set custom icon for the DMG volume if available
    if [ -f "$APP_ICON" ]; then
        cp "$APP_ICON" "$mount_point/.VolumeIcon.icns"
        SetFile -c icnC "$mount_point/.VolumeIcon.icns"
        SetFile -a C "$mount_point"
    fi
    
    # Hide background folder and other system files
    SetFile -a V "$mount_point/.background" 2>/dev/null || true
    SetFile -a V "$mount_point/.fseventsd" 2>/dev/null || true
    SetFile -a V "$mount_point/.DS_Store" 2>/dev/null || true
    SetFile -a V "$mount_point/.Trashes" 2>/dev/null || true
}

finalize_dmg() {
    local temp_dmg="$1"
    local mount_point="$2"
    
    log "Finalizing DMG..."
    
    # Sync and unmount
    sync
    hdiutil detach "$mount_point"
    
    # Convert to read-only compressed DMG
    log "Converting to compressed DMG..."
    hdiutil convert "$temp_dmg" \
                    -format UDZO \
                    -imagekey zlib-level=9 \
                    -o "$FINAL_DMG"
    
    # Clean up temp DMG
    rm -f "$temp_dmg"
    
    log_success "DMG created: $FINAL_DMG"
}

# MARK: - Validation Functions

validate_dmg() {
    log "Validating created DMG..."
    
    # Check if DMG exists
    if [ ! -f "$FINAL_DMG" ]; then
        log_error "Final DMG not found: $FINAL_DMG"
        exit 1
    fi
    
    # Verify DMG can be mounted
    local test_mount
    test_mount=$(mktemp -d)
    
    if hdiutil attach "$FINAL_DMG" -mountpoint "$test_mount" -readonly -quiet; then
        
        # Check if app exists in mounted DMG
        if [ -d "$test_mount/$APP_NAME.app" ]; then
            log_success "App found in DMG"
        else
            log_error "App not found in mounted DMG"
            hdiutil detach "$test_mount" -quiet
            exit 1
        fi
        
        # Check if Applications link exists
        if [ -L "$test_mount/Applications" ]; then
            log_success "Applications link found in DMG"
        else
            log_warning "Applications link not found in DMG"
        fi
        
        # Unmount test DMG
        hdiutil detach "$test_mount" -quiet
        rmdir "$test_mount"
        
        log_success "DMG validation passed"
        
    else
        log_error "Failed to mount DMG for validation"
        exit 1
    fi
}

get_dmg_info() {
    log "DMG Information:"
    log "  Name: $DMG_NAME-$VERSION.dmg"
    log "  Path: $FINAL_DMG"
    
    if [ -f "$FINAL_DMG" ]; then
        local size
        size=$(du -h "$FINAL_DMG" | cut -f1)
        log "  Size: $size"
        
        local checksum
        checksum=$(shasum -a 256 "$FINAL_DMG" | cut -d' ' -f1)
        log "  SHA256: $checksum"
    fi
}

# MARK: - Main Function

main() {
    log "Starting DMG packaging for $APP_NAME"
    log "Version: $VERSION (Build $BUILD_NUMBER)"
    
    # Validate prerequisites
    check_prerequisites
    
    # Copy app to temp directory
    log "Copying app to temporary directory..."
    cp -R "$APP_PATH" "$TEMP_DIR/"
    
    # Prepare assets
    local background_image
    background_image=$(prepare_background_image)
    
    # Create Applications symlink
    create_applications_link
    
    # Create temporary DMG
    local temp_dmg
    temp_dmg=$(create_temp_dmg)
    
    # Mount DMG for customization
    local mount_point
    mount_point=$(mount_dmg_for_customization "$temp_dmg")
    
    # Customize appearance
    customize_dmg_appearance "$mount_point" "$background_image"
    
    # Finalize DMG
    finalize_dmg "$temp_dmg" "$mount_point"
    
    # Validate result
    validate_dmg
    
    # Show final information
    get_dmg_info
    
    log_success "DMG packaging completed successfully!"
}

# MARK: - Script Execution

# Show usage if requested
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat << EOF
Usage: $0 [options]

Options:
    -h, --help              Show this help message
    --app-path PATH         Path to the .app bundle (default: $APP_PATH)
    --dmg-name NAME         Name for the DMG file (default: $DMG_NAME)
    --version VERSION       Version string (default: $VERSION)
    --background IMAGE      Path to background image (default: $BACKGROUND_IMAGE)
    --window-size WIDTHxHEIGHT  DMG window size (default: ${DMG_WINDOW_WIDTH}x${DMG_WINDOW_HEIGHT})
    --icon-size SIZE        Icon size in pixels (default: $DMG_ICON_SIZE)

Environment Variables:
    APP_PATH                Path to the app bundle
    DMG_NAME                Name for the DMG file
    VERSION                 Version string
    BUILD_NUMBER            Build number
    BACKGROUND_IMAGE        Path to background image
    DMG_WINDOW_WIDTH        DMG window width
    DMG_WINDOW_HEIGHT       DMG window height
    DMG_ICON_SIZE          Icon size in pixels

Example:
    $0 --app-path "build/Release/PDF Translator.app" --version "1.0.0"
    
    APP_PATH="dist/MyApp.app" VERSION="2.0.0" $0
EOF
    exit 0
fi

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --app-path)
            APP_PATH="$2"
            shift 2
            ;;
        --dmg-name)
            DMG_NAME="$2"
            shift 2
            ;;
        --version)
            VERSION="$2"
            shift 2
            ;;
        --background)
            BACKGROUND_IMAGE="$2"
            shift 2
            ;;
        --window-size)
            IFS='x' read -r DMG_WINDOW_WIDTH DMG_WINDOW_HEIGHT <<< "$2"
            shift 2
            ;;
        --icon-size)
            DMG_ICON_SIZE="$2"
            shift 2
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Run the main function
main