#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
version=2.10.0
archive="$PWD/build/dependencies/Sparkle-$version.tar.xz"
folder="$PWD/build/dependencies/Sparkle-$version"
checksum=c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c
mkdir -p "${archive:h}"
if [[ ! -e "$archive" ]]; then
    curl --fail --location --proto '=https' --tlsv1.2 "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$archive.tmp"
    mv "$archive.tmp" "$archive"
fi
[[ $(shasum -a 256 "$archive" | cut -d ' ' -f 1) == "$checksum" ]] || { print -u2 'Sparkle-Prüfsumme stimmt nicht.'; exit 1; }
if [[ ! -d "$folder/Sparkle.framework" ]]; then
    mkdir -p "$folder"
    tar -xf "$archive" -C "$folder"
fi
print -- "$folder"
