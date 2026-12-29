#!/bin/zsh
# Every check there is, one after the other. Run it before a commit: GitHub runs the same.
#
#   Tools/check.sh          about two minutes. Exit code 0 only when everything passed
#
# The full output of each step is in build/check/.
cd ${0:A:h:h}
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
    -derivedDataPath $logs/DerivedData CODE_SIGNING_ALLOWED=NO -quiet build || return 1
  cmp Kotoba/Resources/content.json $logs/DerivedData/Build/Products/Debug-iphonesimulator/Kotoba.app/content.json
}

step "word data" word_data
# The other steps read the word data. Without it they would check an old copy.
(( $#failed )) && { print "\nFAILED: $failed. The rest was not checked"; exit 1 }
step "rules and learner" Tools/checks/run.sh learner
step "app" app

(( $#failed )) && { print "\nFAILED: ${(j:, :)failed}"; exit 1 }
print "\nALL CHECKS PASSED"
