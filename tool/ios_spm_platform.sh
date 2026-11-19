#!/bin/sh
# Raise FlutterGeneratedPluginSwiftPackage to the project's iOS deployment
# target (15.0 — firebase_core/messaging/crashlytics refuse to resolve below
# it).
#
# `flutter pub get` regenerates the manifest with the Flutter SDK's hardcoded
# default of 13.0 every single time; only `flutter build ios` / `flutter run`
# patch it afterwards (SwiftPackageManager.updateMinimumDeployment, driven by
# IPHONEOS_DEPLOYMENT_TARGET — NOT by the Podfile's `platform :ios` line).
# Xcode resolves packages before any build phase runs, so pressing Run in
# Xcode straight after a pub get fails on the stale 13.0. Run this in between.
set -e
cd "$(dirname "$0")/.."
MANIFEST="ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift"
TARGET="$(sed -n 's/.*IPHONEOS_DEPLOYMENT_TARGET = \([0-9.]*\);.*/\1/p' \
  ios/Runner.xcodeproj/project.pbxproj | sort -V | tail -1)"

if [ ! -f "$MANIFEST" ]; then
  echo "No generated SwiftPM manifest yet — run 'flutter pub get' first." >&2
  exit 1
fi

sed -i '' "s/\.iOS(\"[0-9.]*\")/.iOS(\"$TARGET\")/" "$MANIFEST"
echo "FlutterGeneratedPluginSwiftPackage → .iOS(\"$TARGET\")"
