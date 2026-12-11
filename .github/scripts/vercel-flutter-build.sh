#!/usr/bin/env bash
set -euo pipefail

# GitHub Actions already installs Flutter. Vercel's native Git builder does not,
# so bootstrap the pinned SDK only when it is missing.
if ! command -v flutter >/dev/null 2>&1; then
  mkdir -p .vercel-tools
  curl -fL https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.2-stable.tar.xz \
    | tar -xJ -C .vercel-tools
  export PATH="$PWD/.vercel-tools/flutter/bin:$PATH"

  # Vercel may extract the SDK as root while the build runs under another user.
  # Flutter invokes Git inside its SDK; explicitly trust this downloaded SDK
  # to avoid Git's "detected dubious ownership" safety rejection.
  git config --global --add safe.directory "$PWD/.vercel-tools/flutter"
fi

flutter --version
flutter pub get
flutter build web --release --no-pub
