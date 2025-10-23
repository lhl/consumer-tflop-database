#!/bin/bash

# Exit on error
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROCM_BW_DIR="$SCRIPT_DIR/rocm_bandwidth_test"
RESULTS_DIR="$SCRIPT_DIR/results"

echo "=== ROCm Bandwidth Test runner ==="

# Create results directory if it doesn't exist
mkdir -p "$RESULTS_DIR"

# Step 1: Init/update git submodules (including nested ones)
echo "Checking rocm_bandwidth_test submodule..."
if [ ! -d "$ROCM_BW_DIR/.git" ]; then
    echo "Initializing rocm_bandwidth_test submodule..."
    git submodule update --init --recursive rocm_bandwidth_test
else
    echo "rocm_bandwidth_test submodule already initialized"
    echo "Checking for nested submodules..."
    cd "$ROCM_BW_DIR"
    if [ ! -d "deps/3rd_party/fmt/.git" ]; then
        echo "Initializing nested submodules..."
        git submodule update --init --recursive
    else
        echo "Nested submodules already initialized"
    fi
    cd "$SCRIPT_DIR"
fi

# Step 2: Check for cmake
echo "Checking for CMake..."
if ! command -v cmake &> /dev/null; then
    echo "ERROR: cmake not found!"
    echo ""
    echo "Please install CMake:"

    # Detect OS and provide installation instructions
    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        if command -v apt &> /dev/null; then
            echo "  On Debian/Ubuntu: sudo apt install cmake"
        elif command -v pacman &> /dev/null; then
            echo "  On Arch Linux: sudo pacman -S cmake"
        elif command -v dnf &> /dev/null; then
            echo "  On Fedora: sudo dnf install cmake"
        else
            echo "  Use your distribution's package manager to install cmake"
        fi
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        echo "  On macOS: brew install cmake"
    else
        echo "  Please install CMake from https://cmake.org"
    fi
    exit 1
fi

cmake_version=$(cmake --version | head -1)
echo "Found: $cmake_version"

# Step 3: Check for ROCm
echo "Checking for ROCm installation..."
if [ -z "$ROCM_PATH" ] && [ -d "/opt/rocm" ]; then
    export ROCM_PATH=/opt/rocm
    echo "Set ROCM_PATH=/opt/rocm"
fi

if [ -n "$ROCM_PATH" ]; then
    echo "ROCm found at: $ROCM_PATH"
    export PATH="$ROCM_PATH/bin:$PATH"
    export LD_LIBRARY_PATH="$ROCM_PATH/lib:$LD_LIBRARY_PATH"
else
    echo "WARNING: ROCm not found. This tool requires ROCm to run."
    echo "Please install ROCm from: https://rocm.docs.amd.com"
fi

# Step 4: Build and install if necessary
cd "$ROCM_BW_DIR"
INSTALL_DIR="$ROCM_BW_DIR/install"
echo "Building rocm_bandwidth_test..."
if [ ! -f "install/usr/local/bin/rocm_bandwidth_test" ]; then
    echo "Binary not found, building and installing from source..."
    mkdir -p build
    cd build
    cmake .. -DCMAKE_BUILD_TYPE=Release -DAMD_APP_STANDALONE_BUILD_PACKAGE=ON
    make -j$(nproc)
    make install DESTDIR="$INSTALL_DIR"
    cd ..
else
    echo "Binary already exists, checking if rebuild needed..."
    # Check if source is newer than binary
    if [ "CMakeLists.txt" -nt "install/usr/local/bin/rocm_bandwidth_test" ]; then
        echo "Source files updated, rebuilding and installing..."
        cd build
        cmake .. -DCMAKE_BUILD_TYPE=Release -DAMD_APP_STANDALONE_BUILD_PACKAGE=ON
        make -j$(nproc)
        make install DESTDIR="$INSTALL_DIR"
        cd ..
    else
        echo "Binary is up to date, skipping build"
    fi
fi

echo ""
echo "=== Running ROCm Bandwidth Test ==="
echo ""

# Step 5: Run with output logging
# Generate timestamp for output file
TIMESTAMP=$(date +'%Y-%m-%d_%H-%M-%S')
TEST_NAME="rocm_bandwidth"
OUTPUT_FILE="$RESULTS_DIR/${TEST_NAME}_${TIMESTAMP}.txt"

echo "Output will be logged to: $OUTPUT_FILE"
echo ""

# Set library paths to include installed libraries and plugins
# Put ROCm system libraries at the very beginning to avoid conda conflicts
export LD_LIBRARY_PATH="$ROCM_PATH/lib:$ROCM_PATH/lib64:$INSTALL_DIR/usr/local/lib:$LD_LIBRARY_PATH"
export PATH="$INSTALL_DIR/usr/local/bin:$PATH"
export LD_AWB_PLUGIN_LIBRARY_PATH="$INSTALL_DIR/usr/local/lib/rocm_bandwidth_test/plugins"

# Run the test with tee to show output and save to file
# Using 'p2p' preset which tests peer-to-peer device memory bandwidth
env LD_LIBRARY_PATH="$ROCM_PATH/lib:$ROCM_PATH/lib64:$INSTALL_DIR/usr/local/lib" rocm_bandwidth_test run tb p2p 2>&1 | tee "$OUTPUT_FILE"

echo ""
echo "=== Test Complete ==="
echo "Results saved to: $OUTPUT_FILE"
