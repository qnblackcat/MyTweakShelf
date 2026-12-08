TARGET = iphone:clang:17.5:17.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = Preferences

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ChargingOptLink

ChargingOptLink_FILES = Tweak.x
ChargingOptLink_FRAMEWORKS = UIKit
ChargingOptLink_PRIVATE_FRAMEWORKS = Preferences
ChargingOptLink_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
