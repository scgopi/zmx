#!/usr/bin/env bats
# A second `zmx run` in a session whose task has ended must not inherit the
# first one's exit marker, which is still in the tail carried between PTY reads.

load test_helper

wait_for_exit_code() {
  local name="$1" code="$2" i=0
  while (( i < 100 )); do
    if "$ZMX" list 2>/dev/null | grep "name=$name" | grep -q "exit_code=$code"; then
      return 0
    fi
    sleep 0.1
    (( i++ )) || true
  done
  "$ZMX" list >&2
  return 1
}

@test "a task run in an ended session reports its own state" {
  "$ZMX" run reuse -d sh -c 'exit 1'
  wait_for_exit_code reuse 1

  "$ZMX" run reuse -d sh -c 'sleep 3; exit 7'
  sleep 1
  run "$ZMX" list
  echo "$output" | grep -qF "name=reuse"
  [ -z "$(echo "$output" | grep -F "ended=")" ]

  wait_for_exit_code reuse 7
}
