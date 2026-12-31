#!/bin/zsh
# Checks Today's session on the app's own model files (Kotoba/Model), outside the app.
#
#   Tools/checks/run.sh            the rules of the session, one case each (under a minute)
#   Tools/checks/run.sh learner    also a learner doing the session for 120 days, used four ways (a few minutes)
#   Tools/checks/run.sh learner 365   the same for a year
#
# Exit code 0 only when nothing was found.
#
# Nothing here touches the app's data: every run has a folder of its own under the temp folder.
set -e
root=${0:A:h:h:h}
model=($root/Kotoba/Model/{ProgressStore,Goal,WordBook,Content,Session,History,StudyTime}.swift)
work=$(mktemp -d)

build() {
  mkdir -p $work/$1
  cp $root/Kotoba/Resources/content.json $work/$1/
  swiftc -O $model $root/Tools/checks/$1/main.swift -o $work/$1/run
}

# Runs a program with a home folder of its own. A Mac reads CFFIXED_USER_HOME, Linux reads HOME.
at_home() {
  local home=$1 code=0
  shift
  mkdir -p $home
  TZ=UTC CFFIXED_USER_HOME=$home HOME=$home "$@" || code=$?
  [[ -n $(find $home -name progress.json) ]] || { print "NOTHING WAS SAVED IN $home"; return 3 }
  return $code
}

build session_rules
cd $work/session_rules
code=0
at_home $work/session_rules/home ./run > out.txt 2>&1 || code=$?
grep FAIL out.txt || true
tail -1 out.txt
(( code <= 1 )) || print "STOPPED EARLY (exit code $code), full output: $work/session_rules/out.txt"
(( code == 0 )) || exit $code
[[ $1 == learner ]] || exit 0

build learner
cd $work/learner
runs=()
for use in daily more weekend break; do
  for memory in curve half; do
    at_home $work/learner/home_${use}_$memory ./run $use ${2:-120} 1 $memory > ${use}_$memory.txt 2>&1 &
    runs+=($!)
  done
done
for run in $runs; do
  wait $run || code=1
done
for out in *.txt; do
  print "${out:r}: $(grep -o 'Swipes a day.*' $out) · $(tail -1 $out)"
done
print "Tables day by day: $work/learner"
(( code == 0 )) || print "THE LEARNER FOUND PROBLEMS"
exit $code
