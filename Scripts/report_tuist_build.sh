#!/bin/sh
set -eu

opt_in="${PROJECT_DIR:?}/.tuist-build-insights"
if [ "${CONFIGURATION:-}" != "Debug" ] || [ -n "${CI:-}" ] ||
    [ ! -f "$opt_in" ]; then
  exit 0
fi

# Tuist receives the Xcode activity log. Keep builds with local telemetry keys out.
if [ -n "${SURE_SENTRY_DSN:-}${SURE_POSTHOG_PROJECT_TOKEN:-}" ]; then
  echo "Skipping Tuist Build Insights for a build with local telemetry keys."
  exit 0
fi

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
# The reporter waits for Xcode's completed log. Bitrig deletes its temporary
# project by then, so point Tuist at the generated project in the checkout.
if ! IFS= read -r checkout < "$opt_in" ||
    [ ! -d "$checkout/Sure.xcodeproj/project.xcworkspace" ]; then
  echo "warning: See Docs/Releasing.md to update the local Tuist Build Insights configuration."
  exit 0
fi
export WORKSPACE_PATH="$checkout/Sure.xcodeproj/project.xcworkspace"
case "${BUILD_DIR:-}" in
  */Build/Products) export TUIST_INSPECT_BUILD_DERIVED_DATA_PATH="${BUILD_DIR%/Build/Products}" ;;
esac

if ! tuist inspect build; then
  echo "warning: Tuist Build Insights could not report this build."
fi
