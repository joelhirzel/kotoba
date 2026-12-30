#!/bin/zsh
# Every check there is, one after the other. Run it before a commit.
#
#   Tools/check.sh          about two minutes. Exit code 0 only when everything passed
#   Tools/check.sh rules    without building the app. Runs on Linux too, where GitHub does it for every pull request
#   Tools/check.sh app      without the rules
#
# The full output of each step is in build/check/.
cd ${0:A:h:h}
[[ $1 == (|rules|app) ]] || { print "Tools/check.sh [rules|app]"; exit 2 }
logs=build/check
mkdir -p $logs
failed=()

step() {
  local name=$1 log=$logs/${1// /-}.log from=$SECONDS
  shift
  if "$@" > $log 2>&1; then
    print "ok    $name ($(( SECONDS - from )) s)"
  else
    print "FAIL  $name, all of it in $log"
    tail -25 $log | sed 's/^/      /'
    failed+=($name)
  fi
}

word_data() {
  python3 Tools/build_content.py || return 1
  # On GitHub every generated file has to be in the commit. Here it may still be on its way there.
  [[ -z $CI ]] || git diff --exit-code
}

app() {
  xcodebuild -project Kotoba.xcodeproj -scheme Kotoba -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath $logs/DerivedData CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES -quiet build-for-testing || return 1
  cmp Kotoba/Resources/content.json $logs/DerivedData/Build/Products/Debug-iphonesimulator/Kotoba.app/content.json
}

step "word data" word_data
# The other steps read the word data. Without it they would check an old copy.
(( $#failed )) && { print "\nFAILED: $failed. The rest was not checked"; exit 1 }
[[ $1 == app ]] || step "house rules" Tools/checks/house.py
[[ $1 == app ]] || step "review rules" Tools/checks/review_rules.py
[[ $1 == app ]] || step "rules and learner" Tools/checks/run.sh learner
[[ $1 == rules ]] || step "app" app

(( $#failed )) && { print "\nFAILED: ${(j:, :)failed}"; exit 1 }
[[ -z $1 ]] || { print "\nPassed, but this was only a part of the checks"; exit 0 }
print "\nALL CHECKS PASSED"
