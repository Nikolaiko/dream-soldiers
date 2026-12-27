#!/bin/sh
# Запуск из корня проекта. Сборка сохраняется в новую папку.
set -eu
source_dir=generated_images/light-tanks/source
output=${1:-generated_images/light-tanks/rendered}
work=$(mktemp -d "${TMPDIR:-/tmp}/ds-tanks.XXXXXXXX")
png=$(brew --prefix libpng)
clang++ -O3 -std=c++17 -I"$png/include" -L"$png/lib" "$source_dir/render.cpp" -lpng -lz -o "$work/render"
swiftc -O -module-cache-path "$work/swift" "$source_dir/preview.swift" -o "$work/preview"
node -e 'console.log(require("./generated_images/infantry-goggles/animations.json").clips.flatMap(c=>c.durations).join(" "))' | "$work/render" "$output"
"$work/preview" "$output"
