#!/bin/bash
# Build native HeraMind extensions for the current platform.

set -e
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Default values
BUILD_FRONTEND=true
BUILD_TYPE="release"
SKIP_PACKAGE=false
SINGLE_EXT=""
BUILD_VARIANT=""
CARGO_FEATURES=""
DIST_DIR="dist/heramind/packages"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --heramind|--skip-install)
            # Accepted for callers of the previous HeraMind profile.
            shift
            ;;
        --skip-frontend)
            BUILD_FRONTEND=false
            shift
            ;;
        --skip-package)
            SKIP_PACKAGE=true
            shift
            ;;
        --debug)
            BUILD_TYPE="debug"
            shift
            ;;
        --dev|--yes|-y|--release)
            echo "HeraMind builds use the Cargo version and do not auto-install. Build with --single <id>, then upload the .nep in HeraMind." >&2
            exit 1
            ;;
        --single|--variant|--features)
            if [[ -z "${2:-}" || "$2" == -* ]]; then
                echo "$1 requires a value" >&2
                exit 1
            fi
            case "$1" in
                --single) SINGLE_EXT="$2" ;;
                --variant) BUILD_VARIANT="$2" ;;
                --features) CARGO_FEATURES="$2" ;;
            esac
            shift 2
            ;;
        --help|-h)
            echo "HeraMind Marketplace: build extensions for the current platform"
            echo ""
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --skip-frontend    Reuse existing frontend bundles"
            echo "  --skip-package     Skip creating .nep packages"
            echo "  --debug            Build in debug mode without creating packages"
            echo "  --single <id>      Build a single extension"
            echo "  --variant <name>   Hardware variant suffix (e.g., jetson, cuda)"
            echo "                      Produces xxx-linux_arm64-<name>.nep"
            echo "  --features <list>  Extra cargo features (e.g., nvdec)"
            echo "  --help, -h         Show this help message"
            echo ""
            echo "Packages are written to $DIST_DIR/ and are never installed automatically."
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            exit 1
            ;;
    esac
done

echo "======================================"
echo "HeraMind Extensions Build"
echo "======================================"
echo ""

# Detect platform
OS=$(uname -s)
ARCH=$(uname -m)

echo -e "${BLUE}Platform: $OS $ARCH${NC}"
echo -e "${BLUE}Build Type: $BUILD_TYPE${NC}"

# Get the library extension and platform string
case "$OS" in
    Darwin)
        # Rust 1.92's debuginfo stripping can misalign Mach-O dylibs on macOS 27 (rust#157750).
        export CARGO_PROFILE_RELEASE_STRIP="${CARGO_PROFILE_RELEASE_STRIP:-none}"
        case "$ARCH" in
            arm64|aarch64) PLATFORM="darwin_aarch64" ;;
            x86_64) PLATFORM="darwin_x86_64" ;;
        esac
        LIB_EXT="dylib"
        ;;
    Linux)
        case "$ARCH" in
            arm64|aarch64) PLATFORM="linux_arm64" ;;
            x86_64) PLATFORM="linux_amd64" ;;
        esac
        LIB_EXT="so"
        ;;
    MINGW*|MSYS*|CYGWIN*)
        case "$ARCH" in
            arm64|aarch64) PLATFORM="windows_arm64" ;;
            x86_64) PLATFORM="windows_amd64" ;;
        esac
        LIB_EXT="dll"
        ;;
    *)
        echo -e "${RED}Unknown OS: $OS${NC}"
        exit 1
        ;;
esac

if [ -z "${PLATFORM:-}" ]; then
    echo "Unsupported packaging platform: $OS $ARCH" >&2
    exit 1
fi

VARIANT_SUFFIX=""
case "$PLATFORM:$BUILD_VARIANT" in
    *:) ;;
    linux_arm64:jetson|linux_*:cuda) VARIANT_SUFFIX="-$BUILD_VARIANT" ;;
    *)
        echo "Invalid hardware variant '$BUILD_VARIANT' for $PLATFORM" >&2
        exit 1
        ;;
esac

EXTENSIONS=()
for manifest in extensions/*/Cargo.toml; do
    source_dir="${manifest%/Cargo.toml}"
    ext="${source_dir#extensions/}"
    if [ -f "$source_dir/metadata.json" ] && [[ -z "$SINGLE_EXT" || "$ext" == "$SINGLE_EXT" ]]; then
        EXTENSIONS+=("$ext")
    fi
done
if [ "${#EXTENSIONS[@]}" -eq 0 ]; then
    echo "No matching extension found: ${SINGLE_EXT:-extensions/}" >&2
    exit 1
fi

BUILD_ARGS=()
[ "$BUILD_TYPE" != "release" ] || BUILD_ARGS+=(--release)
[ -z "$CARGO_FEATURES" ] || BUILD_ARGS+=(--features "$CARGO_FEATURES")
for ext in "${EXTENSIONS[@]}"; do
    echo -e "  ${BLUE}Building${NC} $ext..."
    cargo build -p "$ext" "${BUILD_ARGS[@]}"
done

# Build frontend components
if [ "$BUILD_FRONTEND" = true ]; then
    echo ""
    echo -e "${BLUE}Building Frontend Components...${NC}"

    for ext in "${EXTENSIONS[@]}"; do
        FRONTEND_DIR="extensions/$ext/frontend"

        if [ -d "$FRONTEND_DIR" ] && [ -f "$FRONTEND_DIR/package.json" ]; then
            echo -e "  ${BLUE}Building${NC} $ext frontend..."

            (
                cd "$FRONTEND_DIR"
                if [ ! -d "node_modules" ]; then
                    npm install
                fi
                npm run build
            )
        fi
    done
fi

# Package into .nep files
if [ "$SKIP_PACKAGE" = false ] && [ "$BUILD_TYPE" = "release" ]; then
    echo ""
    echo -e "${BLUE}Creating .nep Packages...${NC}"

    mkdir -p "$DIST_DIR"
    WORKSPACE=$(cargo metadata --format-version 1 --no-deps)
    TARGET_DIR=$(jq -er '.target_directory' <<< "$WORKSPACE")
    if [ "$LIB_EXT" = "dll" ]; then
        TARGET_DIR=$(cygpath -u "$TARGET_DIR")
        LIB_PREFIX=""
    else
        LIB_PREFIX="lib"
    fi
    SDK_VERSION=$(awk -F '"' '/^name = "neomind-extension-sdk"$/ { getline; print $2; exit }' Cargo.lock)
    TEMP_DIR=""
    trap '[ -z "$TEMP_DIR" ] || rm -rf -- "$TEMP_DIR"' EXIT

    for ext in "${EXTENSIONS[@]}"; do
        EXT_DIR="extensions/$ext"
        CRATE=$(jq -ce --arg id "$ext" '.packages[] | select(.name == $id)' <<< "$WORKSPACE")
        LIB_NAME=$(jq -er '.targets[] | select(.crate_types | index("cdylib")) | .name' <<< "$CRATE")
        LIB_FILE="$TARGET_DIR/$BUILD_TYPE/$LIB_PREFIX$LIB_NAME.$LIB_EXT"
        BINARY_NAME="extension.${LIB_EXT}"
        EXT_VERSION=$(jq -er '.version' <<< "$CRATE")
        if ! EXT_NAME=$(jq -er --arg id "$ext" --arg version "$EXT_VERSION" '
            select(.id == $id and .version == $version and .type == "native") | .name | strings | select(length > 0)
        ' "$EXT_DIR/metadata.json"); then
            echo "$EXT_DIR/metadata.json must describe $ext $EXT_VERSION as a native extension with a name" >&2
            exit 1
        fi
        if [ ! -f "$LIB_FILE" ]; then
            echo "$ext: built binary not found: $LIB_FILE" >&2
            exit 1
        fi

        # Create temp package directory
        TEMP_DIR=$(mktemp -d)
        PACKAGE_DIR="$TEMP_DIR/$ext"

        mkdir -p "$PACKAGE_DIR/binaries/$PLATFORM"
        mkdir -p "$PACKAGE_DIR/frontend"
        mkdir -p "$PACKAGE_DIR/models"

        # Copy binary
        cp "$LIB_FILE" "$PACKAGE_DIR/binaries/$PLATFORM/$BINARY_NAME"

        # Copy ONNX Runtime library for native extensions using ort
        ORT_LIB=""
        BINARY_DIR="$PACKAGE_DIR/binaries/$PLATFORM"

        # Check common locations for ONNX Runtime library
        if [ -n "$ORT_LIB_PATH" ] && [ -d "$ORT_LIB_PATH" ]; then
            # Use ORT_LIB_PATH if set
            # IMPORTANT: Exclude dSYM directories - they contain debug symbols, not the actual library
            if [ "$LIB_EXT" = "dylib" ]; then
                # Prefer the unversioned symlink (libonnxruntime.dylib), fall back to versioned
                if [ -f "$ORT_LIB_PATH/libonnxruntime.dylib" ]; then
                    ORT_LIB="$ORT_LIB_PATH/libonnxruntime.dylib"
                else
                    ORT_LIB=$(find "$ORT_LIB_PATH" -maxdepth 1 -name "libonnxruntime*.dylib" -not -path "*/dSYM/*" 2>/dev/null | head -1)
                fi
            elif [ "$LIB_EXT" = "so" ]; then
                ORT_LIB=$(find "$ORT_LIB_PATH" -maxdepth 1 -name "libonnxruntime.so*" 2>/dev/null | head -1)
            elif [ "$LIB_EXT" = "dll" ]; then
                ORT_LIB=$(find "$ORT_LIB_PATH" -maxdepth 1 -name "onnxruntime*.dll" 2>/dev/null | head -1)
            fi
        fi

        # Also check LD_LIBRARY_PATH
        if [ -z "$ORT_LIB" ] && [ -n "$LD_LIBRARY_PATH" ]; then
            IFS=':' read -ra PATHS <<< "$LD_LIBRARY_PATH"
            for p in "${PATHS[@]}"; do
                if [ -d "$p" ]; then
                    if [ "$LIB_EXT" = "so" ]; then
                        ORT_LIB=$(find "$p" -maxdepth 1 -name "libonnxruntime.so*" 2>/dev/null | head -1)
                    fi
                    [ -n "$ORT_LIB" ] && break
                fi
            done
        fi

        if [ -n "$ORT_LIB" ] && [ -f "$ORT_LIB" ]; then
            # ort crate (>=2.0.0-rc) dlopens the unversioned libonnxruntime.{dylib|so}
            # at init time and requires the pinned minor version (rc.10: 1.22.x).
            ORT_BASENAME=$(basename "$ORT_LIB")
            ORT_MINOR=""
            if [ "$OS" = "Darwin" ] && command -v otool &> /dev/null; then
                ORT_MINOR=$(otool -L "$ORT_LIB" 2>/dev/null | grep -oE 'current version [0-9]+\.[0-9]+' | head -1 | awk '{print $3}' | cut -d. -f2)
            fi
            if [ -z "$ORT_MINOR" ] && [ "$LIB_EXT" = "dylib" ]; then
                ORT_MINOR=$(echo "$ORT_BASENAME" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 | cut -d. -f2)
            fi

            if [ "$LIB_EXT" = "dylib" ] && [ -n "$ORT_MINOR" ] && [ "$ORT_MINOR" != "22" ]; then
                echo "Found $ORT_LIB (ORT 1.$ORT_MINOR.x). Set ORT_LIB_PATH to an ONNX Runtime 1.22.x library directory." >&2
                exit 1
            fi

            cp "$ORT_LIB" "$BINARY_DIR/"
            chmod +x "$BINARY_DIR/$(basename $ORT_LIB)"
            echo -e "    ${GREEN}→${NC} Bundled ONNX Runtime: $(basename $ORT_LIB)"

            # Always provide the unversioned alias (ort crate dlopens it at init).
            # Use `cp` not `ln -sf` — symlinks don't survive zip packaging.
            ORT_BASENAME_NO_VER="libonnxruntime.$LIB_EXT"
            if [ "$LIB_EXT" = "dll" ]; then
                ORT_BASENAME_NO_VER="onnxruntime.dll"
            fi
            if [ "$(basename $ORT_LIB)" != "$ORT_BASENAME_NO_VER" ]; then
                cp "$ORT_LIB" "$BINARY_DIR/$ORT_BASENAME_NO_VER"
                chmod +x "$BINARY_DIR/$ORT_BASENAME_NO_VER"
                echo -e "    ${GREEN}→${NC} Unversioned alias: $ORT_BASENAME_NO_VER (real copy, not symlink)"
            fi

            # Verify architecture matches the target platform
            if [ "$OS" = "Darwin" ] && command -v file &> /dev/null; then
                BUNDLED_ORT_ARCH=$(file "$BINARY_DIR/$(basename $ORT_LIB)" 2>/dev/null | grep -oE 'x86_64|arm64' || echo "unknown")
                EXPECTED_ARCH=""
                case "$PLATFORM" in
                    darwin_aarch64) EXPECTED_ARCH="arm64" ;;
                esac
                if [ -n "$EXPECTED_ARCH" ] && [ "$BUNDLED_ORT_ARCH" != "$EXPECTED_ARCH" ]; then
                    echo -e "    ${RED}✗ ERROR${NC} ORT architecture mismatch! Expected $EXPECTED_ARCH but got $BUNDLED_ORT_ARCH"
                    echo -e "    ${RED}✗${NC} ORT source: $ORT_LIB"
                    echo -e "    ${RED}✗${NC} ORT_LIB_PATH: $ORT_LIB_PATH"
                    exit 1
                else
                    echo -e "    ${GREEN}✓${NC} ORT architecture verified: $BUNDLED_ORT_ARCH"
                fi
            fi
        fi

        # Bundle dependency DLLs for Windows (FFmpeg, etc.)
        # Copy ALL DLLs from FFMPEG_DIR/bin to cover transitive dependencies.
        # BtbN FFmpeg shared builds have codec DLLs (libx264-164.dll, libx265-209.dll, etc.)
        # that avcodec-61.dll depends on at load time. A curated list always misses some.
        if [ "$LIB_EXT" = "dll" ]; then
            echo -e "    ${BLUE}→${NC} Bundling Windows dependency DLLs (FFMPEG_DIR=$FFMPEG_DIR)..."

            BINARY_DIR="$PACKAGE_DIR/binaries/$PLATFORM"
            BUNDLED_COUNT=0

            # Copy all DLLs from FFMPEG_DIR/bin (covers FFmpeg + all codec dependencies)
            if [ -n "$FFMPEG_DIR" ] && [ -d "$FFMPEG_DIR/bin" ]; then
                for dll in "$FFMPEG_DIR/bin"/*.dll; do
                    [ -f "$dll" ] || continue
                    dll_name=$(basename "$dll")
                    # Skip if already bundled (e.g., onnxruntime.dll was copied above)
                    [ -f "$BINARY_DIR/$dll_name" ] && continue
                    cp "$dll" "$BINARY_DIR/" || true
                    BUNDLED_COUNT=$((BUNDLED_COUNT + 1))
                    echo -e "      ${GREEN}→${NC} $dll_name"
                done
            fi

            # Also copy from FFMPEG_DIR/lib if it exists (some distributions put DLLs there)
            if [ -n "$FFMPEG_DIR" ] && [ -d "$FFMPEG_DIR/lib" ]; then
                for dll in "$FFMPEG_DIR/lib"/*.dll; do
                    [ -f "$dll" ] || continue
                    dll_name=$(basename "$dll")
                    [ -f "$BINARY_DIR/$dll_name" ] && continue
                    cp "$dll" "$BINARY_DIR/" || true
                    BUNDLED_COUNT=$((BUNDLED_COUNT + 1))
                    echo -e "      ${GREEN}→${NC} $dll_name"
                done
            fi

            # Bundle MSVC runtime DLLs (VCRUNTIME140.dll etc.)
            # Rust cdylib compiled with MSVC links against vcruntime140.dll.
            # Not all Windows machines have the Visual C++ Redistributable installed.
            # Search common locations for these DLLs.
            VCRUNTIME_DLLS="vcruntime140 vcruntime140_1 msvcp140"
            for vcruntime_name in $VCRUNTIME_DLLS; do
                [ -f "$BINARY_DIR/${vcruntime_name}.dll" ] && continue
                FOUND_VCRT=""
                # Search in System32 (always present on Windows 10+)
                if [ -f "/c/Windows/System32/${vcruntime_name}.dll" ]; then
                    FOUND_VCRT="/c/Windows/System32/${vcruntime_name}.dll"
                elif [ -f "$SYSTEMROOT/System32/${vcruntime_name}.dll" ]; then
                    FOUND_VCRT="$SYSTEMROOT/System32/${vcruntime_name}.dll"
                # Also try the Rust toolchain's DLL directory
                elif [ -n "$RUSTUP_HOME" ]; then
                    FOUND_VCRT=$(find "$RUSTUP_HOME/toolchains" -name "${vcruntime_name}.dll" 2>/dev/null | head -1)
                fi
                if [ -n "$FOUND_VCRT" ] && [ -f "$FOUND_VCRT" ]; then
                    cp "$FOUND_VCRT" "$BINARY_DIR/" || true
                    BUNDLED_COUNT=$((BUNDLED_COUNT + 1))
                    echo -e "      ${GREEN}→${NC} ${vcruntime_name}.dll (MSVC runtime)"
                fi
            done

            if [ $BUNDLED_COUNT -gt 0 ]; then
                echo -e "    ${GREEN}✓${NC} Bundled $BUNDLED_COUNT dependency DLL(s)"
            else
                echo -e "    ${YELLOW}⚠${NC} No dependency DLLs found to bundle"
            fi
        fi

        # Bundle shared library dependencies for Linux
        # Uses ldd to automatically detect all non-system dependencies (FFmpeg, etc.)
        if [ "$LIB_EXT" = "so" ]; then
            BINARY_PATH="$PACKAGE_DIR/binaries/$PLATFORM/$BINARY_NAME"
            BINARY_DIR="$PACKAGE_DIR/binaries/$PLATFORM"

            echo -e "    ${BLUE}→${NC} Bundling Linux shared library dependencies..."

            SO_BUNDLED_COUNT=0
            while IFS= read -r line; do
                # Parse ldd output: "libname.so.X => /path/to/libname.so.X (0x...)"
                lib_soname=$(echo "$line" | awk '{print $1}')
                lib_path=$(echo "$line" | sed -n 's/.*=> *\([^ ]*\).*/\1/p')

                # Skip if no resolved path (e.g. linux-vdso)
                [ -z "$lib_path" ] && continue
                [ ! -f "$lib_path" ] && continue

                # Skip system libraries that are always present on Linux
                case "$lib_soname" in
                    linux-vdso.so*|libc.so*|libm.so*|libpthread.so*|libdl.so*|librt.so*|\
                    ld-linux*.so*|libgcc_s.so*|libstdc++.so*|libselinux.so*|\
                    libpcre2-8.so*|libsystemd.so*|libgcrypt.so*|libgpg-error.so*|\
                    libresolv.so*|libmount.so*|libblkid.so*|libuuid.so*|\
                    libbz2.so*|liblzma.so*|libz.so*|libzstd.so*)
                        continue
                        ;;
                esac

                # Skip if already bundled (e.g. onnxruntime .so was copied above)
                [ -f "$BINARY_DIR/$lib_soname" ] && continue

                # Copy the actual file (follow symlinks), named as the soname
                if cp -L "$lib_path" "$BINARY_DIR/$lib_soname" 2>/dev/null; then
                    SO_BUNDLED_COUNT=$((SO_BUNDLED_COUNT + 1))
                    echo -e "      ${GREEN}→${NC} $lib_soname"
                fi
            done < <(ldd "$BINARY_PATH" 2>/dev/null | grep "=> /")

            if [ $SO_BUNDLED_COUNT -gt 0 ]; then
                echo -e "    ${GREEN}✓${NC} Bundled $SO_BUNDLED_COUNT shared library dependency(s)"
            else
                echo -e "    ${YELLOW}⚠${NC} No shared library dependencies found to bundle"
            fi
        fi

        # Fix the binary's LC_ID_DYLIB to use @executable_path instead of absolute path
        # This is critical for Rust cdylib which sets LC_ID_DYLIB to absolute build path
        if [ "$OS" = "Darwin" ]; then
            echo -e "    ${BLUE}→${NC} Fixing library ID for macOS..."
            
            # Get the binary path
            BINARY_PATH="$PACKAGE_DIR/binaries/$PLATFORM/$BINARY_NAME"
            
            # Get the current library ID
            CURRENT_ID=$(otool -D "$BINARY_PATH" 2>/dev/null | tail -n 1)
            
            # Check if it's an absolute path (starts with /)
            if [[ "$CURRENT_ID" == /* ]]; then
                # Extract library name from absolute path
                LIB_BASENAME=$(basename "$CURRENT_ID")
                NEW_ID="@rpath/extension.dylib"
                
                # Change the library ID
                install_name_tool -id "$NEW_ID" "$BINARY_PATH" 2>/dev/null
                
                # Re-sign the library with ad-hoc signature
                codesign --force --sign - "$BINARY_PATH" 2>/dev/null
                
                echo -e "    ${GREEN}✓${NC} Changed LC_ID_DYLIB: $CURRENT_ID"
                echo -e "    ${GREEN}✓${NC} To: $NEW_ID"
                echo -e "    ${GREEN}✓${NC} Re-signed library with ad-hoc signature"
            else
                echo -e "    ${YELLOW}⚠${NC} Library ID already uses relative path: $CURRENT_ID"
            fi
        fi


        # Fix dynamic library dependencies for portability (native only)
        # Solution: Copy self-referenced dependency libraries to the package
        if [ "$OS" = "Darwin" ]; then
            echo -e "    ${BLUE}→${NC} Fixing dynamic library dependencies..."
            
            # Get the binary path
            # Get all dependent dylibs with absolute paths or @rpath references
            # Match: /Users/ (build env), /opt/homebrew/ (Homebrew), /usr/local/ (Intel Homebrew), @rpath/
            DEPS=$(otool -L "$BINARY_PATH" 2>/dev/null | \
                   grep -oE "(/Users/|/opt/homebrew/|/usr/local/|@rpath/)[^ ]+\.dylib" || true)

            if [ -n "$DEPS" ]; then
                # Add @loader_path to rpath so dylibs resolve from their own directory
                install_name_tool -add_rpath "@loader_path" \
                    "$BINARY_PATH" 2>/dev/null || true

                # Calculate hash of source library
                SOURCE_HASH=$(shasum -a 256 "$LIB_FILE" | cut -d' ' -f1)

                echo "$DEPS" | while read -r dep; do
                    # Resolve @rpath/ references to actual file paths
                    REAL_DEP="$dep"
                    if [[ "$dep" == @rpath/* ]]; then
                        LIB_BASE=$(echo "$dep" | sed 's/@rpath\///')
                        # Try ORT_LIB_PATH first, then standard search paths
                        if [ -n "$ORT_LIB_PATH" ] && [ -f "$ORT_LIB_PATH/$LIB_BASE" ]; then
                            REAL_DEP="$ORT_LIB_PATH/$LIB_BASE"
                        else
                            # Try to resolve via rpath search
                            for search_dir in /opt/homebrew/lib /usr/local/lib; do
                                if [ -f "$search_dir/$LIB_BASE" ]; then
                                    REAL_DEP="$search_dir/$LIB_BASE"
                                    break
                                fi
                            done
                        fi
                    fi

                    if [ -f "$REAL_DEP" ]; then
                        LIB_NAME=$(basename "$REAL_DEP")

                        # CRITICAL: Skip ONNX Runtime - we already bundled the correct
                        # architecture version from ORT_LIB_PATH above. The otool path
                        # points to the compile-time linked version which may have the
                        # wrong architecture (e.g. x86_64 on arm64 runner via Rosetta).
                        if [[ "$LIB_NAME" == *onnxruntime* ]]; then
                            # Only fix the reference path, don't re-copy the file
                            if [ -f "$BINARY_DIR/$LIB_NAME" ]; then
                                install_name_tool -change "$dep" "@loader_path/$LIB_NAME" \
                                    "$BINARY_PATH" 2>/dev/null && \
                                    echo -e "    ${GREEN}→${NC} Fixed ORT reference (kept bundled version): $LIB_NAME"
                            elif BUNDLED_ORT=$(ls "$BINARY_DIR"/libonnxruntime*.dylib 2>/dev/null | head -1) && [ -n "$BUNDLED_ORT" ]; then
                                # A correct ORT is already bundled under a different
                                # soname (e.g. the binary links the versioned homebrew
                                # name but we bundled the unversioned release file).
                                # Rewrite the reference to the bundled file instead of
                                # copying a MISMATCHED version from the build env.
                                BUNDLED_ORT_NAME=$(basename "$BUNDLED_ORT")
                                install_name_tool -change "$dep" "@loader_path/$BUNDLED_ORT_NAME" \
                                    "$BINARY_PATH" 2>/dev/null && \
                                    echo -e "    ${GREEN}→${NC} Fixed ORT reference (kept bundled $BUNDLED_ORT_NAME)"
                            else
                                # Fallback: no bundled ORT at all — copy from resolved path
                                cp "$REAL_DEP" "$BINARY_DIR/$LIB_NAME"
                                install_name_tool -change "$dep" "@loader_path/$LIB_NAME" \
                                    "$BINARY_PATH" 2>/dev/null && \
                                    echo -e "    ${YELLOW}⚠${NC} Copied ORT from build env (no bundled version): $LIB_NAME"
                            fi
                            continue
                        fi

                        DEP_HASH=$(shasum -a 256 "$REAL_DEP" | cut -d' ' -f1)

                        if [ "$SOURCE_HASH" == "$DEP_HASH" ]; then
                            # Self-reference - copy to package and fix reference
                            cp "$REAL_DEP" "$BINARY_DIR/$LIB_NAME"
                            install_name_tool -change "$dep" "@loader_path/$LIB_NAME" \
                                "$BINARY_PATH" 2>/dev/null && \
                                echo -e "    ${GREEN}→${NC} Copied and fixed: $LIB_NAME"
                        else
                            # Different library - copy to package
                            cp "$REAL_DEP" "$BINARY_DIR/$LIB_NAME"
                            install_name_tool -change "$dep" "@loader_path/$LIB_NAME" \
                                "$BINARY_PATH" 2>/dev/null && \
                                echo -e "    ${GREEN}→${NC} Copied dependency: $LIB_NAME"
                        fi
                    fi
                done
            fi

            # Phase 2: Iteratively fix inter-dependencies among ALL bundled dylibs
            # FFmpeg/ORT/etc have deep transitive dep trees. Loop until no changes.
            echo -e "    ${BLUE}→${NC} Fixing transitive dylib dependencies..."

            CHANGED=true
            ITER=0
            while [ "$CHANGED" = true ] && [ $ITER -lt 10 ]; do
                CHANGED=false
                ITER=$((ITER + 1))

                for BUNDLED_LIB in "$BINARY_DIR"/*.dylib; do
                    [ -f "$BUNDLED_LIB" ] || continue
                    LIB_BASE=$(basename "$BUNDLED_LIB")

                    # Fix the dylib's own ID to use @loader_path
                    install_name_tool -id "@loader_path/$LIB_BASE" "$BUNDLED_LIB" 2>/dev/null

                    # Find all absolute-path dependencies
                    TRAN_DEPS=$(otool -L "$BUNDLED_LIB" 2>/dev/null | \
                               grep -oE "(/Users/|/opt/homebrew/|/usr/local/)[^ ]+\.dylib" || true)

                    if [ -n "$TRAN_DEPS" ]; then
                        install_name_tool -add_rpath "@loader_path" "$BUNDLED_LIB" 2>/dev/null || true

                        echo "$TRAN_DEPS" | while read -r tdep; do
                            if [ -f "$tdep" ]; then
                                TDEP_NAME=$(basename "$tdep")
                                if [ ! -f "$BINARY_DIR/$TDEP_NAME" ]; then
                                    cp "$tdep" "$BINARY_DIR/$TDEP_NAME"
                                fi
                                install_name_tool -change "$tdep" "@loader_path/$TDEP_NAME" \
                                    "$BUNDLED_LIB" 2>/dev/null
                            fi
                        done
                        CHANGED=true
                    fi

                    # Also find @rpath/ dependencies and rewrite to @loader_path
                    RPATH_DEPS=$(otool -L "$BUNDLED_LIB" 2>/dev/null | \
                                 grep -oE "@rpath/[^ ]+\.dylib" || true)

                    if [ -n "$RPATH_DEPS" ]; then
                        echo "$RPATH_DEPS" | while read -r rdep; do
                            RDEP_NAME=$(echo "$rdep" | sed 's/@rpath\///')

                            # If already bundled, just fix the reference
                            if [ -f "$BINARY_DIR/$RDEP_NAME" ]; then
                                install_name_tool -change "$rdep" "@loader_path/$RDEP_NAME" \
                                    "$BUNDLED_LIB" 2>/dev/null
                            else
                                # Try to find the library on the system
                                FOUND_LIB=""
                                for search_dir in "$ORT_LIB_PATH" /opt/homebrew/lib /opt/homebrew/opt/*/lib /usr/local/lib; do
                                    if [ -f "$search_dir/$RDEP_NAME" ]; then
                                        FOUND_LIB="$search_dir/$RDEP_NAME"
                                        break
                                    fi
                                done

                                if [ -n "$FOUND_LIB" ] && [ -f "$FOUND_LIB" ]; then
                                    cp "$FOUND_LIB" "$BINARY_DIR/$RDEP_NAME"
                                    install_name_tool -change "$rdep" "@loader_path/$RDEP_NAME" \
                                        "$BUNDLED_LIB" 2>/dev/null
                                    echo -e "    ${GREEN}→${NC} Resolved @rpath dep: $RDEP_NAME"
                                fi
                            fi
                        done
                        CHANGED=true
                    fi

                    codesign --force --sign - "$BUNDLED_LIB" 2>/dev/null || true
                done
            done

            # Count bundled dylibs
            DYLIB_COUNT=$(ls "$BINARY_DIR"/*.dylib 2>/dev/null | wc -l | tr -d ' ')
            echo -e "    ${GREEN}✓${NC} Fixed $DYLIB_COUNT dylibs ($ITER iterations)"

            # CRITICAL: Re-sign the main extension binary AFTER all install_name_tool changes.
            # install_name_tool modifies load commands which invalidates the code signature.
            # Without this, macOS kills the runner process with SIGKILL (Code Signature Invalid).
            codesign --force --sign - "$BINARY_PATH" 2>/dev/null && \
                echo -e "    ${GREEN}✓${NC} Re-signed main binary after dependency fixes"
        fi


        # Fix dynamic library dependencies for Linux (set rpath for bundled libraries)
        if [ "$OS" = "Linux" ]; then
            BINARY_PATH="$PACKAGE_DIR/binaries/$PLATFORM/$BINARY_NAME"
            BINARY_DIR="$PACKAGE_DIR/binaries/$PLATFORM"

            # Check if patchelf is available
            if command -v patchelf &> /dev/null; then
                # Set rpath to $ORIGIN (current directory) so the binary can find bundled libraries
                echo -e "    ${BLUE}→${NC} Setting rpath for Linux..."
                patchelf --set-rpath '$ORIGIN' "$BINARY_PATH" 2>/dev/null && \
                    echo -e "    ${GREEN}✓${NC} Set rpath to \$ORIGIN" || \
                    echo -e "    ${YELLOW}⚠${NC} Could not set rpath (may already be correct)"
            fi
        fi


        # Copy frontend
        FRONTEND_DIST="$EXT_DIR/frontend/dist"
        if [ -d "$FRONTEND_DIST" ]; then
            cp -R "$FRONTEND_DIST/." "$PACKAGE_DIR/frontend/"
        fi

        # Copy models from extension directory if available
        EXT_MODELS_DIR="$EXT_DIR/models"
        if [ -d "$EXT_MODELS_DIR" ]; then
            # Copy model files (.onnx, .bin, .pt, etc.)
            for model_file in "$EXT_MODELS_DIR"/*.onnx "$EXT_MODELS_DIR"/*.bin; do
                if [ -f "$model_file" ]; then
                    cp "$model_file" "$PACKAGE_DIR/models/"
                    echo -e "    ${BLUE}→${NC} Including $(basename $model_file)"
                fi
            done
            # Copy text resources (vocab.txt, labels.txt, etc.)
            for txt_file in "$EXT_MODELS_DIR"/*.txt; do
                if [ -f "$txt_file" ]; then
                    cp "$txt_file" "$PACKAGE_DIR/models/"
                    echo -e "    ${BLUE}→${NC} Including $(basename $txt_file)"
                fi
            done
        fi

        # Copy frontend.json
        if [ -f "$EXT_DIR/frontend/frontend.json" ]; then
            cp "$EXT_DIR/frontend/frontend.json" "$PACKAGE_DIR/"
        fi

        # Copy sidecar/ (Python process extensions, e.g. DeepStream sidecar)
        # Bundled recursively as a separate top-level directory in the package.
        if [ -d "$EXT_DIR/sidecar" ]; then
            mkdir -p "$PACKAGE_DIR/sidecar"
            # Copy all .py files, __init__.py, requirements-*.txt, README.md
            cp "$EXT_DIR/sidecar"/*.py "$PACKAGE_DIR/sidecar/" 2>/dev/null || true
            cp "$EXT_DIR/sidecar"/__init__.py "$PACKAGE_DIR/sidecar/" 2>/dev/null || true
            cp "$EXT_DIR/sidecar"/requirements-*.txt "$PACKAGE_DIR/sidecar/" 2>/dev/null || true
            cp "$EXT_DIR/sidecar"/README.md "$PACKAGE_DIR/sidecar/" 2>/dev/null || true
            SIDECAR_COUNT=$(ls "$PACKAGE_DIR/sidecar"/*.py 2>/dev/null | wc -l | tr -d ' ')
            echo -e "    ${GREEN}→${NC} Bundled sidecar: $SIDECAR_COUNT .py files"
        fi

        # Check if models are included
        HAS_MODELS="false"
        if [ -d "$EXT_DIR/models" ] && ls "$EXT_DIR/models"/*.onnx 1> /dev/null 2>&1; then
            HAS_MODELS="true"
        fi

        # Generate dashboard_components from frontend.json
        DASHBOARD_COMPONENTS="[]"
        if [ -f "$EXT_DIR/frontend/frontend.json" ]; then
            FRONTEND_JSON="$EXT_DIR/frontend/frontend.json"

            # Read entrypoint from frontend.json and resolve actual file
            ENTRYPOINT=$(jq -r '.entrypoint // ""' "$FRONTEND_JSON" 2>/dev/null)

            # Check if the entrypoint file exists, try alternate extensions if not
            ACTUAL_ENTRYPOINT="$ENTRYPOINT"
            if [ ! -f "$EXT_DIR/frontend/dist/$ENTRYPOINT" ]; then
                # Try .umd.cjs instead of .umd.js
                if [ -f "$EXT_DIR/frontend/dist/${ENTRYPOINT%.umd.js}.umd.cjs" ]; then
                    ACTUAL_ENTRYPOINT="${ENTRYPOINT%.umd.js}.umd.cjs"
                fi
            fi
            if [ ! -f "$PACKAGE_DIR/frontend/$ACTUAL_ENTRYPOINT" ] || [ ! -s "$PACKAGE_DIR/frontend/$ACTUAL_ENTRYPOINT" ]; then
                echo "Missing frontend bundle for $ext: $ACTUAL_ENTRYPOINT" >&2
                exit 1
            fi

            # Read global_name from vite.config.ts (the name field in build.lib)
            GLOBAL_NAME=""
            if [ -f "$EXT_DIR/frontend/vite.config.ts" ]; then
                GLOBAL_NAME=$(grep -o "name: *'[^']*'" "$EXT_DIR/frontend/vite.config.ts" 2>/dev/null | head -1 | sed "s/name: *'\\([^']*\\)'/\\1/")
                if [ -z "$GLOBAL_NAME" ]; then
                    GLOBAL_NAME=$(grep -o 'name: *"[^"]*"' "$EXT_DIR/frontend/vite.config.ts" 2>/dev/null | head -1 | sed 's/name: *"\([^"]*\)"/\1/')
                fi
            fi

            # Generate component type from extension ID
            # Use full extension ID (with hyphens converted) to ensure uniqueness
            # e.g., yolo-device-inference -> yolo-device-inference-card
            # e.g., yolo-video -> yolo-video-card (remove -v2 suffix for cleaner names)
            COMPONENT_TYPE=$(echo "$ext" | sed 's/-v2$//' | sed 's/-v1$//')"-card"

            # For multi-component extensions, each component needs a unique type
            # The dashboard registry uses type as the registry key.
            # We slugify the component's export name (PascalCase → kebab-case).
            # Single-component extensions keep the extension-based type for backward compat.
            COMPONENT_COUNT=$(jq '.components | length' "$FRONTEND_JSON" 2>/dev/null || echo "0")

            # Convert components to dashboard_components format
            # Note: category must be one of: chart, metric, table, control, media, custom, other
            if [ -n "$GLOBAL_NAME" ]; then
                DASHBOARD_COMPONENTS=$(jq -c --arg entrypoint "$ACTUAL_ENTRYPOINT" --arg component_type "$COMPONENT_TYPE" --arg global_name "$GLOBAL_NAME" --argjson component_count "$COMPONENT_COUNT" '
                    [.components[] | {
                        "type": (if $component_count > 1 then
                            (.name | gsub("(?<=[a-z0-9])(?=[A-Z])"; "-") | ascii_downcase)
                        else $component_type end),
                        "name": .displayName,
                        "description": .description,
                        "category": (if .type == "card" then "custom"
                                     elif .type == "widget" then "custom"
                                     elif .type == "panel" then "custom"
                                     elif .type == "chart" then "chart"
                                     elif .type == "metric" then "metric"
                                     elif .type == "table" then "table"
                                     elif .type == "control" then "control"
                                     elif .type == "media" then "media"
                                     else "other" end),
                        "icon": .icon,
                        "bundle_path": ("frontend/" + $entrypoint),
                        "export_name": .name,
                        "global_name": $global_name,
                        "size_constraints": {
                            "min_w": (.minSize.width // 200),
                            "min_h": (.minSize.height // 150),
                            "default_w": (.defaultSize.width // 300),
                            "default_h": (.defaultSize.height // 200),
                            "max_w": (.maxSize.width // 800),
                            "max_h": (.maxSize.height // 600)
                        },
                        "has_data_source": (.hasDataSource // false),
                        "has_display_config": true,
                        "has_actions": false,
                        "max_data_sources": (if (.hasDataSource // false) then 1 else 0 end),
                        "data_source_allowed_types": (.dataSourceAllowedTypes // null),
                        "config_schema": (if .configSchema then
                            {
                                "type": "object",
                                "properties": (.configSchema | to_entries | map({
                                    (.key): {
                                        "type": (if .value.type == "string" then "string"
                                                 elif .value.type == "number" then "number"
                                                 elif .value.type == "boolean" then "boolean"
                                                 else "string" end),
                                        "title": .value.title,
                                        "description": .value.description,
                                        "default": .value.default,
                                        "enum": .value.enum,
                                        "enumTitles": .value.enumTitles
                                    }
                                }) | add // {}),
                                "ui_hints": (if .uiHints then {
                                    "field_order": .uiHints.fieldOrder,
                                    "visibility_rules": ((.uiHints.visibilityRules // []) | map({
                                        "field": .field,
                                        "condition": .condition,
                                        "value": .value,
                                        "then_show": .thenShow
                                    }))
                                } else null end)
                            }
                        else null end),
                        "default_config": (if .configSchema then
                            (.configSchema | to_entries | map(select(.value.default != null)) | map({
                                (.key): .value.default
                            }) | add // {})
                        else null end),
                        "variants": []
                    }]
                ' "$FRONTEND_JSON" 2>/dev/null)
                echo -e "    ${BLUE}→${NC} Global name: $GLOBAL_NAME"
            else
                DASHBOARD_COMPONENTS=$(jq -c --arg entrypoint "$ACTUAL_ENTRYPOINT" --arg component_type "$COMPONENT_TYPE" --argjson component_count "$COMPONENT_COUNT" '
                    [.components[] | {
                        "type": (if $component_count > 1 then
                            (.name | gsub("(?<=[a-z0-9])(?=[A-Z])"; "-") | ascii_downcase)
                        else $component_type end),
                        "name": .displayName,
                        "description": .description,
                        "category": (if .type == "card" then "custom"
                                     elif .type == "widget" then "custom"
                                     elif .type == "panel" then "custom"
                                     elif .type == "chart" then "chart"
                                     elif .type == "metric" then "metric"
                                     elif .type == "table" then "table"
                                     elif .type == "control" then "control"
                                     elif .type == "media" then "media"
                                     else "other" end),
                        "icon": .icon,
                        "bundle_path": ("frontend/" + $entrypoint),
                        "export_name": .name,
                        "size_constraints": {
                            "min_w": (.minSize.width // 200),
                            "min_h": (.minSize.height // 150),
                            "default_w": (.defaultSize.width // 300),
                            "default_h": (.defaultSize.height // 200),
                            "max_w": (.maxSize.width // 800),
                            "max_h": (.maxSize.height // 600)
                        },
                        "has_data_source": (.hasDataSource // false),
                        "has_display_config": true,
                        "has_actions": false,
                        "max_data_sources": (if (.hasDataSource // false) then 1 else 0 end),
                        "data_source_allowed_types": (.dataSourceAllowedTypes // null),
                        "config_schema": (if .configSchema then
                            {
                                "type": "object",
                                "properties": (.configSchema | to_entries | map({
                                    (.key): {
                                        "type": (if .value.type == "string" then "string"
                                                 elif .value.type == "number" then "number"
                                                 elif .value.type == "boolean" then "boolean"
                                                 else "string" end),
                                        "title": .value.title,
                                        "description": .value.description,
                                        "default": .value.default,
                                        "enum": .value.enum,
                                        "enumTitles": .value.enumTitles
                                    }
                                }) | add // {}),
                                "ui_hints": (if .uiHints then {
                                    "field_order": .uiHints.fieldOrder,
                                    "visibility_rules": ((.uiHints.visibilityRules // []) | map({
                                        "field": .field,
                                        "condition": .condition,
                                        "value": .value,
                                        "then_show": .thenShow
                                    }))
                                } else null end)
                            }
                        else null end),
                        "default_config": (if .configSchema then
                            (.configSchema | to_entries | map(select(.value.default != null)) | map({
                                (.key): .value.default
                            }) | add // {})
                        else null end),
                        "variants": []
                    }]
                ' "$FRONTEND_JSON" 2>/dev/null)
                echo -e "    ${YELLOW}⚠${NC} No global_name found in vite.config.ts"
            fi

            if [ -z "$DASHBOARD_COMPONENTS" ] || [ "$DASHBOARD_COMPONENTS" = "null" ]; then
                DASHBOARD_COMPONENTS="[]"
            fi

            echo -e "    ${BLUE}→${NC} Generated dashboard_components"
        fi

        # Build manifest JSON using jq for proper escaping
        # env_hints: optional runner-injected env vars declared in metadata.json
        # (e.g. {"ORT_DYLIB_PATH": "{binaries}/{ort_lib}"}); absent → null.
        # `{ort_lib}` is resolved HERE to the platform's onnxruntime filename
        # (dylib/so/dll); `{binaries}`/`{extension_dir}` stay for the runner.
        case "$PLATFORM" in
            windows*) ORT_LIB_NAME="onnxruntime.dll" ;;
            linux*)   ORT_LIB_NAME="libonnxruntime.so" ;;
            *)        ORT_LIB_NAME="libonnxruntime.dylib" ;;
        esac
        ENV_HINTS=$(jq -c --arg ort "$ORT_LIB_NAME" '
            .env_hints | if . == null then null else map_values(gsub("\\{ort_lib\\}"; $ort)) end
        ' "$EXT_DIR/metadata.json")

        MANIFEST_JSON=$(jq -n \
                --arg format "heramind-extension-package" \
                --arg format_version "2.0" \
                --argjson abi_version 3 \
                --arg id "$ext" \
                --arg name "$EXT_NAME" \
                --arg version "$EXT_VERSION" \
                --arg sdk_version "$SDK_VERSION" \
                --arg type "native" \
                --arg platform "$PLATFORM" \
                --arg lib_ext "$LIB_EXT" \
                --argjson has_models "$HAS_MODELS" \
                --argjson dashboard_components "$DASHBOARD_COMPONENTS" \
                --argjson env_hints "$ENV_HINTS" \
                '{
                    format: $format,
                    format_version: $format_version,
                    abi_version: $abi_version,
                    id: $id,
                    name: $name,
                    version: $version,
                    sdk_version: $sdk_version,
                    type: $type,
                    binaries: { ($platform): ("binaries/" + $platform + "/extension." + $lib_ext) },
                    frontend: {
                        "components": $dashboard_components
                    }
                } | if $has_models then . + {"models": "models/"} else . end
                  | if $env_hints != null then . + {"env_hints": $env_hints} else . end')

        echo "$MANIFEST_JSON" > "$PACKAGE_DIR/manifest.json"

        OUTPUT_FILE="$DIST_DIR/${ext}-${EXT_VERSION}-${PLATFORM}${VARIANT_SUFFIX}.nep"
        find "$PACKAGE_DIR/binaries" -type f \( -name '*.so*' -o -name '*.dylib' \) -exec chmod +x {} +

        python3 - "$PACKAGE_DIR" "$OUTPUT_FILE" << 'PYEOF'
from pathlib import Path
import sys
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

package, output = map(Path, sys.argv[1:])
with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
    pending = Path(scratch) / output.name
    with ZipFile(pending, 'w', ZIP_DEFLATED) as archive:
        for path in sorted(package.rglob('*')):
            archive.write(path, path.relative_to(package))
    with ZipFile(pending) as archive:
        bad = archive.testzip()
        if bad is not None:
            sys.exit(f'CRC check failed for {bad}')
    pending.replace(output)
PYEOF

        rm -rf -- "$TEMP_DIR"
        TEMP_DIR=""

        echo -e "  ${GREEN}✓${NC} $ext -> $OUTPUT_FILE"
    done

    echo ""
    echo -e "${GREEN}Packages created in $DIST_DIR/${NC}"

    # === Windows DLL Dependency Diagnostic ===
    # Use PowerShell to call dumpbin (not on PATH in Git Bash)
    if [ "$LIB_EXT" = "dll" ]; then
        echo ""
        echo -e "${BLUE}=== Windows DLL Dependency Diagnostic ===${NC}"
        for nep in "$DIST_DIR"/*-"$PLATFORM$VARIANT_SUFFIX".nep; do
            [ -f "$nep" ] || continue
            ext_name=$(basename "$nep" | sed 's/-[0-9].*//')
            echo -e "  ${BLUE}--- $ext_name ---${NC}"

            # Extract to temp dir
            tmp_dir=$(mktemp -d)
            unzip -q -o "$nep" -d "$tmp_dir" 2>/dev/null || continue

            # Find extension DLL (skip known dependency DLLs)
            ext_dll=$(find "$tmp_dir/binaries" -name "*.dll" ! -name "avcodec*" ! -name "avformat*" ! -name "avutil*" ! -name "swscale*" ! -name "swresample*" ! -name "avdevice*" ! -name "avfilter*" ! -name "onnxruntime*" 2>/dev/null | head -1)

            if [ -n "$ext_dll" ]; then
                echo "  Extension: $(basename "$ext_dll")"
                # Use PowerShell to run dumpbin
                pwsh -NoProfile -Command "
                    \$dll = '$ext_dll' -replace '\\\\','/'
                    # Try dumpbin first
                    \$dumpbin = Get-ChildItem 'C:\Program Files*\Microsoft Visual Studio\*\*\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
                    if (\$dumpbin) {
                        Write-Host '  DLL Dependencies (dumpbin):'
                        & \$dumpbin.FullName /dependents \$dll 2>&1 | Select-String '\.dll$' | ForEach-Object { Write-Host \"    \$(\$_.Line.Trim())\" }
                    } else {
                        # Fallback: use objdump from MinGW or strings
                        Write-Host '  DLL Dependencies (strings fallback):'
                        # Extract DLL names from the PE import table
                        \$bytes = [System.IO.File]::ReadAllBytes(\$dll)
                        \$text = [System.Text.Encoding]::ASCII.GetString(\$bytes)
                        \$matches = [regex]::Matches(\$text, '[\w-]+\.dll')
                        \$matches | ForEach-Object { \$_.Value } | Sort-Object -Unique | ForEach-Object { Write-Host \"    \$_\" }
                    }
                " 2>/dev/null
                echo "  Bundled DLLs:"
                find "$tmp_dir/binaries" -name "*.dll" -exec basename {} \; | sort | sed 's/^/    /'
            fi

            rm -rf "$tmp_dir"
        done
        echo -e "${BLUE}=== End DLL Diagnostic ===${NC}"
    fi
fi

echo ""
echo -e "${GREEN}Build complete!${NC}"
echo "Built ${#EXTENSIONS[@]} extension(s); nothing was installed."
