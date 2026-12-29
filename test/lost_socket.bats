#!/usr/bin/env bats
# A living session whose socket is gone must never get a second one beside it.

load test_helper

daemon_of() { "$ZMX" ls | sed -n "s/.*name=$1	pid=\([0-9]*\).*/\1/p"; }

@test "no second session beside a living one that lost its socket" {
  "$ZMX" run lost -d sleep 300
  wait_for_session lost
  shell_pid="$(daemon_of lost)"
  rm "$ZMX_DIR/lost"

  run "$ZMX" run lost -d sleep 300
  [ "$status" -ne 0 ]
  [ ! -e "$ZMX_DIR/lost" ]

  # Ended for real, it leaves nothing that blocks the next one.
  daemon_pid="$(ps -o ppid= -p "$shell_pid" | tr -d ' ')"
  kill -KILL "$daemon_pid" "$shell_pid"
  run "$ZMX" run lost -d echo again
  [ "$status" -eq 0 ]
  "$ZMX" kill lost
}

@test "a living socket without a lock is neither deleted nor replaced" {
  # A session made before there were locks, at a moment when it refuses.
  python3 - "$ZMX_DIR/old" <<'PY' &
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.bind(sys.argv[1])
time.sleep(30)
PY
  holder=$!
  for _ in $(seq 100); do [ -S "$ZMX_DIR/old" ] && break; sleep 0.1; done
  inode="$(ls -i "$ZMX_DIR/old")"

  run "$ZMX" ls
  [[ "$output" == *"err=Unresponsive"* ]]
  run "$ZMX" kill old
  run "$ZMX" run old -d sleep 300
  [ "$status" -ne 0 ]
  [ "$(ls -i "$ZMX_DIR/old")" = "$inode" ]

  kill -KILL "$holder"
  wait "$holder" || true
  run "$ZMX" run old -d echo again
  [ "$status" -eq 0 ]
  "$ZMX" kill old
}

@test "the shell in a session does not hold its lock" {
  "$ZMX" run mine -d sleep 300
  wait_for_session mine
  shell_pid="$(daemon_of mine)"
  daemon_pid="$(ps -o ppid= -p "$shell_pid" | tr -d ' ')"
  lsof -p "$daemon_pid" | grep -q "locks/mine"
  ! lsof -p "$shell_pid" | grep -q "locks/mine"
  "$ZMX" kill mine
}
