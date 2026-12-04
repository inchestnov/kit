.PHONY: build test install

build:
	/usr/bin/xcrun swift build -c release

test:
	/usr/bin/xcrun swift test

install:
	/bin/bash scripts/install.sh
