#!/usr/bin/env bats
# `zmx run <name> -d --exec` starts the program itself, never a shell before it.

load test_helper

gone() {
  for _ in $(seq 50); do "$ZMX" ls --short 2>/dev/null | grep -qx "$1" || return 0; sleep 0.1; done
  return 1
}

# A home whose login shell hangs, as one that waits for a slow disk.
slow_home() {
  mkdir -p "$BATS_TEST_TMPDIR/home"
  echo 'touch "$HOME/shell-ran"; sleep 60' > "$BATS_TEST_TMPDIR/home/.bash_profile"
  echo "$BATS_TEST_TMPDIR/home"
}

@test "exec: a login shell that hangs does not hold the program up" {
  home="$(slow_home)"
  HOME="$home" "$ZMX" run direct -d --exec /bin/sh -c 'echo up-$((40+2)); sleep 30'
  wait_for_output direct up-42 2
  [ ! -e "$home/shell-ran" ]
}

@test "exec: arguments arrive as they are" {
  "$ZMX" run words -d --exec /bin/sh -c 'printf "<%s>" "$@"; sleep 30' name -d --exec '-debug' 'a b' '$HOME;"x"' ''
  wait_for_output words "<-d><--exec><-debug><a b><\$HOME;\"x\"><>"
}

@test "exec: the program gets the folder, the variables and the session's name" {
  cd "$BATS_TEST_TMPDIR"
  OWN_WORD=kept "$ZMX" run place -d --exec /bin/sh -c 'echo "$OWN_WORD-$ZMX_SESSION-$(basename "$PWD")-"; sleep 30'
  wait_for_output place "kept-place-$(basename "$BATS_TEST_TMPDIR")-"
}

@test "exec: the session ends with the program" {
  "$ZMX" run short -d --exec /bin/sh -c 'sleep 1'
  wait_for_session short
  gone short
}

@test "exec: nothing the program prints ends the session" {
  "$ZMX" run marks -d --exec /bin/sh -c 'sleep 1; printf "ZMX_TASK_%s:7\n" COMPLETED; echo seen-$((40+2)); sleep 30'
  wait_for_output marks seen-42 5
  run "$ZMX" ls
  [[ "$output" == *"name=marks"* ]]
  [[ "$output" != *"ended="* ]]
}

@test "exec: a session that is there is left alone" {
  "$ZMX" run there -d --exec /bin/cat
  wait_for_session there
  run "$ZMX" run there -d --exec /bin/echo typed-into-it
  [ "$status" -eq 1 ]
  [[ "$output" == *"is there already"* ]]
  sleep 0.5
  run "$ZMX" history there
  [[ "$output" != *"typed-into-it"* ]]
}

@test "exec: what cannot be started makes no session" {
  touch "$BATS_TEST_TMPDIR/plain"
  for program in "$BATS_TEST_TMPDIR/none" "$BATS_TEST_TMPDIR/plain" "$BATS_TEST_TMPDIR" cat ""; do
    run "$ZMX" run never -d --exec "$program"
    [ "$status" -eq 1 ]
    [[ "$output" == *"error:"* ]]
  done
  cp /bin/cat "$BATS_TEST_TMPDIR/here"
  cd "$BATS_TEST_TMPDIR"
  run "$ZMX" run never -d --exec ./here
  [ "$status" -eq 1 ]
  [[ "$output" == *"full path"* ]]
  run "$ZMX" run never -d --exec
  [ "$status" -eq 1 ]
  run "$ZMX" run never --exec /bin/cat
  [ "$status" -eq 1 ]
  [ ! -e "$ZMX_DIR/never" ]
}

@test "exec: the program takes what is sent, and kill ends it" {
  "$ZMX" run talk -d --exec /bin/cat
  wait_for_session talk
  "$ZMX" send talk hello-there
  wait_for_output talk hello-there
  "$ZMX" kill talk
  gone talk
}

@test "run: a command that has --exec among its own words still goes to the shell" {
  "$ZMX" run plain -d echo own --exec word-$((1+1))
  wait_for_output plain "own --exec word-2"
}
