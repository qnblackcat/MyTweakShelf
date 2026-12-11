// TripleCall: triple-press power button -> FaceTime Audio to a hard-coded number.
// No private headers needed: everything private is reached via runtime lookups
// and the minimal declarations below.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <AudioToolbox/AudioToolbox.h>


// #define CALL_HANDLE  @"+84941923505"
#define CALL_HANDLE  @"+84941923505"
#define CALL_URL     @"facetime-audio://+84941923505"
#define DEBOUNCE_SEC 2.0

// ---- minimal declarations (instead of full headers) ----
@interface SBLockHardwareButtonActions : NSObject
- (void)performTriplePressActions;
@end

@interface TUDialRequest : NSObject
- (instancetype)initWithURL:(NSURL *)url;
@end

@interface TUCallCenter : NSObject
+ (instancetype)sharedInstance;
- (id)dialWithRequest:(TUDialRequest *)request;
- (id)routeController;
@end

@interface TURouteController : NSObject
- (id)speakerRoute;
- (void)pickRoute:(id)route;
@end

@interface TURoute : NSObject
- (BOOL)isCurrentlyPicked;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isUILocked;
- (void)unlockUIFromSource:(int)source withOptions:(id)options;
- (void)_finishUIUnlockFromSource:(int)source withOptions:(id)options;
@end

@interface SBLockStateAggregator : NSObject
+ (instancetype)sharedInstance;
- (unsigned long long)lockState;
@end

// Ask SpringBoard to leave the lock screen. Device is already authenticated
// (PassBy / no passcode), so only the UI needs dismissing.
// stage 0: normal unlock request; stage 1: force-finish the UI unlock.
static void TCUnlockUI(int stage) {
    SBLockScreenManager *lsm = [NSClassFromString(@"SBLockScreenManager") sharedInstance];
    SEL sel = stage == 0 ? @selector(unlockUIFromSource:withOptions:)
                         : @selector(_finishUIUnlockFromSource:withOptions:);
    NSLog(@"[TripleCall] unlock stage %d (%@ exists=%d) lockState=0x%llx", stage,
          NSStringFromSelector(sel), [lsm respondsToSelector:sel],
          [[NSClassFromString(@"SBLockStateAggregator") sharedInstance] lockState]);
    if (![lsm respondsToSelector:sel]) return;
    if (stage == 0) [lsm unlockUIFromSource:0 withOptions:nil];
    else            [lsm _finishUIUnlockFromSource:0 withOptions:nil];
}

// ---- feedback ----
// Two pulses in a single call: a 2nd kSystemSoundID_Vibrate fired while the first is still
// running is dropped, so use the (private) pattern API, falling back to one plain buzz.
typedef void (*TCVibeFn)(SystemSoundID, id, NSDictionary *);
static void TCDoubleVibrate(void) {
    static TCVibeFn fn;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fn = (TCVibeFn)dlsym(RTLD_DEFAULT, "AudioServicesPlaySystemSoundWithVibration"); });
    if (fn) {
        fn(kSystemSoundID_Vibrate, nil, @{ @"VibePattern": @[@YES, @300, @NO, @120, @YES, @300],
                                           @"Intensity": @1.0 });
    } else {
        NSLog(@"[TripleCall] vibration pattern API missing, single buzz");
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    }
}

// ---- call logic ----
// TUCallCenter asserts it is used on the main queue (dispatch_assert_queue), so never
// touch it from another queue: that crashes SpringBoard into safe mode.
static dispatch_queue_t TCDialQueue(void) {
    return dispatch_get_main_queue();
}

// After dialing, keep forcing the speaker route for ~12s (route only exists once the call
// is set up, and it may reset when the call connects). Stops re-picking once speaker is active.
static void TCForceSpeaker(int tries) {
    if (tries <= 0) return;
    id cc = [NSClassFromString(@"TUCallCenter") sharedInstance];
    id rc = [cc respondsToSelector:@selector(routeController)] ? [cc routeController] : nil;
    id speaker = [rc respondsToSelector:@selector(speakerRoute)] ? [rc speakerRoute] : nil;
    if (speaker) {
        // TURoute's property is isCurrentlyPicked (there is no isPicked).
        BOOL picked = [speaker isCurrentlyPicked];
        if (tries == 24) NSLog(@"[TripleCall] speaker route isCurrentlyPicked=%d", picked);
        if (!picked && [rc respondsToSelector:@selector(pickRoute:)]) {
            [rc pickRoute:speaker];
            NSLog(@"[TripleCall] picked speaker route");
        }
    } else {
        NSLog(@"[TripleCall] no speaker route yet (rc=%@)", rc);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   TCDialQueue(), ^{ TCForceSpeaker(tries - 1); });
}

static CFAbsoluteTime TCT0;   // time the triple-press hook fired

static void TCDial(void) {
    NSLog(@"[TripleCall] +%.0fms dial start", (CFAbsoluteTimeGetCurrent() - TCT0) * 1000);
    NSURL *url = [NSURL URLWithString:CALL_URL];

    // Preferred: dial directly through TelephonyUtilities (no confirmation prompt).
    Class reqCls = NSClassFromString(@"TUDialRequest");
    Class ccCls  = NSClassFromString(@"TUCallCenter");
    if (reqCls && ccCls) {
        TUDialRequest *req = [[reqCls alloc] initWithURL:url];
        TUCallCenter *cc = [ccCls sharedInstance];
        if (req && [cc respondsToSelector:@selector(dialWithRequest:)]) {
            [cc dialWithRequest:req];
            NSLog(@"[TripleCall] +%.0fms dialWithRequest returned", (CFAbsoluteTimeGetCurrent() - TCT0) * 1000);
            TCForceSpeaker(24);
            return;
        }
    }

    // Fallback: open the URL (may show a confirmation sheet).
    Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
    BOOL ok = [[wsCls defaultWorkspace] openSensitiveURL:url withOptions:nil];
    NSLog(@"[TripleCall] fallback openSensitiveURL -> %d", ok);
}

// Wait (up to ~2s) for the lock screen to be gone, then dial after the
// unlock animation settles. Dials anyway on timeout so the call never gets lost.
static void TCDialWhenUnlocked(int tries) {
    SBLockScreenManager *lsm = [NSClassFromString(@"SBLockScreenManager") sharedInstance];
    if (![lsm respondsToSelector:@selector(isUILocked)] || ![lsm isUILocked] || tries <= 0) {
        NSLog(@"[TripleCall] unlocked=%d (tries left %d), dialing", ![lsm isUILocked], tries);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                       TCDialQueue(), ^{ TCDial(); });
        return;
    }
    if (tries == 14) TCUnlockUI(1);   // still locked after ~0.6s: force it
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ TCDialWhenUnlocked(tries - 1); });
}

static void TCStartCall(void) {
    static NSDate *last;
    if (last && -[last timeIntervalSinceNow] < DEBOUNCE_SEC) return;
    last = [NSDate date];
    TCT0 = CFAbsoluteTimeGetCurrent();
    NSLog(@"[TripleCall] triple press hook fired");
    TCDoubleVibrate();

    void (^work)(void) = ^{
        SBLockScreenManager *lsm = [NSClassFromString(@"SBLockScreenManager") sharedInstance];
        if ([lsm respondsToSelector:@selector(isUILocked)] && [lsm isUILocked]) {
            // On the lock screen: go to Home Screen first, then dial.
            TCUnlockUI(0);
            TCDialWhenUnlocked(20);
        } else {
            dispatch_async(TCDialQueue(), ^{ TCDial(); });
        }
    };
    if ([NSThread isMainThread]) work();   // no extra runloop hop
    else dispatch_async(dispatch_get_main_queue(), work);
}

// ---- power button hook ----
%hook SBLockHardwareButtonActions
- (void)performTriplePressActions {
    // Replaces the default (Accessibility Shortcut) on purpose.
    TCStartCall();
}
%end

%ctor {
    dlopen("/System/Library/PrivateFrameworks/TelephonyUtilities.framework/TelephonyUtilities", RTLD_NOW);


    // Help verify hook points on this iOS version: log every *riple* selector.
    for (NSString *name in @[@"SBLockHardwareButtonActions", @"SBLockHardwareButton", @"SBLockScreenManager", @"TUCallCenter", @"TURouteController", @"TUDialRequest"]) {
        Class c = NSClassFromString(name);
        if (!c) { NSLog(@"[TripleCall] class %@ NOT FOUND", name); continue; }
        BOOL isLSM = [name isEqualToString:@"SBLockScreenManager"];
        BOOL isTU = [name hasPrefix:@"TU"];
        unsigned n = 0;
        Method *ms = class_copyMethodList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            NSString *s = NSStringFromSelector(method_getName(ms[i]));
            if ([s rangeOfString:(isLSM ? @"unlock" : isTU ? @"peaker" : @"riple") options:NSCaseInsensitiveSearch].location != NSNotFound)
                NSLog(@"[TripleCall] %@ -%@", name, s);
        }
        free(ms);
    }
}
