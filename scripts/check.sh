#!/bin/sh
# Runs the checks in docs/PROCESS.md. Run it before every commit and every review.
#
#     sh scripts/check.sh          everything, in about a minute (app windows appear)
#     sh scripts/check.sh rules    only the quick code rules
set -u
cd "$(dirname "$0")/.."

OUT="$PWD/build/check"
RESULTS="$OUT/results"
FAILED=0

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

# report "name" "lines that break the rule"
report() {
    if [ -z "$2" ]; then pass "$1"; else fail "$1"; echo "$2" | cut -c1-200; fi
}

# search "pattern" folders…
search() {
    PATTERN=$1; shift
    grep -rnE --include='*.swift' --exclude-dir=.build "$PATTERN" "$@"
}

APP=App
CORE=Packages/TeleprompterCore/Sources
COLORS='red|blue|green|black|white|gray|orange|yellow|pink|purple|brown'
project_files() { git ls-files -co --exclude-standard; }

report "Colors come from the theme" "$(search "(^|[^A-Za-z])(NS)?Color(\.($COLORS)|\((red|white|hue|srgbRed|\.sRGB))|(foregroundStyle|background|fill|tint)\(\.($COLORS)" $APP | grep -v 'DesignSystem/Theme.swift')"
report "Fonts come from the theme" "$(search '\.font\(\.|Font\.system|\.system\(size' $APP | grep -v 'DesignSystem/Theme.swift')"
report "Sizes come from the theme" "$(search '(\.padding\(|cornerRadius: |spacing: |lineWidth: |\.frame\((width|height): )(\.[a-zA-Z]+, )?[1-9]' $APP | grep -v 'DesignSystem/Theme.swift')"
report "The core package has no UI" "$(search '^import (SwiftUI|AppKit)' $CORE)"
report "No network code" "$(search 'URLSession|NWConnection|^import Network' $APP $CORE)"
report "No forced try or cast, no planned crashes" "$(search 'try!|as! |fatalError|preconditionFailure' $APP $CORE | grep -v 'init(coder:)')"
report "No leftover print or TODO" "$(search '(^|[^A-Za-z.])print\(|TODO|FIXME|HACK' $APP $CORE)"
report "No secrets or home folder paths" "$(project_files | tr '\n' '\0' | xargs -0 grep -nIE 'BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9-]{20,}|/Users/[a-z]' 2>/dev/null)"
report "No videos, installers or key files" "$(project_files | grep -iE '\.(mov|mp4|dmg|p12|env)$|\.DS_Store$')"
report "Claude is not credited in any commit" "$(git log --format='%h %an%n%B' | grep -iE 'co-authored-by:.*(claude|anthropic)|generated with.*claude')"

if [ "${1:-}" != rules ]; then
    rm -rf "$RESULTS"
    mkdir -p "$RESULTS/recording" "$RESULTS/windows" "$RESULTS/pictures"

    swift test --package-path Packages/TeleprompterCore > "$RESULTS/core.log" 2>&1 & CORE_TESTS=$!
    xcodebuild -project TeleprompterRecorder.xcodeproj -scheme TeleprompterRecorder \
        -destination 'platform=macOS,arch=arm64' -derivedDataPath "$OUT/derived" \
        SWIFT_TREAT_WARNINGS_AS_ERRORS=YES -quiet build > "$RESULTS/build.log" 2>&1 & BUILD=$!

    if wait $CORE_TESTS; then pass "Core tests"; else fail "Core tests"; grep '✘' "$RESULTS/core.log"; fi
    if wait $BUILD; then
        pass "The app builds with no warnings"
        # The parts share nothing, so they run at the same time.
        for PART in recording windows pictures; do
            open -g -n -W "$OUT/derived/Build/Products/Debug/TeleprompterRecorder.app" \
                --args -SelfTest "$RESULTS/$PART" -SelfTestPart $PART &
        done
        wait
        for PART in recording windows pictures; do
            LOG="$RESULTS/$PART/selftest.log"
            if grep -q '^RESULT: all checks passed' "$LOG" 2>/dev/null; then
                pass "Self-test, $PART: $(grep -c ^PASS "$LOG") checks"
            else
                fail "Self-test, $PART"; grep -v ^PASS "$LOG"
            fi
        done
        echo "Pictures of every screen: build/check/results/pictures"
    else
        fail "The app builds with no warnings"; grep -E 'error:|warning:' "$RESULTS/build.log"
    fi
fi

echo
if [ $FAILED = 0 ]; then echo "All checks passed"; else echo "Some checks failed. Fix them before you commit"; fi
exit $FAILED
