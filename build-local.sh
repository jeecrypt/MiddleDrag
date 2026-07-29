#!/usr/bin/env bash
set -euo pipefail

task_repo_root="$(cd "$(dirname "$0")" && pwd)"
task_dist_dir="$task_repo_root/dist"
task_app_dir="$task_dist_dir/MiddleDragShift2.app"

cd "$task_repo_root"
swift build -c release
task_bin_dir="$(swift build -c release --show-bin-path)"

case "$task_app_dir" in
    "$task_repo_root"/dist/*) ;;
    *)
        echo "Refusing to replace an app outside the repository dist directory." >&2
        exit 1
        ;;
esac

rm -rf "$task_app_dir"
mkdir -p "$task_app_dir/Contents/MacOS" "$task_app_dir/Contents/Resources"

/usr/bin/ditto \
    "$task_bin_dir/MiddleDragShift2" \
    "$task_app_dir/Contents/MacOS/MiddleDragShift2"
/usr/bin/ditto \
    "$task_repo_root/MiddleDrag/Info.plist" \
    "$task_app_dir/Contents/Info.plist"

chmod 755 "$task_app_dir/Contents/MacOS/MiddleDragShift2"

/usr/bin/plutil -replace CFBundleDevelopmentRegion -string en "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleExecutable -string MiddleDragShift2 "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleIdentifier -string app.middledrag.MiddleDragShift2 "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleName -string MiddleDragShift2 "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleDisplayName -string "MiddleDrag Shift2" "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundlePackageType -string APPL "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleShortVersionString -string 1.4.9 "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleVersion -string 7 "$task_app_dir/Contents/Info.plist"
/usr/bin/plutil -replace LSMinimumSystemVersion -string 15.0 "$task_app_dir/Contents/Info.plist"

# Keep the designated requirement stable between local rebuilds. Without an
# explicit requirement, ad-hoc signing falls back to the binary's cdhash, so
# every rebuild invalidates the existing macOS Accessibility permission.
task_designated_requirement='=designated => identifier "app.middledrag.MiddleDragShift2"'
/usr/bin/codesign \
    --force \
    --sign - \
    --identifier app.middledrag.MiddleDragShift2 \
    --requirements "$task_designated_requirement" \
    "$task_app_dir"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$task_app_dir"

echo "Built: $task_app_dir"
