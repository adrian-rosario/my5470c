#!/usr/bin/env bash
#
# Build My5470c.app — a real, double-clickable macOS app bundle — from the SwiftPM executable.
# macOS only (needs `swift` and `iconutil`). Run from anywhere:  bash packaging/make-app.sh
#
set -euo pipefail

# repo root (this script lives in packaging/)
cd "$(dirname "$0")/.."

APP_NAME="My5470c"              # the bundled app / executable name
PRODUCT="My5470cApp"           # SwiftPM product + target name
PACKAGE="My5470c"              # Package.swift `name:`
CONFIG="release"
BUILD_DIR=".build/${CONFIG}"
APP="${BUILD_DIR}/${APP_NAME}.app"

echo "==> swift build -c ${CONFIG}"
swift build -c "${CONFIG}"

echo "==> assembling ${APP}"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

# 1. the executable
cp "${BUILD_DIR}/${PRODUCT}" "${APP}/Contents/MacOS/${APP_NAME}"

# 2. the SwiftPM resource bundle (AppIcon.png, etc.). Bundle.module finds it in Contents/Resources;
#    copy it next to the executable too, so resource lookup works either way.
RES_BUNDLE="${BUILD_DIR}/${PACKAGE}_${PRODUCT}.bundle"
if [ -d "${RES_BUNDLE}" ]; then
	cp -R "${RES_BUNDLE}" "${APP}/Contents/Resources/"
	cp -R "${RES_BUNDLE}" "${APP}/Contents/MacOS/"
else
	# fall back to any matching bundle name SwiftPM produced
	found="$(find "${BUILD_DIR}" -maxdepth 1 -name "*_${PRODUCT}.bundle" -print -quit || true)"
	if [ -n "${found}" ]; then
		cp -R "${found}" "${APP}/Contents/Resources/"
		cp -R "${found}" "${APP}/Contents/MacOS/"
	else
		echo "   (no resource bundle found — icon will come from AppIcon.icns only)"
	fi
fi

# 3. the icon (.icns from the committed iconset)
iconutil -c icns packaging/AppIcon.iconset -o "${APP}/Contents/Resources/AppIcon.icns"

# 4. Info.plist
cp packaging/Info.plist "${APP}/Contents/Info.plist"

# 5. ad-hoc code signature, so it launches cleanly on this Mac
codesign --force --deep --sign - "${APP}" >/dev/null 2>&1 || \
	echo "   (ad-hoc codesign skipped)"

echo "==> done: ${APP}"
echo "    open \"${APP}\"        # launch it"
echo "    cp -R \"${APP}\" /Applications/   # or install it"
