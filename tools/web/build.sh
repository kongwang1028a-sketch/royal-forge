#!/bin/bash
cd /home/claude/forge-m0; W=${1:-/home/claude/web}; cp tools/web/forge-gpu.js $W/
godot --headless --path . --export-release Web build/web/forge.html 2>&1 | grep -E "^(SCRIPT )?ERROR" | grep -v -i leak
gzip -9 -n -c build/web/forge.pck > $W/game.bin
cmp <(gzip -dc $W/engine.bin) build/web/forge.wasm && cmp build/web/forge.js $W/forge.js && echo engine-same
T=$(( $(stat -c%s $W/engine.bin)+$(stat -c%s $W/game.bin) ))
sed "s/@T@/$T/;s/@RW@/$(stat -c%s build/web/forge.wasm)/;s/@RP@/$(stat -c%s build/web/forge.pck)/" tools/web/index.src.html > $W/index.html; ls -l $W
