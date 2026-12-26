# Multi-call wrapper to run the Garmin Connect IQ SDK tools from nix.
#
# The SDK at $CIQ_SDK is patched to work with nix (see connectiq.nix), this
# sets up the environment of its tools and manages a simulator running in
# the background.
#
# Usage: ciq COMMAND [ARGS...], or via a symlink named like the COMMAND.
#
# Configuration via environment variables:
#   CIQ_USER_HOME  directory containing .Garmin/ (default: $HOME)
#   CIQ_LOG_DIR    where simulator logs are written (default: ~/.local/state/ciq)

LOG_DIR="${CIQ_LOG_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/ciq}"

die() {
  echo "ciq: $*" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage: ciq COMMAND [ARGS...]

Commands:
  sdk                  print the SDK directory
  connectiq            start the simulator in the background, if not running
  stop                 stop the simulator started by connectiq
  headless CMD...      run CMD with a virtual X display (also: ciq-headless)
  TOOL [ARGS...]       run an SDK tool, e.g. monkeyc, monkeydo or simulator

Environment: CIQ_USER_HOME, CIQ_LOG_DIR (see $0)
EOF
}

# Environment for running SDK tools
setup_env() {
  # Native tools look for .Garmin/ in $HOME, as does our 'java' wrapper
  export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
  export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
  export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
  export HOME="${CIQ_USER_HOME:-$HOME}"
  export PATH="$CIQ_JAVA_DIR:$PATH"
  export FONTCONFIG_FILE="$CIQ_FONTCONFIG_FILE"
  export GDK_PIXBUF_MODULE_FILE="$CIQ_GDK_PIXBUF_MODULE_FILE"
  export XDG_DATA_DIRS="$CIQ_XDG_DATA_DIRS${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
}

# The SDK tools expect to write into the SDK, e.g. monkeyc generates
# bin/default.jungle for the devices in use. Hence, they are run from a
# writable view of $CIQ_SDK in .Garmin/ with symlinks to it, except for
# monkeybrains.jar, which is copied as Java resolves its real location.
sdk_view() {
  local sdks view tmp f
  sdks="${CIQ_USER_HOME:-$HOME}/.Garmin/ConnectIQ/Sdks"
  view="$sdks/${CIQ_SDK##*/}"
  if [[ ! -d "$view" ]]; then
    mkdir -p "$sdks"
    # Views of previously used SDKs from nix
    find "$sdks" -mindepth 1 -maxdepth 1 -name '????????????????????????????????-connectiq-sdk-*' -exec rm -rf {} +
    tmp=$(mktemp -d "$sdks/.view.XXXXXX")
    for f in "$CIQ_SDK"/*; do
      [[ "${f##*/}" == bin ]] || ln -s "$f" "$tmp/"
    done
    mkdir "$tmp/bin"
    for f in "$CIQ_SDK"/bin/*; do
      if [[ "${f##*/}" == monkeybrains.jar ]]; then
        cp "$f" "$tmp/bin/"
      else
        ln -s "$f" "$tmp/bin/"
      fi
    done
    # Another ciq might have been faster
    mv -T "$tmp" "$view" 2>/dev/null || rm -rf "$tmp"
  fi
  echo "$view"
}

run_tool() {
  local tool=$1 view
  shift
  [[ -f "$CIQ_SDK/bin/$tool" && -x "$CIQ_SDK/bin/$tool" ]] || die "no such SDK tool: $tool"
  view=$(sdk_view)
  setup_env
  exec "$view/bin/$tool" "$@"
}

# Print the pid of a simulator running on this $DISPLAY
simulator_pid() {
  local exe pid
  while read -r exe; do
    pid=${exe#/proc/}
    pid=${pid%/exe}
    if tr '\0' '\n' <"/proc/$pid/environ" 2>/dev/null | grep -qxF "DISPLAY=${DISPLAY:-}"; then
      echo "$pid"
      return
    fi
  done < <(find /proc -mindepth 2 -maxdepth 2 -name exe -lname "$CIQ_SDK/bin/simulator" 2>/dev/null)
  return 1
}

# Whether a process has a listening TCP socket
listening() {
  local inodes table tables=()
  inodes=$(find "/proc/$1/fd" -lname 'socket:*' -printf '%l\n' 2>/dev/null |
    sed -n 's/^socket:\[\([0-9]*\)\]$/\1/p' | paste -sd '|')
  [[ -n "$inodes" ]] || return 1
  for table in /proc/net/tcp /proc/net/tcp6; do
    [[ -r "$table" ]] && tables+=("$table")
  done
  awk -v inodes="^($inodes)\$" '$4 == "0A" && $10 ~ inodes { found = 1 } END { exit !found }' "${tables[@]}"
}

# Start a simulator in the background, unless one is running on this
# $DISPLAY, and wait until it accepts connections from monkeydo.
start_simulator() {
  local display log pid
  if simulator_pid >/dev/null; then
    return
  fi
  [[ -n "${DISPLAY:-}" ]] || die "no DISPLAY to start the simulator on, use: ciq-headless COMMAND"
  # One log per display, e.g. simulator-0.log for :0
  display=${DISPLAY#:}
  log="$LOG_DIR/simulator-${display//[^[:alnum:].]/-}.log"
  mkdir -p "$LOG_DIR"
  echo "ciq: starting simulator on display $DISPLAY, logging to $log" >&2
  # New session to keep running when e.g. just gets interrupted
  setsid "$(readlink -f "${BASH_SOURCE[0]}")" simulator >"$log" 2>&1 </dev/null &
  pid=$!
  for _ in $(seq 300); do
    kill -0 "$pid" 2>/dev/null || die "simulator exited, see $log"
    if listening "$pid"; then
      return
    fi
    sleep 0.1
  done
  die "simulator not ready after 30 seconds, see $log"
}

# Stop the simulator running on this $DISPLAY, if any
stop_simulator() {
  local pid
  pid=$(simulator_pid) || return 0
  kill "$pid"
  for _ in $(seq 50); do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.1
  done
  kill -9 "$pid" 2>/dev/null || true
}

# Run a command with DISPLAY set to a virtual X server, stopping it and any
# simulator started on it afterwards.
headless() {
  [[ $# -gt 0 ]] || die "usage: ciq-headless COMMAND [ARGS...]"
  local dir xvfb status=0
  dir=$(mktemp -d)
  Xvfb -displayfd 3 -screen 0 1280x1024x24 -nolisten tcp 3>"$dir/display" >"$dir/xvfb.log" 2>&1 &
  xvfb=$!
  # shellcheck disable=SC2064 # expand now
  trap "kill $xvfb 2>/dev/null; rm -rf '$dir'" EXIT
  for _ in $(seq 100); do
    [[ -s "$dir/display" ]] && break
    kill -0 "$xvfb" 2>/dev/null || die "Xvfb failed: $(<"$dir/xvfb.log")"
    sleep 0.1
  done
  [[ -s "$dir/display" ]] || die "Xvfb did not start"
  DISPLAY=":$(<"$dir/display")"
  export DISPLAY
  "$@" || status=$?
  stop_simulator
  return "$status"
}

cmd=${0##*/}
if [[ "$cmd" == ciq ]]; then
  [[ $# -gt 0 ]] || {
    usage
    exit 1
  }
  cmd=$1
  shift
fi

case "$cmd" in
help | -h | --help) usage ;;
sdk) echo "$CIQ_SDK" ;;
connectiq) start_simulator ;;
stop) stop_simulator ;;
headless | ciq-headless) headless "$@" ;;
*) run_tool "$cmd" "$@" ;;
esac
