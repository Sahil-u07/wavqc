#!/usr/bin/env bash
# Downloads one 10-minute hydrophone recording from the NSF Arctic Data Center
# (Bering Strait mooring A2W, doi:10.18739/A2094S) and checks its published SHA-256.
set -euo pipefail
FILE=120924_110000_AU_BS02.wav
URL="https://arcticdata.io/metacat/d1/mn/v2/object/urn:uuid:aa0a2bf8-c51a-4259-8e7d-9e03464112b0"
SHA=c28664420c5d6ba6694b48bffa2f11defc2d24f94317e32fc7baf48bb69e0b9e
mkdir -p data
[ -f "data/$FILE" ] || curl -fL -o "data/$FILE" "$URL"
echo "$SHA  data/$FILE" | sha256sum -c -
echo "expected sha256: $SHA"
