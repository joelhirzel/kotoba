#!/bin/zsh
# Checks Today's session on the app's own model files (Kotoba/Model), outside the app.
#
#   Tools/checks/run.sh            the rules of the session, one case each (under a minute)
#   Tools/checks/run.sh learner    also a learner doing the session for 100 days, used four ways (a few minutes)
#
# Nothing here touches the app's data: every run has a folder of its own under the temp folder.
set -e
root=${0:A:h:h:h}
model=($root/Kotoba/Model/{ProgressStore,Goal,WordBook,Content,Session}.swift)
work=$(mktemp -d)

build() {
  mkdir -p $work/$1
  cp $root/Kotoba/Resources/content.json $work/$1/
  swiftc -O $model $root/Tools/checks/$1/main.swift -o $work/$1/run
}

build session_rules
cd $work/session_rules
code=0
TZ=UTC CFFIXED_USER_HOME=$work/session_rules/home ./run > out.txt 2>&1 || code=$?
grep FAIL out.txt || true
tail -1 out.txt
(( code <= 1 )) || print "STOPPED EARLY (exit code $code), full output: $work/session_rules/out.txt"
(( code == 0 )) || exit $code
[[ $1 == learner ]] || exit 0

build learner
cd $work/learner
for use in fresh legacy weekend nogoal; do
  for learner in shaky sure; do
    (TZ=UTC CFFIXED_USER_HOME=$work/learner/home_${use}_$learner ./run $use 100 1 $learner > ${use}_$learner.txt 2>&1) &
  done
done
wait
for out in *.txt; do
  print "${out:r}: $(grep -o 'Swipes a day.*' $out) · $(tail -1 $out)"
done
print "Tables day by day: $work/learner"
