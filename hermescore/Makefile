# HermesCore — Standalone iOS HID injection dylib
# No MobileSubstrate required, no private headers needed
# Uses dlopen/dlsym for runtime symbol resolution

SDK ?= /tmp/sdks-master/iPhoneOS15.6.sdk
TARGET = arm64-apple-ios15.0

all: hermescore.dylib

hermescore.dylib: hermescore.c
	clang \
		-target $(TARGET) \
		-isysroot $(SDK) \
		-fuse-ld=lld \
		-dynamiclib \
		-o $@ \
		$< \
		-framework CoreFoundation
	ldid -S $@

clean:
	rm -f hermescore.dylib

.PHONY: all clean
