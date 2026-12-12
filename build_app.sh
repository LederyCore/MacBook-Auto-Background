#!/usr/bin/env bash
set -euo pipefail

APP_NAME="LidAwake"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
INFO_PLIST="${ROOT_DIR}/Resources/Info.plist"

UNIVERSAL=false
INSTALL_APPS=false

for arg in "$@"; do
  case "$arg" in
    --universal)
      UNIVERSAL=true
      ;;
    --install)
      INSTALL_APPS=true
      ;;
    -h|--help)
      echo "Usage: ./build_app.sh [--universal] [--install]"
      echo "  --universal  Build Apple Silicon (arm64) + Intel (x86_64) universal binary"
      echo "  --install    Copy built ${APP_NAME}.app into /Applications/"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: build_app.sh must be executed on macOS (Darwin) with Xcode Command Line Tools installed." >&2
  exit 1
fi

echo "==> Building ${APP_NAME} (release)..."
cd "${ROOT_DIR}"

if [[ "${UNIVERSAL}" == true ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
fi

EXECUTABLE_PATH="${BIN_DIR}/${APP_NAME}"
if [[ ! -f "${EXECUTABLE_PATH}" ]]; then
  echo "Error: Built executable not found at ${EXECUTABLE_PATH}" >&2
  exit 1
fi

echo "==> Packaging ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${EXECUTABLE_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "${INFO_PLIST}" "${APP_BUNDLE}/Contents/Info.plist"
printf 'APPL????' > "${APP_BUNDLE}/Contents/PkgInfo"

echo "==> Applying ad-hoc code signature..."
codesign --force --deep --sign - "${APP_BUNDLE}"
codesign --verify --verbose=2 "${APP_BUNDLE}"

echo "==> Build complete: ${APP_BUNDLE}"

if [[ "${INSTALL_APPS}" == true ]]; then
  echo "==> Installing to /Applications/${APP_NAME}.app..."
  rm -rf "/Applications/${APP_NAME}.app"
  cp -R "${APP_BUNDLE}" "/Applications/${APP_NAME}.app"
  echo "==> Installed: /Applications/${APP_NAME}.app"
  echo "Run: open /Applications/${APP_NAME}.app"
else
  echo "Run:     open \"${APP_BUNDLE}\""
  echo "Install: ./build_app.sh --install   (recommended for Launch at Login)"
fi
