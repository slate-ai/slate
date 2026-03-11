#!/bin/bash

# DMG Installer Creator Script
# Creates a professional DMG installer with drag-to-Applications interface

set -e  # Exit on any error

# Configuration - Modify these variables as needed
APP_NAME="Slate"
APP_PATH="Slate.app"
DMG_NAME="slate.dmg"
VOLUME_NAME="Slate Installer"
BACKGROUND_IMAGE="background.png"
WINDOW_SIZE="660 400"
WINDOW_POS="100 100"
ICON_SIZE=128
APP_POSITION="180 170"
APPLICATIONS_POSITION="480 170"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Helper functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if required tools are installed
check_dependencies() {
    log_info "Checking dependencies..."
    
    if ! command -v hdiutil &> /dev/null; then
        log_error "hdiutil is required but not found (should be available on macOS)"
        exit 1
    fi
    
    if ! command -v osascript &> /dev/null; then
        log_error "osascript is required but not found (should be available on macOS)"
        exit 1
    fi
    
    log_info "All dependencies found ✓"
}

# Function to validate inputs
validate_inputs() {
    log_info "Validating inputs..."
    
    if [ ! -d "$APP_PATH" ]; then
        log_error "App not found at: $APP_PATH"
        log_error "Please check the APP_PATH variable in the script"
        exit 1
    fi
    
    if [ ! -f "$BACKGROUND_IMAGE" ]; then
        log_warning "Background image not found at: $BACKGROUND_IMAGE"
        log_warning "Will create a simple background image..."
        create_background_image
    fi
    
    log_info "Input validation passed ✓"
}

# Function to create a simple background image if none exists
create_background_image() {
    if command -v convert &> /dev/null; then
        log_info "Creating background image with ImageMagick..."
        convert -size 660x400 xc:white \
          -fill '#F5F5F5' -draw 'rectangle 0,0 660,400' \
          -fill '#999999' -pointsize 60 -gravity center \
          -annotate +0+0 '→' \
          -fill '#666666' -pointsize 16 -gravity center \
          -annotate +0+80 'Drag to Applications folder to install' \
          "$BACKGROUND_IMAGE"
        log_info "Background image created: $BACKGROUND_IMAGE"
    else
        log_warning "ImageMagick not found. Install with: brew install imagemagick"
        log_warning "Or create your own background.png (660x400 pixels)"
        read -p "Press Enter to continue without background image, or Ctrl+C to exit..."
        BACKGROUND_IMAGE=""
    fi
}

# Function to clean up temporary files
cleanup() {
    log_info "Cleaning up temporary files..."
    [ -f temp.dmg ] && rm -f temp.dmg
    [ -d slate-dmg-source ] && rm -rf slate-dmg-source
}

# Function to create the source folder structure
create_source_folder() {
    log_info "Creating source folder structure..."
    
    # Clean up any existing source folder
    [ -d slate-dmg-source ] && rm -rf slate-dmg-source
    
    # Create source folder and subdirectories
    mkdir slate-dmg-source
    mkdir slate-dmg-source/.background
    
    # Copy app and create Applications symlink
    cp -R "$APP_PATH" slate-dmg-source/
    ln -s /Applications slate-dmg-source/Applications
    
    # Copy background image if it exists
    if [ -n "$BACKGROUND_IMAGE" ] && [ -f "$BACKGROUND_IMAGE" ]; then
        cp "$BACKGROUND_IMAGE" slate-dmg-source/.background/
    fi
    
    log_info "Source folder structure created ✓"
}

# Function to create the initial DMG
create_initial_dmg() {
    log_info "Creating initial DMG..."
    
    # Remove existing temp DMG if it exists
    [ -f temp.dmg ] && rm -f temp.dmg
    
    # Create writable DMG
    hdiutil create -volname "$VOLUME_NAME" -srcfolder slate-dmg-source -ov -format UDRW -fs HFS+ temp.dmg
    
    log_info "Initial DMG created ✓"
}

# Function to mount and configure the DMG
configure_dmg() {
    log_info "Mounting and configuring DMG..."
    
    # Mount the DMG
    hdiutil attach temp.dmg -readwrite -noverify -noautoopen
    
    # Wait a moment for the mount to complete
    sleep 2
    
    # Configure the DMG appearance using AppleScript
    log_info "Setting up DMG appearance..."
    
    # Build background picture line for AppleScript
    local bg_line=""
    if [ -n "$BACKGROUND_IMAGE" ] && [ -f "$BACKGROUND_IMAGE" ]; then
        bg_line="set background picture of viewOptions to file \".background:$(basename "$BACKGROUND_IMAGE")\""
    fi
    
    # Calculate window bounds properly
    local x1=$(echo $WINDOW_POS | cut -d' ' -f1)
    local y1=$(echo $WINDOW_POS | cut -d' ' -f2)
    local width=$(echo $WINDOW_SIZE | cut -d' ' -f1)
    local height=$(echo $WINDOW_SIZE | cut -d' ' -f2)
    local x2=$((x1 + width))
    local y2=$((y1 + height))
    
    # Parse app position
    local app_x=$(echo $APP_POSITION | cut -d' ' -f1)
    local app_y=$(echo $APP_POSITION | cut -d' ' -f2)
    
    # Parse applications position  
    local apps_x=$(echo $APPLICATIONS_POSITION | cut -d' ' -f1)
    local apps_y=$(echo $APPLICATIONS_POSITION | cut -d' ' -f2)
    
    osascript <<EOF
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {$x1, $y1, $x2, $y2}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to $ICON_SIZE
        $bg_line
        set position of item "$APP_NAME.app" of container window to {$app_x, $app_y}
        set position of item "Applications" of container window to {$apps_x, $apps_y}
        close
        open
        update without registering applications
        delay 2
    end tell
end tell
EOF
    
    log_info "DMG appearance configured ✓"
}

# Function to finalize the DMG
finalize_dmg() {
    log_info "Finalizing DMG..."
    
    # Unmount the DMG
    hdiutil detach "/Volumes/$VOLUME_NAME"
    
    # Remove existing final DMG if it exists
    [ -f "$DMG_NAME" ] && rm -f "$DMG_NAME"
    
    # Convert to final compressed DMG
    hdiutil convert temp.dmg -format UDZO -imagekey zlib-level=9 -o "$DMG_NAME"
    
    log_info "DMG finalized: $DMG_NAME ✓"
}

# Function to display usage information
usage() {
    echo "DMG Installer Creator Script"
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  -h, --help     Show this help message"
    echo "  -c, --clean    Clean up temporary files and exit"
    echo ""
    echo "Configuration:"
    echo "  Edit the variables at the top of this script to customize:"
    echo "  - APP_NAME: Name of your application"
    echo "  - APP_PATH: Path to your .app bundle"
    echo "  - DMG_NAME: Output DMG filename"
    echo "  - VOLUME_NAME: Name of the DMG volume"
    echo "  - BACKGROUND_IMAGE: Path to background image (optional)"
    echo ""
    echo "Requirements:"
    echo "  - macOS with hdiutil and osascript"
    echo "  - ImageMagick (optional, for auto-generating background)"
    echo ""
}

# Main execution function
main() {
    log_info "Starting DMG creation process..."
    log_info "App: $APP_PATH"
    log_info "Output: $DMG_NAME"
    
    check_dependencies
    validate_inputs
    create_source_folder
    create_initial_dmg
    configure_dmg
    finalize_dmg
    cleanup
    
    log_info "✅ DMG creation completed successfully!"
    log_info "📦 Created: $DMG_NAME"
    
    # Display file size
    if [ -f "$DMG_NAME" ]; then
        local size=$(ls -lh "$DMG_NAME" | awk '{print $5}')
        log_info "📊 File size: $size"
    fi
}

# Command line argument handling
case "${1:-}" in
    -h|--help)
        usage
        exit 0
        ;;
    -c|--clean)
        log_info "Cleaning up temporary files..."
        cleanup
        log_info "Cleanup completed ✓"
        exit 0
        ;;
    "")
        # No arguments, proceed with main execution
        ;;
    *)
        log_error "Unknown option: $1"
        usage
        exit 1
        ;;
esac

# Trap to ensure cleanup on exit
trap cleanup EXIT

# Run main function
main
