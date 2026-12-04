# Use the full Xcode toolchain without changing `xcode-select`.
# Set DEVELOPER_DIR in your environment to use a different Xcode.
export DEVELOPER_DIR := env("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")

project := "MacRemote.xcodeproj"
kit := "Packages/MacRemoteKit"

# Show the list of recipes.
default:
    @just --list

# Install Homebrew dependencies, then generate the Xcode project.
bootstrap:
    brew bundle install --no-upgrade
    @just generate

# Generate the Xcode project from project.yml.
generate:
    xcodegen generate

# Generate and open the Xcode project.
open: generate
    open {{project}}

# Build the iOS app for the simulator.
build-ios: generate
    xcodebuild -project {{project}} -scheme MacRemote-iOS \
        -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

# Build the macOS app.
build-mac: generate
    xcodebuild -project {{project}} -scheme MacRemote-macOS \
        -destination 'generic/platform=macOS' \
        -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

# Run the MacRemoteKit tests.
test:
    xcrun swift test --package-path {{kit}}

# Format all Swift files in place.
format:
    xcrun swift format --in-place --recursive Apps Packages

# Check the format of all Swift files.
lint:
    xcrun swift format lint --strict --recursive Apps Packages

# Render the app icon PNG files from the Laser ring mark.
icons *preview:
    xcrun swift run --package-path {{kit}} mr-icons \
        Apps/iOS/Resources/Assets.xcassets/AppIcon.appiconset \
        Apps/macOS/Resources/Assets.xcassets/AppIcon.appiconset {{preview}}

# Remove generated and build files.
clean:
    rm -rf {{project}} build {{kit}}/.build
