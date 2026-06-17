# Hermes Touch — Minimal iOS Automation Tweak
# Build: make package

ARCHS = arm64
TARGET = iphone:clang:15.0:8.0

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HermesTouch

HermesTouch_FILES = Tweak.xm HIDInjector.m HTTPServer.m
HermesTouch_FRAMEWORKS = UIKit IOKit CoreGraphics
HermesTouch_PRIVATE_FRAMEWORKS = BackBoardServices
HermesTouch_CFLAGS = -fobjc-arc
HermesTouch_LDFLAGS = -lsubstrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
