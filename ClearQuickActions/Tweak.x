#import <UIKit/UIKit.h>

// only inside the flashlight and camera buttons of the Lock Screen
%hook UIVisualEffectView
- (void)setBackgroundEffects:(NSArray *)effects {
	for (UIView *view = self.superview; view; view = view.superview)
		if ([view isKindOfClass:%c(UICoverSheetButton)] || [view isKindOfClass:%c(CSQuickActionsButton)]) return;
	%orig;
}
%end

// no white background while the flashlight is on
%hook UICoverSheetButton
- (void)setSelected:(BOOL)selected {
}
%end

%hook CSQuickActionsButton
- (void)setSelected:(BOOL)selected {
}

// iOS 26 and later draw glass, which is not a background effect we could drop
- (BOOL)usesGlassMaterial {
	return NO;
}

- (void)setUsesGlassMaterial:(BOOL)glass {
	%orig(NO);
}

// without the glass the glyph follows the light appearance and turns black
- (void)didMoveToWindow {
	%orig;
	((UIView *)self).overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
}
%end
