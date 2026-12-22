TARGET := iphone:clang:latest:7.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := DarwinismImport

DarwinismImport_FILES := Tweak.m
DarwinismImport_FRAMEWORKS := Foundation UIKit MediaPlayer AVFoundation
DarwinismImport_CFLAGS := -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/tweak.mk
