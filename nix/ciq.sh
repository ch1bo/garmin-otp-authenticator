# Multi-call wrapper to run the Garmin Connect IQ SDK tools from nix.
#
# The SDK is built for Ubuntu: its scripts need /usr/bin/env and its native
# executables (simulator, shell, monkeymotion) need an FHS dynamic loader and
# libraries which are not in nixpkgs anymore (webkit2gtk-4.0, libsoup-2.4).
# Hence, tools are run from a "prepared" copy of the SDK's bin/ directory with
# patched executables, which is created on first use for each SDK version.
#
# Usage: ciq COMMAND [ARGS...], or via a symlink named like the COMMAND.
#
# Configuration via environment variables:
#   CIQ_USER_HOME  directory containing .Garmin/ (default: $HOME)
#   CIQ_SDK        SDK directory to use (default: current SDK as configured in
#                  .Garmin/ConnectIQ/current-sdk.cfg, or the newest installed)
#   CIQ_CACHE_DIR  where prepared SDKs are kept (default: ~/.cache/ciq-nix)

# Embedded copies of FreeType, libpng and libjpeg exported by the simulator.
EMBEDDED_PREFIXES=(FT_ TT_ png_ jpeg_ jinit_ jcopy_ jzero_ jround_ jdiv_)
# Functions of webkit2gtk-4.0, javascriptcoregtk-4.0 and libsoup-2.4, which
# get stubbed. Only used for OAuth and web requests in the simulator.
STUBBED_PREFIXES=(webkit_ jsc_ JS soup_)
STUBBED_LIBRARIES=(libwebkit2gtk-4.0.so.37 libjavascriptcoregtk-4.0.so.18 libsoup-2.4.so.1)

CACHE_DIR="${CIQ_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/ciq-nix}"
RUN_DIR="$CACHE_DIR/run"

die() {
  echo "ciq: $*" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage: ciq COMMAND [ARGS...]

Commands:
  sdk                  print the SDK directory in use
  prepare              prepare the SDK for use with nix (done automatically)
  connectiq            start the simulator in the background, if not running
  simulator            run the simulator in the foreground
  headless CMD...      run CMD with a virtual X display (also: ciq-headless)
  TOOL [ARGS...]       run any other SDK tool, e.g. monkeyc or monkeydo

Environment: CIQ_USER_HOME, CIQ_SDK, CIQ_CACHE_DIR (see $0)
EOF
}

garmin_dir() {
  echo "${CIQ_USER_HOME:-$HOME}/.Garmin/ConnectIQ"
}

sdk_dir() {
  if [[ -n "${CIQ_SDK:-}" ]]; then
    echo "${CIQ_SDK%/}"
    return
  fi
  local dir current newest
  dir=$(garmin_dir)
  if [[ -f "$dir/current-sdk.cfg" ]]; then
    current=$(<"$dir/current-sdk.cfg")
    current=${current%/}
    # Might have been configured on another machine or in a container
    if [[ -d "$current" ]]; then
      echo "$current"
      return
    elif [[ -d "$dir/Sdks/${current##*/}" ]]; then
      echo "$dir/Sdks/${current##*/}"
      return
    fi
  fi
  newest=$(find "$dir/Sdks" -mindepth 1 -maxdepth 1 -type d -name 'connectiq-sdk-*' 2>/dev/null | sort -V | tail -n 1)
  [[ -n "$newest" ]] || die "no SDK found in $dir/Sdks, download one using: connect-iq-sdk-manager sdk set <version>"
  echo "$newest"
}

is_elf() {
  local magic=""
  [[ -f "$1" ]] || return 1
  LC_ALL=C read -r -n 4 magic <"$1" || true
  [[ "$magic" == $'\x7fELF' ]]
}

# Create (if needed) and print a directory mirroring the SDK, where native
# executables use nix-provided libraries and stubs for unavailable ones.
prepare() {
  local sdk prepared stamp tmp file name soname
  sdk=$(sdk_dir)
  [[ -d "$sdk/bin" ]] || die "not an SDK directory: $sdk"
  prepared="$CACHE_DIR/${sdk##*/}"
  # Re-prepare whenever the SDK location or the nix environment changes
  stamp="$sdk $CIQ_INTERPRETER $CIQ_LIBRARY_PATH"
  if [[ -f "$prepared/.stamp" && "$(<"$prepared/.stamp")" == "$stamp" ]]; then
    echo "$prepared"
    return
  fi

  echo "ciq: preparing $sdk in $prepared" >&2
  mkdir -p "$CACHE_DIR"
  tmp=$(mktemp -d "$CACHE_DIR/.prepare.XXXXXX")
  mkdir "$tmp/bin" "$tmp/lib"
  if [[ -e "$sdk/share" ]]; then
    ln -s "$sdk/share" "$tmp/share"
  fi
  for file in "$sdk"/bin/*; do
    name=${file##*/}
    if is_elf "$file"; then
      cp "$file" "$tmp/bin/$name"
      chmod u+wx "$tmp/bin/$name"
      ciq-elfpatch hide "$tmp/bin/$name" "${EMBEDDED_PREFIXES[@]}" 2>/dev/null
      patchelf \
        --set-interpreter "$CIQ_INTERPRETER" \
        --set-rpath "$prepared/lib:$CIQ_LIBRARY_PATH" \
        "$tmp/bin/$name"
      ciq-elfpatch undefined "$tmp/bin/$name" "${STUBBED_PREFIXES[@]}" >>"$tmp/stubbed-symbols"
    else
      # Scripts locate their jars etc. relative to themselves
      ln -s "$file" "$tmp/bin/$name"
    fi
  done

  {
    cat <<'EOF'
#include <stdio.h>
#define STUB(f) void *f(void) { fprintf(stderr, "ciq: called stub " #f "\n"); return 0; }
EOF
    sort -u "$tmp/stubbed-symbols" | sed 's/.*/STUB(&)/'
  } >"$tmp/stubs.c"
  for soname in "${STUBBED_LIBRARIES[@]}"; do
    cc -shared -fPIC -o "$tmp/lib/$soname" -Wl,-soname,"$soname" "$tmp/stubs.c"
  done

  echo "$stamp" >"$tmp/.stamp"
  rm -rf "$prepared"
  mv -T "$tmp" "$prepared"
  echo "$prepared"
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

run_tool() {
  local tool=$1 prepared
  shift
  prepared=$(prepare)
  [[ -e "$prepared/bin/$tool" ]] || die "no such SDK tool: $tool"
  setup_env
  if is_elf "$prepared/bin/$tool"; then
    exec "$prepared/bin/$tool" "$@"
  else
    exec "$BASH" "$prepared/bin/$tool" "$@"
  fi
}

simulator_pidfile() {
  echo "$RUN_DIR/simulator${DISPLAY:-}.pid"
}

# Print the pid of the simulator started on this $DISPLAY, if still running
simulator_pid() {
  local pidfile pid
  pidfile=$(simulator_pidfile)
  [[ -f "$pidfile" ]] || return 1
  pid=$(<"$pidfile")
  [[ "$(readlink "/proc/$pid/exe" 2>/dev/null)" == */bin/simulator ]] || return 1
  echo "$pid"
}

run_simulator() {
  mkdir -p "$RUN_DIR"
  # Same pid after exec
  echo $$ >"$(simulator_pidfile)"
  run_tool simulator "$@"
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
  local log pid
  if simulator_pid >/dev/null; then
    return
  fi
  [[ -n "${DISPLAY:-}" ]] || die "no DISPLAY to start the simulator on, use: ciq-headless COMMAND"
  prepare >/dev/null
  mkdir -p "$RUN_DIR"
  log="$RUN_DIR/simulator${DISPLAY:-}.log"
  echo "ciq: starting simulator on display ${DISPLAY:-<none>}, logging to $log" >&2
  # New session to keep running when e.g. make gets interrupted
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

stop_simulator() {
  local pid
  if pid=$(simulator_pid); then
    kill "$pid"
  fi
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
sdk) sdk_dir ;;
prepare) prepare ;;
connectiq) start_simulator ;;
simulator) run_simulator "$@" ;;
headless | ciq-headless) headless "$@" ;;
*) run_tool "$cmd" "$@" ;;
esac
