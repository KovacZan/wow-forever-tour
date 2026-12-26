#!/bin/sh
# Packs the addon as it is in the last commit: dist/WoWForeverTour-<version>.zip
cd "$(dirname "$0")/.." || exit 1
version=$(sed -n 's/^## Version: *//p' WoWForeverTour/WoWForeverTour.toc)
mkdir -p dist
git archive --format=zip --output="dist/WoWForeverTour-$version.zip" HEAD WoWForeverTour && echo "dist/WoWForeverTour-$version.zip"
