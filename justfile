# Build, run and test the app using the Connect IQ SDK tools of the nix dev
# shell, see README.md

# Device to build for, run and test on, as named in manifest.xml
device := env("DEVICE", "fenix847mm")

# Special or representative devices to test on, see README.md
test_devices := "fenix847mm fenix7xpro fenix6spro vivoactive4 vivoactive3 venu3 venusq2m instinct2"

# Developer key to sign builds with
key := "signing-key.der"

monkeyc := "monkeyc -O3pz -w -y " + key + " -f monkey.jungle"

# Welcome banner, also shown when entering the dev shell
[private]
[script("bash")]
default:
    echo "Connect IQ SDK $(<"$(ciq sdk)/bin/version.txt"), device {{ device }} (change with DEVICE=<id>)"
    if [[ ! -d ${CIQ_USER_HOME:-$HOME}/.Garmin/ConnectIQ/Devices/{{ device }} ]]; then
      echo "Device {{ device }} not downloaded yet, set up with: just setup"
    fi
    {{ just_executable() }} --list --unsorted
    echo "Without a display, e.g. via SSH: ciq-headless just test"

# Run the app on the simulator
start device=device: (build device)
    connectiq
    monkeydo build/authenticator_{{ device }}.prg {{ device }}

# Run all or one unit test on the simulator
[script("bash")]
test device=device name="":
    set -euo pipefail
    {{ monkeyc }} --unit-test -d {{ device }} -o build/authenticator_{{ device }}_test.prg
    log=build/test_{{ device }}.log
    # The simulator sometimes hangs loading an app, so retry with a new one
    for attempt in 1 2 3; do
      connectiq
      timeout 90 monkeydo build/authenticator_{{ device }}_test.prg {{ device }} -t {{ name }} | tee "$log" || true
      if grep -q '^PASSED' "$log"; then exit 0; fi
      if grep -q '^FAILED' "$log"; then exit 1; fi
      echo "Tests did not finish (attempt $attempt), restarting the simulator" >&2
      ciq stop
    done
    exit 1

# Build the app, passing args to monkeyc
build device=device *args:
    {{ monkeyc }} -d {{ device }} -o build/authenticator_{{ device }}.prg {{ args }}

# Run the unit tests on all test devices
test-all *devices=test_devices:
    for d in {{ devices }}; do {{ just_executable() }} test "$d" || exit; done

# Run the app on each test device, exit it to continue
start-all *devices=test_devices:
    for d in {{ devices }}; do {{ just_executable() }} start "$d" || exit; done

# Build an .iq for all devices, to upload to the store
release:
    {{ monkeyc }} -e -r -o build/authenticator-$(git describe HEAD --always).iq

# Accept SDK license, log in and download devices
setup: && devices
    connect-iq-sdk-manager agreement accept
    connect-iq-sdk-manager login

# Download the devices in manifest.xml
devices:
    connect-iq-sdk-manager device download --manifest manifest.xml --include-fonts

# Remove build outputs
clean:
    rm -rf build
