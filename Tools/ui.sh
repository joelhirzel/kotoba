#!/bin/zsh
# Uses the app in a simulator the way a person does, and checks the screen and what was saved.
#
#   Tools/ui.sh                    all of it, about five minutes
#   Tools/ui.sh SessionTests       one class of KotobaUITests, or SessionTests/testADayFromStartToEnd
#   Tools/ui.sh compare            after a run: which pages look different from main. Three minutes, less the next time
#
# Runs in a simulator of its own, "Kotoba checks", so nobody's open simulator is touched.
# The pictures of the run are in build/check/screens, all on one sheet in light.png and dark.png.
set -e
cd ${0:A:h:h}
out=build/check
mkdir -p $out

if [[ $1 == compare ]]; then
  [[ -f $out/screens/light.png ]] || { print "Run Tools/ui.sh first: there are no pictures to compare"; exit 2 }
  # main is taken from git, and there is none of this in it. Pages would look different because of that alone.
  own=(Kotoba/Resources/Audio(N) Data/audio.json(N) Data/extra(N))
  (( $#own == 0 )) || { print "Not in this checkout: it has recordings or words of its own ($own). Use a worktree or a clone"; exit 2 }
  before=$out/before
  main=$(git merge-base origin/main HEAD)
  # A page can look different on another day, so the pictures of main are good for one.
  if [[ $(cat $before/build/check/screens/of 2> /dev/null) != "$main $(date +%F)" ]]; then
    [[ -d $before ]] || git clone -q --no-checkout . $before
    git -C $before fetch -q ${PWD:A} $main
    git -C $before checkout -q --force --detach $main
    rm -f $before/Kotoba/Resources/content.json
    $before/Tools/ui.sh ScreenTests > $out/before.log || { print "main's own pages could not be taken, see $out/before.log"; exit 1 }
    print "$main $(date +%F)" > $before/build/check/screens/of
  fi
  xcrun swiftc -O Tools/ui/compare.swift -o $out/compare
  $out/compare $before/build/check/screens $out/screens $out/changed.png
  [[ ! -f $out/changed.png ]] || print "Before and now, side by side: $out/changed.png"
  exit 0
fi

[[ -f Kotoba/Resources/content.json ]] || python3 Tools/build_content.py > $out/word-data.log

device=$(python3 Tools/ui/simulator.py)
rm -rf $out/ui.xcresult $out/screens
code=0
xcodebuild test -project Kotoba.xcodeproj -scheme Kotoba -destination "id=$device" -derivedDataPath $out/DerivedData \
  -resultBundlePath $out/ui.xcresult -parallel-testing-enabled YES -maximum-parallel-testing-workers ${UI_WORKERS:-3} \
  CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES ${1:+-only-testing:KotobaUITests/$1} > $out/ui-xcodebuild.log 2>&1 || code=$?

grep -E "^Test case .* (passed|failed)|: error: " $out/ui-xcodebuild.log | sed -E "s/ on 'Clone.*'//; s|^.*/KotobaUITests/||" | sort -u || true
# Why a test failed isn't in the log when several run at once.
(( code == 0 )) || xcrun xcresulttool get test-results summary --path $out/ui.xcresult 2> /dev/null | python3 -c '
import json, sys
for f in json.load(sys.stdin)["testFailures"]: print(f["testIdentifierString"] + ": " + f["failureText"])' 2> /dev/null || true
xcrun xcresulttool export attachments --path $out/ui.xcresult --output-path $out/screens > /dev/null
python3 Tools/ui/pictures.py $out/screens
xcrun swift Tools/ui/sheet.swift $out/screens

# No test at all is not a pass.
ran=$(grep -cE "^Test case .* passed" $out/ui-xcodebuild.log || true)
(( code == 0 && ran > 0 )) || { print "FAILED, all of it in $out/ui-xcodebuild.log"; exit 1 }
print "$ran passed. Pictures: $out/screens"
