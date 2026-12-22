#!/usr/bin/env bash
# Builds the web app on Vercel, whose build machines do not include Flutter.
set -euo pipefail

git clone --quiet --depth 1 --branch stable https://github.com/flutter/flutter.git "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"

# Shrinks the Mossy Ruins artwork (see bake_level2.py). The game also works
# without this step, only with a much slower arena, so a failure is not fatal.
if python3 -m venv "$HOME/venv" && "$HOME/venv/bin/pip" install --quiet pillow; then
  "$HOME/venv/bin/python" tools/bake_level2.py
else
  echo "WARNING: Pillow is unavailable, using the original large artwork."
fi

flutter config --no-analytics >/dev/null
flutter pub get
flutter build web --release
