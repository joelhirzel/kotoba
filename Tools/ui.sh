#!/bin/zsh
# Uses the app in a simulator the way a person does, and checks the screen and what was saved.
#
#   Tools/ui.sh                    all of it, about five minutes
#   Tools/ui.sh SessionTests       one class of KotobaUITests, or SessionTests/testADayFromStartToEnd
#
# Runs in a simulator of its own, "Kotoba checks", so nobody's open simulator is touched.
# The pictures of the run are in build/check/screens, all on one sheet in light.png and dark.png.
set -e
cd ${0:A:h:h}
out=build/check
mkdir -p $out
[[ -f Kotoba/Resources/content.json ]] || python3 Tools/build_content.py > $out/word-data.log

device=$(python3 Tools/ui/simulator.py)
rm -rf $out/ui.xcresult $out/screens
code=0
xcodebuild test -project Kotoba.xcodeproj -scheme Kotoba -destination "id=$device" -derivedDataPath $out/DerivedData \
  -resultBundlePath $out/ui.xcresult -parallel-testing-enabled YES -maximum-parallel-testing-workers ${UI_WORKERS:-3} \
  CODE_SIGNING_ALLOWED=NO ${1:+-only-testing:KotobaUITests/$1} > $out/ui-xcodebuild.log 2>&1 || code=$?

grep -E "^Test case .* (passed|failed)|: error: " $out/ui-xcodebuild.log | sed -E "s/ on 'Clone.*'//; s|^.*/KotobaUITests/||" | sort -u || true
xcrun xcresulttool export attachments --path $out/ui.xcresult --output-path $out/screens > /dev/null
python3 Tools/ui/pictures.py $out/screens
xcrun swift Tools/ui/sheet.swift $out/screens

# No test at all is not a pass.
ran=$(grep -cE "^Test case .* passed" $out/ui-xcodebuild.log || true)
(( code == 0 && ran > 0 )) || { print "FAILED, all of it in $out/ui-xcodebuild.log"; exit 1 }
print "$ran passed. Pictures: $out/screens"
