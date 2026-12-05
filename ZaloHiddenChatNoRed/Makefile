TARGET = iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = Zalo

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ZaloHiddenChatNoRed
ZaloHiddenChatNoRed_FILES = Tweak.x
ZaloHiddenChatNoRed_CFLAGS = -fobjc-arc

include $(THEOS)/makefiles/tweak.mk
