MANIFEST ?= manifest.xml
JUNGLE ?= monkey.jungle
RESOURCES ?= $(wildcard resources*/* nopersonality/*)
SOURCES ?= $(wildcard src/*.mc)
TESTS ?= $(wildcard test/*.mc)
KEY ?= signing-key.der
MONKEYC_OPTS ?= -O3pz

DEVICE ?= fenix847mm

.PHONY: build
build: build/authenticator_$(DEVICE).prg

# Run the app on the simulator, starting it if needed (see 'connectiq')
.PHONY: start
start: build/authenticator_$(DEVICE).prg
	connectiq
	monkeydo $< $(DEVICE)

# Run the unit tests on the simulator, failing if not all tests passed
.PHONY: test
test: build/authenticator_$(DEVICE)_test.prg
	connectiq
	monkeydo $< $(DEVICE) -t $(TEST_ARGS) | tee build/test_$(DEVICE).log
	grep -q '^PASSED' build/test_$(DEVICE).log

GIT_VERSION=$(shell git describe HEAD --always)
.PHONY: release
release: build/authenticator-$(GIT_VERSION).iq

%.prg: $(KEY) $(MANIFEST) $(JUNGLE) $(RESOURCES) $(SOURCES)
	monkeyc $(MONKEYC_OPTS) -o $@ -w -y $(KEY) -f $(CURDIR)/$(JUNGLE) -d $(DEVICE)

%_test.prg: $(KEY) $(MANIFEST) $(JUNGLE) $(RESOURCES) $(SOURCES) $(TESTS)
	monkeyc $(MONKEYC_OPTS) -o $@ -w -y $(KEY) -f $(CURDIR)/$(JUNGLE) --unit-test -d $(DEVICE)

%_release.prg: $(KEY) $(MANIFEST) $(JUNGLE) $(RESOURCES) $(SOURCES)
	monkeyc $(MONKEYC_OPTS) -o $@ -w -r -y $(KEY) -f $(CURDIR)/$(JUNGLE) -d $(DEVICE)

%.iq: $(KEY) $(MANIFEST) $(JUNGLE) $(RESOURCES) $(SOURCES)
	monkeyc $(MONKEYC_OPTS) -o $@ -e -w -r -y $(KEY) -f $(CURDIR)/$(JUNGLE)

.PHONY: clean
clean:
	rm -rf build/
