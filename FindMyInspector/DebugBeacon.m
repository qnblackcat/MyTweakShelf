// Debug only (compiled when FMI_DEBUG=1). Read-only.
//
// Block signatures (from the extended type strings in SPOwner 17.1.1):
//   allBeaconsWithCompletion:          ^(NSSet *) or ^(NSSet *, NSError *)
//   beaconGroupsForUUIDs:completion:   ^(NSSet *, NSError *)
// Only the first argument is used, which is safe for both forms.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import "DebugBeacon.h"
#import "Log.h"

@interface SPOwnerSession : NSObject
- (void)allBeaconsWithCompletion:(void (^)(id beacons))completion;
- (void)beaconGroupsForUUIDs:(NSSet *)uuids completion:(void (^)(id groups))completion;
- (void)beaconForUUID:(NSUUID *)uuid completion:(void (^)(id beacon))completion;
- (void)beaconGroupForIdentifier:(NSUUID *)uuid completion:(void (^)(id group))completion;
- (void)unknownBeaconsForUUIDs:(NSSet *)uuids completion:(void (^)(id beacons))completion;
@end

static SPOwnerSession *gSession;

static id FMIValue(id obj, NSString *key) {
    @try {
        return [obj valueForKey:key];
    } @catch (NSException *e) {
        return [NSString stringWithFormat:@"<ex %@>", e.name];
    }
}

static NSString *FMIOneLine(id v) {
    NSString *s = [v description] ?: @"nil";
    return [[s componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]
            componentsJoinedByString:@" "];
}

static void FMIDumpFields(NSString *prefix, id obj, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        FMILog(@"%@  %@ = %@", prefix, k, FMIOneLine(FMIValue(obj, k)));
    }
}

static NSArray *FMIToArray(id coll) {
    if ([coll isKindOfClass:[NSSet class]]) return [(NSSet *)coll allObjects];
    if ([coll isKindOfClass:[NSArray class]]) return coll;
    if ([coll isKindOfClass:[NSDictionary class]]) return [(NSDictionary *)coll allValues];
    return coll ? @[coll] : @[];
}

static void FMIDumpBeacon(NSString *prefix, id b) {
    FMIDumpFields(prefix, b, @[
        @"identifier", @"groupIdentifier", @"ownerBeaconIdentifier",
        @"name", @"model", @"type", @"productId", @"vendorId",
        @"partIdentifier", @"serialNumber", @"systemVersion",
        @"stableIdentifier", @"correlationIdentifier", @"productUUID",
        @"accepted", @"connected",
        @"connectionAllowed", @"isAppleAudioAccessory", @"isZeus",
        @"canBeLeashedByHost", @"connectableDeviceCount", @"batteryLevel",
        @"separationState", @"pairingDate", @"internalShareType",
        @"keySyncLastObservedIndex", @"keySyncLastIndexObservationDate",
        @"keyAlignmentLastObservedIndex", @"accessoryProductInfo",
    ]);
}

static void FMIDumpGroup(NSString *prefix, id g) {
    FMIDumpFields(prefix, g, @[
        @"identifier", @"name", @"status", @"classification", @"version",
        @"isPairingComplete", @"isFindMyNetworkEnabled", @"isConnected",
        @"isClassicConnected", @"macAddress", @"beaconIdentifiers",
        @"multipartStatus", @"beaconMap", @"lostModeInfo",
    ]);
    FMILog(@"%@  description = %@", prefix, FMIOneLine(g));
}

static void FMIDumpGroups(NSSet *groupIDs) {
    if (groupIDs.count == 0) {
        FMILog(@"[group] no groupIdentifier found");
        return;
    }
    [gSession beaconGroupsForUUIDs:groupIDs completion:^(id groups) {
        NSArray *arr = FMIToArray(groups);
        FMILog(@"[group] got %lu group(s) (result class %@)", (unsigned long)arr.count,
               groups ? NSStringFromClass([groups class]) : @"nil");
        for (id g in arr) {
            FMILog(@"[group] ---- %@", NSStringFromClass([g class]));
            FMIDumpGroup(@"[group]", g);
        }
        FMILog(@"===== end of dump =====");
    }];
}

static void FMIDump(void) {
    Class cls = NSClassFromString(@"SPOwnerSession");
    if (!cls) {
        FMILog(@"SPOwnerSession class not found");
        return;
    }
    gSession = [cls new];
    FMILog(@"===== start of dump =====");
    [gSession allBeaconsWithCompletion:^(id beacons) {
        NSArray *arr = FMIToArray(beacons);
        FMILog(@"[beacon] got %lu beacon(s) (result class %@)", (unsigned long)arr.count,
               beacons ? NSStringFromClass([beacons class]) : @"nil");
        NSMutableSet *groupIDs = [NSMutableSet set];
        for (id b in arr) {
            FMILog(@"[beacon] ---- %@", NSStringFromClass([b class]));
            FMIDumpBeacon(@"[beacon]", b);
            id gid = FMIValue(b, @"groupIdentifier");
            if ([gid isKindOfClass:[NSUUID class]]) [groupIDs addObject:gid];
        }
        FMIDumpGroups(groupIDs);
    }];
}

// Runs the dump once, 3 s after the app first becomes active.
void FMIStartBeaconDump(void) {
    dlopen("/System/Library/PrivateFrameworks/SPOwner.framework/SPOwner", RTLD_LAZY);
    __block id token = nil;
    token = [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        [[NSNotificationCenter defaultCenter] removeObserver:token];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            FMIDump();
        });
    }];
}
