# Hermed — iOS HID daemon with HTTP REST API
# Runs as root LaunchDaemon or via DYLD_INSERT_LIBRARIES into SpringBoard

SDK ?= /tmp/sdks-master/iPhoneOS15.6.sdk
TARGET = arm64-apple-ios15.0

all: hermed

hermed: hermed.c
	clang \
		-target $(TARGET) \
		-isysroot $(SDK) \
		-fuse-ld=lld \
		-o $@ \
		$< \
		-framework CoreFoundation
	ldid -Shermed_ent.xml $@

clean:
	rm -f hermed

.PHONY: all clean
