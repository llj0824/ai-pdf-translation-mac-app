#!/bin/bash

# notarize.sh
# Automated notarization script for PDF Translator macOS app
# This script handles the complete notarization workflow including submission and stapling

set -e  # Exit on any error
set -u  # Exit on undefined variables

# MARK: - Configuration

# These can be overridden by environment variables
APP_NAME="${APP_NAME:-PDF Translator}"
BUNDLE_ID="${BUNDLE_ID:-com.pdftranslator.app}"
DEVELOPER_ID="${DEVELOPER_ID:-Developer ID Application}"
TEAM_ID="${TEAM_ID:-YOUR_TEAM_ID}"
APPLE_ID="${APPLE_ID:-your-apple-id@example.com}"
APP_PASSWORD="${APP_PASSWORD:-@keychain:AC_PASSWORD}"
APP_PATH="${APP_PATH:-build/Release/PDF Translator.app}"
DMG_PATH="${DMG_PATH:-build/Release/PDF Translator.dmg}"

# Script configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"
BUILD_DIR="$PROJECT_ROOT/build"
TEMP_DIR="$BUILD_DIR/temp"
LOG_FILE="$BUILD_DIR/notarization.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# MARK: - Utility Functions

log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOG_FILE"
}

log_success() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] ✓${NC} $1" | tee -a "$LOG_FILE"
}

log_warning() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] ⚠${NC} $1" | tee -a "$LOG_FILE"
}

log_error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ✗${NC} $1" | tee -a "$LOG_FILE"
}

cleanup() {
    log "Cleaning up temporary files..."
    rm -rf "$TEMP_DIR" 2>/dev/null || true
}

# Set up cleanup trap
trap cleanup EXIT

# MARK: - Validation Functions

check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check if xcrun is available
    if ! command -v xcrun &> /dev/null; then
        log_error "xcrun is not available. Make sure Xcode Command Line Tools are installed."
        exit 1
    fi
    
    # Check if the app exists
    if [ ! -d "$APP_PATH" ]; then
        log_error "App not found at: $APP_PATH"
        log "Please build the app first or specify the correct APP_PATH"
        exit 1
    fi
    
    # Check code signing
    log "Verifying code signing..."
    if codesign --verify --deep --strict "$APP_PATH"; then
        log_success "Code signing verification passed"
    else
        log_error "Code signing verification failed"
        exit 1
    fi
    
    # Check if app is already notarized
    if spctl --assess --type exec "$APP_PATH" 2>/dev/null; then
        log_warning "App appears to already be notarized"
    fi
    
    log_success "Prerequisites check completed"
}

# MARK: - Notarization Functions

create_zip_for_notarization() {
    log "Creating zip archive for notarization..."
    
    mkdir -p "$TEMP_DIR"
    local zip_path="$TEMP_DIR/$(basename "$APP_PATH" .app).zip"
    
    # Create zip archive
    if ditto -c -k --keepParent "$APP_PATH" "$zip_path"; then
        log_success "Zip archive created: $zip_path"
        echo "$zip_path"
    else
        log_error "Failed to create zip archive"
        exit 1
    fi
}

submit_for_notarization() {
    local zip_path="$1"
    
    log "Submitting app for notarization..."
    log "Bundle ID: $BUNDLE_ID"
    log "Apple ID: $APPLE_ID"
    
    # Submit to notarization service
    local submit_output
    if submit_output=$(xcrun notarytool submit "$zip_path" \
        --apple-id "$APPLE_ID" \
        --password "$APP_PASSWORD" \
        --team-id "$TEAM_ID" \
        --wait \
        --timeout 30m 2>&1); then
        
        log_success "Notarization submission completed"
        
        # Extract submission ID
        local submission_id
        submission_id=$(echo "$submit_output" | grep -o 'id: [a-f0-9-]*' | head -1 | cut -d' ' -f2)
        
        if [ -n "$submission_id" ]; then
            log "Submission ID: $submission_id"
            echo "$submission_id"
        else
            log_error "Could not extract submission ID from output"
            echo "$submit_output"
            exit 1
        fi
    else
        log_error "Notarization submission failed"
        echo "$submit_output"
        exit 1
    fi
}

check_notarization_status() {
    local submission_id="$1"
    
    log "Checking notarization status for ID: $submission_id"
    
    local status_output
    if status_output=$(xcrun notarytool info "$submission_id" \
        --apple-id "$APPLE_ID" \
        --password "$APP_PASSWORD" \
        --team-id "$TEAM_ID" 2>&1); then
        
        local status
        status=$(echo "$status_output" | grep "status:" | awk '{print $2}')
        
        case "$status" in
            "Accepted")
                log_success "Notarization accepted!"
                return 0
                ;;
            "Rejected")
                log_error "Notarization rejected!"
                
                # Get rejection reasons
                log "Fetching notarization log..."
                xcrun notarytool log "$submission_id" \
                    --apple-id "$APPLE_ID" \
                    --password "$APP_PASSWORD" \
                    --team-id "$TEAM_ID" \
                    "$TEMP_DIR/notarization_log.json" 2>/dev/null || true
                
                if [ -f "$TEMP_DIR/notarization_log.json" ]; then
                    log "Notarization log saved to: $TEMP_DIR/notarization_log.json"
                    if command -v jq &> /dev/null; then
                        jq '.issues[]' "$TEMP_DIR/notarization_log.json"
                    else
                        cat "$TEMP_DIR/notarization_log.json"
                    fi
                fi
                exit 1
                ;;
            "In Progress")
                log "Notarization still in progress..."
                return 1
                ;;
            *)
                log_warning "Unknown status: $status"
                return 1
                ;;
        esac
    else
        log_error "Failed to check notarization status"
        echo "$status_output"
        exit 1
    fi
}

staple_app() {
    log "Stapling notarization ticket to app..."
    
    if xcrun stapler staple "$APP_PATH"; then
        log_success "Successfully stapled notarization ticket"
    else
        log_error "Failed to staple notarization ticket"
        exit 1
    fi
    
    # Verify stapling
    if xcrun stapler validate "$APP_PATH"; then
        log_success "Stapling validation passed"
    else
        log_error "Stapling validation failed"
        exit 1
    fi
}

staple_dmg() {
    if [ -f "$DMG_PATH" ]; then
        log "Stapling notarization ticket to DMG..."
        
        if xcrun stapler staple "$DMG_PATH"; then
            log_success "Successfully stapled notarization ticket to DMG"
        else
            log_warning "Failed to staple notarization ticket to DMG (this is usually not critical)"
        fi
        
        # Verify DMG stapling
        if xcrun stapler validate "$DMG_PATH"; then
            log_success "DMG stapling validation passed"
        else
            log_warning "DMG stapling validation failed"
        fi
    else
        log "DMG not found at $DMG_PATH, skipping DMG stapling"
    fi
}

verify_gatekeeper() {
    log "Verifying Gatekeeper assessment..."
    
    if spctl --assess --type exec "$APP_PATH"; then
        log_success "Gatekeeper assessment passed"
    else
        log_error "Gatekeeper assessment failed"
        exit 1
    fi
}

# MARK: - Main Function

main() {
    log "Starting notarization process for $APP_NAME"
    log "App path: $APP_PATH"
    
    # Create build directory and log file
    mkdir -p "$BUILD_DIR"
    mkdir -p "$TEMP_DIR"
    
    # Initialize log file
    echo "Notarization started at $(date)" > "$LOG_FILE"
    
    # Run the notarization workflow
    check_prerequisites
    
    zip_path=$(create_zip_for_notarization)
    submission_id=$(submit_for_notarization "$zip_path")
    
    # Wait for completion (the --wait flag should handle this, but let's double-check)
    local max_attempts=60  # 30 minutes with 30-second intervals
    local attempt=0
    
    while [ $attempt -lt $max_attempts ]; do
        if check_notarization_status "$submission_id"; then
            break
        fi
        
        attempt=$((attempt + 1))
        log "Waiting for notarization... attempt $attempt/$max_attempts"
        sleep 30
    done
    
    if [ $attempt -eq $max_attempts ]; then
        log_error "Notarization timed out after 30 minutes"
        exit 1
    fi
    
    # Staple the app and DMG
    staple_app
    staple_dmg
    
    # Final verification
    verify_gatekeeper
    
    log_success "Notarization process completed successfully!"
    log "Notarized app: $APP_PATH"
    
    if [ -f "$DMG_PATH" ]; then
        log "Notarized DMG: $DMG_PATH"
    fi
    
    log "Log file: $LOG_FILE"
}

# MARK: - Script Execution

# Show usage if requested
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat << EOF
Usage: $0 [options]

Options:
    -h, --help          Show this help message
    --app-path PATH     Path to the .app bundle (default: $APP_PATH)
    --dmg-path PATH     Path to the .dmg file (default: $DMG_PATH)
    --apple-id EMAIL    Apple ID for notarization (default: $APPLE_ID)
    --team-id ID        Developer team ID (default: $TEAM_ID)
    --bundle-id ID      App bundle identifier (default: $BUNDLE_ID)

Environment Variables:
    APP_PATH            Path to the app bundle
    DMG_PATH            Path to the DMG file
    APPLE_ID            Apple ID for notarization
    APP_PASSWORD        App-specific password (use keychain: @keychain:AC_PASSWORD)
    TEAM_ID             Developer team ID
    BUNDLE_ID           App bundle identifier

Example:
    $0 --app-path "build/Release/PDF Translator.app"
    
    APP_PATH="dist/MyApp.app" $0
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
        --dmg-path)
            DMG_PATH="$2"
            shift 2
            ;;
        --apple-id)
            APPLE_ID="$2"
            shift 2
            ;;
        --team-id)
            TEAM_ID="$2"
            shift 2
            ;;
        --bundle-id)
            BUNDLE_ID="$2"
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