// Watch26Pair, phase 1: let iOS 17+ (nanoregistryd and the Watch app) see a new watchOS 26 Watch.
//
// Static findings this file relies on (iOS 17.1.1 21B91 nanoregistryd and NanoRegistry vs iOS 18.6.2 22G100):
// - -[NRPairingDaemon centralManager:didDiscoverPeripheral:advertisementData:RSSI:] only forwards to
//   -createDeviceFromBluetoothDiscoveryWithAdvertisementData:withBluetoothPeer:withRSSI:withBlock:, which drops any
//   advertisement without CBAdvertisementDataLocalNameKey (same code on 18.6.2).
// - The local name is the 8-character "advertised name": 5 decimal digits + strategy/material/size characters of NR's
//   base-62 alphabet (iOS 17 parser sub_100011630, key "v" = pairing strategy, clamped to 0..4).
// - iOS 18 adds WatchSetupAdvertisementIdentifier, which rebuilds that name from the 4-byte identifier in the FE25
//   setup advertisement. W26PAdvert.m implements the same decoding, so here we synthesize the local name when a
//   setup advertisement arrives without one (or with one iOS 17 cannot parse).
// - The compatibility window comes from NRPairingCompatibilityVersionInfo (notify state / CFPrefs); we widen it like
//   34306/watched, in every process that links NanoRegistry and runs this tweak.
//
// What this does NOT do yet: the watchOS 26 pairing handshake itself (uIKE with X448/ML-KEM/SPAKE2+/PPK) is missing
// from iOS 17's NetworkExtension. Terminus.x only observes terminusd so the first real attempt can be diagnosed.

#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import "W26PLog.h"
#import "W26PAdvert.h"
#import "W26PShared.h"

@interface NRPairingCompatibilityVersionInfo : NSObject
+ (instancetype)systemVersions;
- (long long)pairingCompatibilityVersion;
- (long long)minPairingCompatibilityVersion;
- (long long)maxPairingCompatibilityVersion;
- (long long)minPairingCompatibilityVersionWithChipID;
- (long long)minQuickSwitchCompatibilityVersion;
- (long long)minPairingCompatibilityVersionForChipID:(id)chipID;
- (long long)minPairingCompatibilityVersionForChipID:(id)chipID name:(id)name defaultVersion:(long long)version;
- (long long)minQuickSwitchPairingCompatibilityVersionForChipID:(id)chipID;
// iOS 18 only
- (long long)minPairingCompatibilityVersionForWatchProductType:(id)productType;
- (long long)maxPairingCompatibilityVersionForPhoneProductType:(id)productType;
- (unsigned long long)pairingCompatibilitySupportStateForAdvertisingWatchVersion:(long long)version;
@end

@interface NRPairingDaemon : NSObject <CBCentralManagerDelegate>
- (long long)pairingVersionFromAdvertisedName:(NSString *)name;
- (long long)minPairingCompatibilityVersion;
- (long long)maxPairingCompatibilityVersion;
@end

#pragma mark - Log helpers

// Logs "<what> <orig> -> <ours>" once per distinct pair so hot getters do not flood the file.
static void W26PLogOverride(NSString *what, long long original, long long replaced) {
#if !W26P_DEBUG
	return;
#endif
	static NSMutableSet<NSString *> *seen;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ seen = [NSMutableSet set]; });
	NSString *key = [NSString stringWithFormat:@"%@ %lld -> %lld", what, original, replaced];
	@synchronized (seen) {
		if ([seen containsObject:key]) return;
		[seen addObject:key];
	}
	W26PLog(@"gate", @"%@", key);
}

// Legacy iOS 17 advertised-name check (same rules as nanoregistryd sub_100011630).
static BOOL W26PIsLegacyAdvertisedName(NSString *name) {
	if (![name isKindOfClass:NSString.class] || name.length != 8) return NO;
	static NSCharacterSet *digits, *alphabet;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
		alphabet = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz1234567890"];
	});
	for (NSUInteger i = 0; i < 8; i++) {
		unichar c = [name characterAtIndex:i];
		if (![(i < 5 ? digits : alphabet) characterIsMember:c]) return NO;
	}
	return YES;
}

#pragma mark - Version gate (all processes)

%group Gate

%hook NRPairingCompatibilityVersionInfo

- (long long)minPairingCompatibilityVersion {
	long long value = %orig;
	W26PLogOverride(@"minPairingCompatibilityVersion", value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)maxPairingCompatibilityVersion {
	long long value = %orig;
	W26PLogOverride(@"maxPairingCompatibilityVersion", value, W26PMaxPairingCompatibilityVersion);
	return W26PMaxPairingCompatibilityVersion;
}

- (long long)minPairingCompatibilityVersionWithChipID {
	long long value = %orig;
	W26PLogOverride(@"minPairingCompatibilityVersionWithChipID", value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)minQuickSwitchCompatibilityVersion {
	long long value = %orig;
	W26PLogOverride(@"minQuickSwitchCompatibilityVersion", value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)minPairingCompatibilityVersionForChipID:(id)chipID {
	long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"minPairingCompatibilityVersionForChipID:%@", chipID], value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)minPairingCompatibilityVersionForChipID:(id)chipID name:(id)name defaultVersion:(long long)version {
	long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"minPairingCompatibilityVersionForChipID:%@ name:%@ default:%lld", chipID, name, version], value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)minQuickSwitchPairingCompatibilityVersionForChipID:(id)chipID {
	long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"minQuickSwitchPairingCompatibilityVersionForChipID:%@", chipID], value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

%end

%end

// Selectors that only exist on iOS 18; installed only when the class has them.
%group Gate18

%hook NRPairingCompatibilityVersionInfo

- (long long)minPairingCompatibilityVersionForWatchProductType:(id)productType {
	long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"minPairingCompatibilityVersionForWatchProductType:%@", productType], value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)maxPairingCompatibilityVersionForPhoneProductType:(id)productType {
	long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"maxPairingCompatibilityVersionForPhoneProductType:%@", productType], value, W26PMaxPairingCompatibilityVersion);
	return W26PMaxPairingCompatibilityVersion;
}

- (unsigned long long)pairingCompatibilitySupportStateForAdvertisingWatchVersion:(long long)version {
	unsigned long long value = %orig;
	W26PLogOverride([NSString stringWithFormat:@"pairingCompatibilitySupportStateForAdvertisingWatchVersion:%lld", version], (long long)value, 1);
	return 1;
}

%end

%end

#pragma mark - nanoregistryd discovery

%group Daemon

%hook NRPairingDaemon

- (void)centralManager:(CBCentralManager *)central didDiscoverPeripheral:(CBPeripheral *)peripheral advertisementData:(NSDictionary *)advertisementData RSSI:(NSNumber *)RSSI {
	W26PWatchSetupAdvert *advert = [W26PWatchSetupAdvert advertFromAdvertisementData:advertisementData];
	NSString *localName = advertisementData[CBAdvertisementDataLocalNameKey];
	if (!advert) {
		W26PLog(@"discover", @"%@ rssi=%@ name=%@ (no watch setup data) adv=%@", peripheral.identifier.UUIDString, RSSI, localName, W26PRedactedDescription(advertisementData));
		%orig;
		return;
	}

	// One full line per peripheral and payload, then only RSSI changes are skipped.
	static NSMutableDictionary<NSUUID *, NSData *> *lastPayload;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ lastPayload = [NSMutableDictionary dictionary]; });
	BOOL changed;
	@synchronized (lastPayload) {
		changed = ![lastPayload[peripheral.identifier] isEqualToData:advert.raw];
		if (changed && peripheral.identifier) lastPayload[peripheral.identifier] = advert.raw;
	}

	NSString *synthesized = advert.advertisedName;
	BOOL legacyOK = W26PIsLegacyAdvertisedName(localName);
	if (changed) {
		W26PLog(@"discover", @"%@ rssi=%@ localName=%@ (legacy-valid=%d) setup=%@ fullAdv=%@", peripheral.identifier.UUIDString, RSSI, localName, legacyOK, advert, W26PRedactedDescription(advertisementData));
		if (legacyOK && synthesized && ![localName isEqualToString:synthesized])
			W26PLog(@"discover", @"note: watch local name %@ differs from name rebuilt from FE25 %@; keeping the watch's", localName, synthesized);
	}

	if (legacyOK || !synthesized) {
		if (!synthesized && changed) W26PLog(@"discover", @"cannot rebuild a name from %@, passing advertisement unchanged", advert);
		%orig;
		return;
	}

	NSMutableDictionary *patched = [advertisementData mutableCopy];
	patched[CBAdvertisementDataLocalNameKey] = synthesized;
	if (changed) W26PLog(@"discover", @"injecting local name %@ for %@ (%@ watchOS %@, pairingVersion %u)", synthesized, peripheral.identifier.UUIDString, advert.productType, advert.systemVersion, advert.pairingVersion);
	%orig(central, peripheral, patched, RSSI);
}

- (long long)pairingVersionFromAdvertisedName:(NSString *)name {
	long long value = %orig;
	W26PLog(@"discover", @"pairingVersionFromAdvertisedName:%@ -> %lld", name, value);
	return value;
}

- (long long)minPairingCompatibilityVersion {
	long long value = %orig;
	W26PLogOverride(@"NRPairingDaemon.minPairingCompatibilityVersion", value, W26PMinPairingCompatibilityVersion);
	return W26PMinPairingCompatibilityVersion;
}

- (long long)maxPairingCompatibilityVersion {
	long long value = %orig;
	W26PLogOverride(@"NRPairingDaemon.maxPairingCompatibilityVersion", value, W26PMaxPairingCompatibilityVersion);
	return W26PMaxPairingCompatibilityVersion;
}

- (void)xpcBeginDiscoveryWithBlock:(id)block {
	W26PLog(@"xpc", @"xpcBeginDiscoveryWithBlock (Watch app started looking for watches)");
	%orig;
}

- (void)xpcWaitForWatchPairingExtendedMetadataForAdvertisedName:(NSString *)name completion:(id)completion {
	W26PLog(@"xpc", @"xpcWaitForWatchPairingExtendedMetadataForAdvertisedName:%@", name);
	%orig;
}

%end

// nanoregistryd's own BLE scans: log the filter and make sure FE25 setup advertisements are not filtered out.
%hook CBCentralManager

- (void)scanForPeripheralsWithServices:(NSArray<CBUUID *> *)services options:(NSDictionary<NSString *, id> *)options {
	CBUUID *fe25 = [CBUUID UUIDWithString:@"FE25"];
	if (services && ![services containsObject:fe25]) {
		NSArray *patched = [services arrayByAddingObject:fe25];
		W26PLog(@"scan", @"scan %p services=%@ options=%@ -> adding FE25", self, services, options);
		%orig(patched, options);
		return;
	}
	W26PLog(@"scan", @"scan %p services=%@ options=%@", self, services, options);
	%orig;
}

- (void)stopScan {
	W26PLog(@"scan", @"stopScan %p", self);
	%orig;
}

%end

%end

#pragma mark - Constructor

%ctor {
	@autoreleasepool {
		NSString *process = [NSProcessInfo processInfo].processName;
		NSOperatingSystemVersion os = [NSProcessInfo processInfo].operatingSystemVersion;
#if W26P_DEBUG
		static const char *buildKind = " [debug]";
#else
		static const char *buildKind = "";
#endif
		W26PLogAlways(@"init", @"Watch26Pair loaded into %@ (iOS %ld.%ld.%ld)%s", process, (long)os.majorVersion, (long)os.minorVersion, (long)os.patchVersion, buildKind);
		W26PLog(@"init", @"advert decoder self-test: %@", W26PAdvertSelfTest() ? @"PASS" : @"FAIL");

		Class info = %c(NRPairingCompatibilityVersionInfo);
		if (info) {
			%init(Gate);
			if ([info instancesRespondToSelector:@selector(pairingCompatibilitySupportStateForAdvertisingWatchVersion:)]) %init(Gate18);
			// systemVersions is the shared instance NanoRegistry itself uses; pairingCompatibilityVersion is not hooked.
			W26PLog(@"init", @"compatibility gate installed (Gate18=%d); this phone pairingCompatibilityVersion=%lld",
				[info instancesRespondToSelector:@selector(pairingCompatibilitySupportStateForAdvertisingWatchVersion:)], [[info systemVersions] pairingCompatibilityVersion]);
		} else {
			W26PLogAlways(@"init", @"NRPairingCompatibilityVersionInfo not found in %@, gate not installed", process);
		}

		if ([process isEqualToString:@"nanoregistryd"]) {
			if (%c(NRPairingDaemon)) {
				%init(Daemon);
				W26PLog(@"init", @"discovery hooks installed");
			} else {
				W26PLogAlways(@"init", @"NRPairingDaemon not found, discovery hooks skipped");
			}
		}
	}
}
