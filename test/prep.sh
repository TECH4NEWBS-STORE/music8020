#!/bin/sh
# Copy the app into test/app and adapt it for the stub Silica (enums -> numbers, no EnterKey).
set -e
T=$(cd "$(dirname "$0")" && pwd)
rm -rf "$T/app" "$T/python"
cp -r "$T/../qml" "$T/app"
cp -r "$T/../python" "$T/python"
find "$T/app" -name '*.qml' -exec sed -i \
  -e '/EnterKey\./d' \
  -e 's/PageStatus\.Inactive/0/g; s/PageStatus\.Activating/1/g; s/PageStatus\.Active/2/g; s/PageStatus\.Deactivating/3/g' \
  -e 's/Orientation\.Portrait/1/g; s/TruncationMode\.Fade/1/g' \
  -e 's/BusyIndicatorSize\.[A-Za-z]*/0/g' {} +
# app files live in /usr/share/harbour-music8020/{qml,python}; keep the same relative layout
mkdir -p "$T/out"
rm -f "$T/out/"*.png
