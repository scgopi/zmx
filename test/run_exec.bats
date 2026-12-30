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

# Without the watch this and the next are red on Linux only: macOS takes the terminal away with the program.
@test "exec: the session ends with the program although its child holds the terminal" {
  "$ZMX" run kid -d --exec /bin/sh -c "(trap '' HUP; sleep 20) & sleep 1"
  wait_for_session kid
  gone kid
}

@test "exec: a program that is over at once leaves no session" {
  for n in 1 2 3 4 5; do
    "$ZMX" run "quick$n" -d --exec /bin/sh -c "trap '' HUP; sleep 20 &"
    gone "quick$n"
  done
}

@test "exec: a child that ends does not end the session" {
  "$ZMX" run parent -d --exec /bin/sh -c '/bin/sleep 0.2; echo after-$((40+2)); sleep 30'
  wait_for_output parent after-42
  sleep 0.5
  "$ZMX" ls --short | grep -qx parent
}

@test "exec: a program that is only paused keeps its session" {
  "$ZMX" run paused -d --exec /bin/sh -c 'echo $$ > "$0"; kill -STOP $$; echo on-$((40+2)); sleep 30' "$BATS_TEST_TMPDIR/pid"
  wait_for_session paused
  sleep 0.5
  "$ZMX" ls --short | grep -qx paused
  kill -CONT "$(cat "$BATS_TEST_TMPDIR/pid")"
  wait_for_output paused on-42
}

@test "exec: the first attach shows what was printed before it" {
  "$ZMX" run seen -d --exec /bin/sh -c 'echo before-$((40+2)); sleep 30'
  wait_for_output seen before-42
  TERM=xterm-256color python3 -c 'import pty, sys; pty.spawn(sys.argv[1:])' "$ZMX" attach seen \
    < /dev/null > "$BATS_TEST_TMPDIR/screen" 2>/dev/null 3>&- &
  viewer=$!
  for _ in $(seq 50); do grep -q before-42 "$BATS_TEST_TMPDIR/screen" && break; sleep 0.1; done
  kill "$viewer"
  grep -q before-42 "$BATS_TEST_TMPDIR/screen"
}

# GraphCode looks for these words in the program file to know that it can use the option.
@test "exec: the help names the option in the words others look for" {
  run "$ZMX" help
  [[ "$output" == *"-d --exec <path>"* ]]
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
