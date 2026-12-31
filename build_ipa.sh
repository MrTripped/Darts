#!/bin/bash
# Construit une IPA NON signée de l'appli Fléchettes (sur un Mac avec Xcode).
# Ensuite : signe-la et installe-la avec Sideloadly ou AltStore, avec ton identifiant Apple.
# Usage : ./build_ipa.sh   ->   build/Flechettes.ipa
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build
xcodebuild -project Flechettes.xcodeproj -target Flechettes -configuration Release -sdk iphoneos \
  SYMROOT="$PWD/build" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
APP=$(find build -type d -name Flechettes.app -path "*iphoneos*" | head -n 1)
if [ -z "$APP" ]; then echo "Flechettes.app introuvable après la compilation" >&2; exit 1; fi
mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry Flechettes.ipa Payload)
echo ""
echo "IPA prête : $PWD/build/Flechettes.ipa"
