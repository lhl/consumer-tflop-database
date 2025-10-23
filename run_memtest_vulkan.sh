#!/bin/bash

# Exit on error
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEMTEST_DIR="$SCRIPT_DIR/memtest_vulkan"
RESULTS_DIR="$SCRIPT_DIR/results"

echo "=== memtest_vulkan benchmark runner ==="

# Create results directory if it doesn't exist
mkdir -p "$RESULTS_DIR"

# Step 1: Init/update git submodule
echo "Checking memtest_vulkan submodule..."
if [ ! -d "$MEMTEST_DIR/.git" ]; then
    echo "Initializing memtest_vulkan submodule..."
    git submodule update --init memtest_vulkan
else
    echo "memtest_vulkan submodule already initialized"
fi

# Step 2: Check for cargo
echo "Checking for cargo (Rust build tool)..."
if ! command -v cargo &> /dev/null; then
    echo "ERROR: cargo not found!"
    echo ""
    echo "Please install Rust/Cargo:"

    # Detect OS and provide installation instructions
    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        if command -v apt &> /dev/null; then
            echo "  On Debian/Ubuntu: sudo apt install cargo"
        elif command -v pacman &> /dev/null; then
            echo "  On Arch Linux: sudo pacman -S rust"
        elif command -v dnf &> /dev/null; then
            echo "  On Fedora: sudo dnf install cargo"
        else
            echo "  Or use rustup: curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"
        fi
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        echo "  On macOS: brew install rust"
        echo "  Or use rustup: curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"
    else
        echo "  Use rustup: curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"
    fi
    exit 1
fi

cargo_version=$(cargo --version)
echo "Found: $cargo_version"

# Step 3: Build if necessary
cd "$MEMTEST_DIR"
echo "Building memtest_vulkan..."
if [ ! -f "target/release/memtest_vulkan" ]; then
    echo "Binary not found, building from source..."
    cargo build --release
else
    echo "Binary already exists, checking if rebuild needed..."
    # Check if source is newer than binary
    if [ "src/main.rs" -nt "target/release/memtest_vulkan" ]; then
        echo "Source files updated, rebuilding..."
        cargo build --release
    else
        echo "Binary is up to date, skipping build"
    fi
fi

echo ""
echo "=== Running memtest_vulkan (5-minute standard test + 1min safety margin) ==="
echo "Test will automatically stop after ~6 minutes..."
echo ""

# Step 4: Run with output logging
# Generate timestamp for output file
TIMESTAMP=$(date +'%Y-%m-%d_%H-%M-%S')
TEST_NAME="memtest_vulkan"
OUTPUT_FILE="$RESULTS_DIR/${TEST_NAME}_${TIMESTAMP}.txt"

echo "memtest_vulkan will create its own log file: memtest_vulkan.log"
echo "After the test completes, results will be copied to: $OUTPUT_FILE"
echo ""

# The standard test is ~5 minutes, we give it 6 minutes (360 seconds) to be safe
# timeout will send SIGTERM, which memtest_vulkan handles gracefully
# memtest_vulkan creates its own log file, so we run it directly without redirection

if command -v timeout &> /dev/null; then
    # Pass device index "1" to run in non-interactive mode
    # Non-interactive mode doesn't use terminal control codes that cause hanging in scripts
    timeout 310 ./target/release/memtest_vulkan 1 || {
        EXIT_CODE=$?
        if [ $EXIT_CODE -eq 124 ]; then
            echo ""
            echo "Test completed (stopped after timeout - this is expected)"
        else
            echo ""
            echo "Test exited with code: $EXIT_CODE"
        fi
    }
else
    echo "WARNING: 'timeout' command not found. Test will run until manually stopped with Ctrl+C"
    echo "The standard 5-minute test will complete, then it will continue indefinitely."
    echo "Press Ctrl+C after you see 'Standard 5-minute test PASSed!'"
    echo ""
    ./target/release/memtest_vulkan 1
fi

# Copy the log file memtest_vulkan creates to our results directory
if [ -f "memtest_vulkan.log" ]; then
    cp memtest_vulkan.log "$OUTPUT_FILE"
    echo ""
    echo "=== Test Complete ==="
    echo "Results saved to: $OUTPUT_FILE"
    echo ""
else
    echo ""
    echo "WARNING: memtest_vulkan.log not found - test may not have run successfully"
fi
