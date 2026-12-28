#!/bin/sh
set -eu

# ---------------------------------------------------------------------------
# copy_archive_dsyms.sh
#
# Runs as the Runner target's "Copy SPM dSYMs" build phase (archive / install
# builds only). Makes sure every framework embedded in the app has a matching
# dSYM in the archive's dSYMs folder, so App Store Connect can symbolicate
# crashes and the "Upload Symbols Failed / the archive did not include a dSYM
# ... with the UUIDs [...]" warning disappears.
#
# Three passes, accepting existing/source symbols only when every embedded
# architecture UUID is covered and the DWARF bundle verifies:
#   1. Matching prebuilt symbols from SourcePackages/artifacts.
#   2. Matching Flutter-generated framework symbols under BUILT_PRODUCTS_DIR.
#   3. Generate missing symbols with dsymutil, then verify every UUID. For
#      Sentry, this fallback is allowed only for Xcode's empty resource stub;
#      a real dynamic SDK must have matching supplied symbols. Other stripped
#      frameworks can yield minimal UUID metadata rather than full debug info.
# Generation or validation failures fail the archive instead of silently
# leaving mismatched symbols. Unrelated platform variants are never copied.
# ---------------------------------------------------------------------------

# Only archive / `xcodebuild install` builds produce (or need) an archive dSYMs
# folder. Regular debug/run builds are a no-op.
if [ "${ACTION:-}" != "install" ]; then
  exit 0
fi

DSYM_DEST="${DWARF_DSYM_FOLDER_PATH:-}"
if [ -z "${DSYM_DEST}" ]; then
  echo "warning: DWARF_DSYM_FOLDER_PATH is not set; skipping dSYM archival."
  exit 0
fi
mkdir -p "${DSYM_DEST}"

log() { echo "note: [copy_archive_dsyms] $*"; }

APP="${CODESIGNING_FOLDER_PATH:-}"
if [ -z "${APP}" ] || [ ! -d "${APP}" ]; then
  APP="$(find "${BUILT_PRODUCTS_DIR:-/nonexistent}" -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -n 1)"
fi

# Universal macOS binaries need symbols for EVERY architecture, not just the
# first dwarfdump row. Reject unreadable/empty symbol bundles as well.
matches_binary() {
  check_binary_ids="$(xcrun dwarfdump --uuid "$1")" || return 1
  check_symbol_ids="$(xcrun dwarfdump --uuid "$2")" || return 1
  check_binary_ids="$(printf '%s\n' "$check_binary_ids" | awk '/^UUID:/ {print $2}')"
  check_symbol_ids="$(printf '%s\n' "$check_symbol_ids" | awk '/^UUID:/ {print $2}')"
  [ -n "$check_binary_ids" ] || return 1
  for check_uuid in $check_binary_ids; do
    printf '%s\n' "$check_symbol_ids" | grep -Fxq "$check_uuid" || return 1
  done
  xcrun dwarfdump --verify "$2" >/dev/null 2>&1
}

# Copy a single .dSYM bundle into the archive dSYMs folder (idempotent, safe).
install_dsym() {
  src="$1"
  [ -n "${src}" ] || return 0
  [ -d "${src}" ] || return 0
  dest="${DSYM_DEST}/$(basename "${src}")"
  # Never copy a dSYM onto itself.
  if [ "${src}" = "${dest}" ]; then
    return 0
  fi
  candidate_name="$(basename "${src}" .framework.dSYM)"
  candidate_binary="${APP}/Contents/Frameworks/${candidate_name}.framework/${candidate_name}"
  [ -f "$candidate_binary" ] || candidate_binary="${APP}/Contents/Frameworks/${candidate_name}.framework/Versions/A/${candidate_name}"
  [ -f "$candidate_binary" ] || return 0
  # SourcePackages contains many platforms/variants with identical bundle
  # names. Never overwrite correct symbols with an unrelated variant.
  if [ -d "$dest" ] && matches_binary "$candidate_binary" "$dest"; then
    return 0
  fi
  matches_binary "$candidate_binary" "$src" || return 0
  rm -rf "${dest}"
  cp -a "${src}" "${dest}"
  log "forwarded dSYM $(basename "${src}")"
}

# 1) SPM binary dependencies (Sentry, etc.).
PACKAGES_PATH="${BUILD_DIR%Build/*}SourcePackages/artifacts"
if [ -d "${PACKAGES_PATH}" ]; then
  find "${PACKAGES_PATH}" -name "*.dSYM" -type d 2>/dev/null | while IFS= read -r dsym; do
    install_dsym "${dsym}"
  done
fi

# 2) Flutter-generated dSYMs anywhere under BUILT_PRODUCTS_DIR (skip copies that
#    already live in the archive dSYMs dir or inside the built .app bundle).
if [ -n "${BUILT_PRODUCTS_DIR:-}" ] && [ -d "${BUILT_PRODUCTS_DIR}" ]; then
  find "${BUILT_PRODUCTS_DIR}" -name "*.framework.dSYM" -type d 2>/dev/null | while IFS= read -r dsym; do
    case "${dsym}" in
      "${DSYM_DEST}"/*) continue ;;
      *.app/*) continue ;;
    esac
    install_dsym "${dsym}"
  done
fi

# 3) Fallback: guarantee a dSYM for every framework embedded in the built app.
if [ -n "${APP}" ] && [ -d "${APP}/Contents/Frameworks" ]; then
  for fw in "${APP}/Contents/Frameworks"/*.framework; do
    [ -d "${fw}" ] || continue
    name="$(basename "${fw}" .framework)"
    bin="${fw}/Versions/A/${name}"
    [ -f "${bin}" ] || bin="${fw}/${name}"
    [ -f "${bin}" ] || continue
    dest="${DSYM_DEST}/${name}.framework.dSYM"
    # A real dSYM was already placed by pass 1/2 or by Xcode itself — check UUIDs.
    if [ -d "${dest}" ]; then
      if ! matches_binary "${bin}" "${dest}"; then
        log "existing dSYM for ${name} has mismatched UUIDs. Regenerating..."
        rm -rf "${dest}"
      else
        continue
      fi
    fi
    # Sentry's static resource framework gets an empty executable injected by
    # Xcode. Real dynamic Sentry code must use its supplied SDK symbols instead.
    if [ "$name" = Sentry ]; then
      if ! xcrun otool -l "$bin" | awk '
        $1 == "sectname" { text = ($2 == "__text") }
        text && $1 == "size" { count++; if ($2 !~ /^0x0+$/) nonempty = 1; text = 0 }
        END { if (!count || nonempty) exit 1 }
      '; then
        echo 'error: Sentry contains executable code; supply its matching SDK dSYM.'
        exit 1
      fi
    fi
    if xcrun dsymutil --quiet "${bin}" -o "${dest}" && matches_binary "${bin}" "${dest}"; then
      log "generated fallback dSYM ${name}.framework.dSYM"
    else
      rm -rf "${dest}"
      echo "error: could not generate a matching dSYM for ${name}"
      exit 1
    fi
  done
fi

log "archive dSYMs folder now contains:"
ls -1 "${DSYM_DEST}" 2>/dev/null || true
exit 0
