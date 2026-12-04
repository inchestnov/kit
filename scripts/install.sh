#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
dest_dir="${KIT_INSTALL_DIR:-/Applications}"
dest="$dest_dir/Kit.app"
bundle_id="com.inchestnov.kit"
stage=""
previous=""
committed=0

cleanup() {
  local status=$?
  trap - EXIT
  if [[ -n "$previous" && -e "$previous" && $committed == 0 && ! -e "$dest" ]]; then
    /bin/mv "$previous" "$dest" || true
    if [[ "${KIT_NO_LAUNCH:-0}" != 1 && -d "$dest" ]]; then
      /usr/bin/open "$dest" || true
    fi
  fi
  if [[ -n "$stage" ]]; then
    if [[ $committed == 1 || -z "$previous" || ! -e "$previous" ]]; then
      /bin/rm -rf -- "$stage"
    else
      printf 'Previous app remains at %s\n' "$previous" >&2
    fi
  fi
  exit "$status"
}
trap cleanup EXIT

/usr/bin/xcrun swift build -c release
bin_dir="$(/usr/bin/xcrun swift build -c release --show-bin-path)"
/bin/mkdir -p "$dest_dir"

if [[ -L "$dest" ]]; then
  printf 'Refusing to overwrite a symbolic link at %s\n' "$dest" >&2
  exit 1
fi
if [[ -e "$dest" ]]; then
  existing_id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$dest/Contents/Info.plist" 2>/dev/null || true)"
  if [[ "$existing_id" != "$bundle_id" ]]; then
    printf 'Refusing to replace a different application at %s\n' "$dest" >&2
    exit 1
  fi
fi

stage="$(/usr/bin/mktemp -d "$dest_dir/.kit-install.XXXXXXXX")"
bundle="$stage/Kit.app"
/bin/mkdir -p "$bundle/Contents/MacOS"
/usr/bin/install -m 755 "$bin_dir/Kit" "$bundle/Contents/MacOS/Kit"
/usr/bin/install -m 644 Resources/Info.plist "$bundle/Contents/Info.plist"
/usr/bin/plutil -lint "$bundle/Contents/Info.plist"
/usr/bin/codesign --force --sign "${KIT_SIGN_IDENTITY:--}" --identifier "$bundle_id" "$bundle"
/usr/bin/codesign --verify --strict "$bundle"

# Only stop Kit from the exact installation being replaced.
regex="$(printf '%s' "$dest/Contents/MacOS/Kit" | /usr/bin/sed 's/[][\.^$*+?(){}|\\]/\\&/g')"
pattern="^${regex}([[:space:]]|$)"
if /usr/bin/pgrep -f "$pattern" >/dev/null; then
  /usr/bin/pkill -TERM -f "$pattern" || true
  for ((i=0; i<40; i++)); do
    /usr/bin/pgrep -f "$pattern" >/dev/null || break
    sleep 0.1
  done
  if /usr/bin/pgrep -f "$pattern" >/dev/null; then
    printf 'Quit Kit from its menu and try make install again.\n' >&2
    exit 1
  fi
fi

if [[ -e "$dest" ]]; then
  previous="$stage/previous.app"
  /bin/mv "$dest" "$previous"
fi
/bin/mv "$bundle" "$dest"
committed=1
if [[ "${KIT_NO_LAUNCH:-0}" != 1 ]]; then
  /usr/bin/open "$dest"
fi
printf 'Installed %s\n' "$dest"
