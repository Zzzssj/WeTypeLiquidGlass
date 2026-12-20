DYLIB_NAME = WeTypeLiquidGlass.dylib
BUILD_DIR  = build
OUT_DYLIB  = $(BUILD_DIR)/$(DYLIB_NAME)

SRCS = \
	src/WTLGConfig.m \
	src/WTLGKeyboardClassifier.m \
	src/WTLGReturnIcons.m \
	src/WTLGSettingsPanel.m \
	src/WTLGStyler.m \
	src/WTLGInspector.m \
	src/WTLGAppGroupFix.m \
	src/WTLGHooks.m

CC = xcrun -sdk iphoneos clang
CFLAGS = \
	-arch arm64 \
	-mios-version-min=15.0 \
	-fobjc-arc \
	-fapplication-extension \
	-dynamiclib \
	-O2 \
	-Wall \
	-Wno-deprecated-declarations \
	-install_name @rpath/$(DYLIB_NAME)

FRAMEWORKS = -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics

.PHONY: all clean verify

all: $(OUT_DYLIB)

$(OUT_DYLIB): $(SRCS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(FRAMEWORKS) $(SRCS) -o $(OUT_DYLIB)
	codesign --force --sign - $(OUT_DYLIB)
	@echo "==> Built: $(OUT_DYLIB)"
	@otool -L $(OUT_DYLIB)

verify: $(OUT_DYLIB)
	@file $(OUT_DYLIB)
	@otool -L $(OUT_DYLIB)

clean:
	rm -rf $(BUILD_DIR)
