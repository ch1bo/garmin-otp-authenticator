#!/usr/bin/env bash
# Run unit tests and start the app for manual testing on a few interesting
# devices. Set TEST_ONLY=1 to only run the unit tests (as on CI).
set -e

# A few interesting devices to test
DEVICES=(
  fenix847mm # ciq 5.0, amoled, touch, buttons, round
  fenix7xpro # bigger, mip, solar
  fenix6spro # ciq 3.4, smaller, mip, buttons only
  vivoactive4 # ciq 3.3, touch, less buttons
  vivoactive3 # ciq 3.1, no glance view
  venu3 # touch, less buttons
  venusq2m # rectangular
  instinct2 # octagon, sub-display
)

for d in ${DEVICES[@]}; do
  make test DEVICE=${d}
  if [ "${TEST_ONLY:-0}" != 1 ]; then
    make start DEVICE=${d}
  fi
done
