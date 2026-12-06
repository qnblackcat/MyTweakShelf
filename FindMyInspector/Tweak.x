// FindMyInspector 0.1.3: runs inside the Find My app (com.apple.findmy).
//
// Release build : only ViewModelFix.m (restores Play Sound / Notifications on the AirPods
//                 card when the set is mismatched). No logging.
// Debug build   : FMI_DEBUG=1 also compiles Log.m, DebugNetwork.x and DebugBeacon.m.

#import <Foundation/Foundation.h>
#import "Log.h"
#import "ViewModelFix.h"
#ifdef FMI_DEBUG
#import "DebugNetwork.h"
#import "DebugBeacon.h"
#endif

%ctor {
    @autoreleasepool {
        FMILogInit();
        FMILog(@"FindMyInspector 0.1.3 loaded");
        FMIInstallViewModelFix();
#ifdef FMI_DEBUG
        FMIInstallNetworkHooks();
        FMIStartBeaconDump();
#endif
    }
}
