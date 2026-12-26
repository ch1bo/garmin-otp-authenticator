# Build, run and test the app using the Connect IQ SDK tools of the nix dev
# shell, see README.md

# Device to build for, run and test on, as named in manifest.xml
device := env("DEVICE", "fenix847mm")

# Special or representative devices to test on, see README.md
test_devices := "fenix847mm fenix7xpro fenix6spro vivoactive4 vivoactive3 venu3 venusq2m instinct2"

# Connect IQ SDK to set up, also used on CI
sdk_version := "8.2.3"

# Developer key to sign builds with
key := "signing-key.der"

monkeyc := "monkeyc -O3pz -w -y " + key + " -f monkey.jungle"

# Welcome banner, also shown when entering the dev shell
[private]
[script("bash")]
default:
    if sdk=$(ciq sdk 2>/dev/null); then
      [[ ${sdk##*/} =~ ^connectiq-sdk-[a-z]+-([0-9.]+)- ]] && sdk=${BASH_REMATCH[1]}
      [[ $sdk == "{{ sdk_version }}" ]] || sdk="$sdk (CI uses {{ sdk_version }})"
      echo "Connect IQ SDK $sdk, device {{ device }} (change with DEVICE=<id>)"
    else
      echo "No Connect IQ SDK found, set up with: just setup"
    fi
    {{ just_executable() }} --list --unsorted
    echo "Without a display, e.g. via SSH: ciq-headless just test"

# Run the app on the simulator
start device=device: (build device)
    connectiq
    monkeydo build/authenticator_{{ device }}.prg {{ device }}

# Run all or one unit test on the simulator
test device=device name="":
    {{ monkeyc }} --unit-test -d {{ device }} -o build/authenticator_{{ device }}_test.prg
    connectiq
    monkeydo build/authenticator_{{ device }}_test.prg {{ device }} -t {{ name }} | tee build/test_{{ device }}.log
    grep -q '^PASSED' build/test_{{ device }}.log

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

# Accept SDK license, log in, download SDK and devices
setup version=sdk_version: && devices
    connect-iq-sdk-manager agreement accept
    connect-iq-sdk-manager login
    connect-iq-sdk-manager sdk set {{ version }}

# Download the devices in manifest.xml
devices:
    connect-iq-sdk-manager device download --manifest manifest.xml --include-fonts

# Remove build outputs
clean:
    rm -rf build
