#import <UIKit/UIKit.h>

// Tab Tin nhắn: nút kính lúp bên trái thanh điều hướng
%hook InboxViewController

// Hàm đổi icon kính lúp sang đỏ (item = YES) hoặc về bình thường (NO)
- (void)highlightSearchItem:(BOOL)item animation:(BOOL)animation {
    %orig(NO, animation);
}

// Cờ "đang hiện kính lúp đỏ"
- (void)setIsShowingRedSearchIcon:(BOOL)value {
    %orig(NO);
}

%end
