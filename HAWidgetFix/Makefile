TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = HomeAssistant-Extensions-Widgets

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HAWidgetFix

HAWidgetFix_FILES = Tweak.x
HAWidgetFix_CFLAGS = -fobjc-arc

# HAWF_DEBUG=1 (or build.sh debug) logs to tmp/HAWidgetFix.log in the widget's data container
ifeq ($(HAWF_DEBUG),1)
HAWidgetFix_CFLAGS += -DHAWF_DEBUG=1
endif

include $(THEOS_MAKE_PATH)/tweak.mk
