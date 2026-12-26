#!/bin/bash
# Offline checks. Use after ./build.sh. The live Codex tests are opt-in.
set -euo pipefail
cd "$(dirname "$0")"
ui=0
loopback=0
for arg in "$@"; do
    case "$arg" in
        --ui) ui=1 ;;
        --loopback) loopback=1 ;;
        *) printf 'Unknown flag: %s\nUsage: ./test.sh [--ui] [--loopback]\n' "$arg" >&2; exit 2 ;;
    esac
done
cache="${SWIFT_MODULE_CACHE_PATH:-$PWD/Build/ModuleCache}"
args=(-swift-version 5 -module-cache-path "$cache" -target arm64-apple-macos15.0)
mkdir -p Build
node Tests/plugin.cjs
test -f "dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf"
test -x Tests/model-fixture.py
cmp dist/PaperDesk.xpi dist/PaperDesk.app/Contents/Resources/PaperDesk.xpi

swiftc "${args[@]}" Sources/SelectionLayout.swift Tests/Placement.swift -o Build/test-placement
Build/test-placement
code=(Sources/{Agent,Models,Paper,Reader,Chat,ComposerInput,ModelControls,MainView,Store,SelectionLayout,Transcript}.swift)
run_test(){
    local target="$1"
    shift
    local home
    home="$(mktemp -d "$PWD/Build/fixture.XXXXXX")"
    swiftc "${args[@]}" "${code[@]}" "Tests/$target.swift" -o "Build/test-$target"
    PAPERDESK_TEST_HOME="$home" "Build/test-$target" "$@"
}
run_test ModelTests
if (( loopback )); then
    swiftc "${args[@]}" "${code[@]}" Tests/Translation.swift -o Build/test-Translation
    python3 Tests/translation-local.py
fi
if (( ui )); then
    cp -R Renderer Build/
    run_test Native --ui
    run_test Render
fi
