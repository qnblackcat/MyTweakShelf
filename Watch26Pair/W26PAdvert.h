#import <Foundation/Foundation.h>

// Decoder for the Apple Watch setup advertisement (BLE service data under UUID FE25, subtype 6).
//
// Layout after the subtype byte (and the optional length byte when subtype bit 7 is set), 12 bytes in all:
//   [0]     header, top three bits 001
//   [1..4]  packed identifier (iOS 18 -[WatchSetupAdvertisementIdentifier initWithPackedIdentifierData:])
//             strategy              = b0 >> 5
//             advertisingIdentifier = ((b0 & 0x1f) << 12) | (b1 << 4) | (b2 >> 4)      (5 decimal digits)
//             deviceSize            = ((b2 & 0x0f) << 2) | (b3 >> 6)
//             enclosureMaterial     = b3 & 0x3f
//   [5..11] packed extended metadata (iOS 18 WatchSetupExtendedMetadata)
//             pairingVersion = m0 >> 2, productMajor/Minor, encodedSystemVersion (repo crates/watch-protocol)
//
// iOS 18 -[WatchSetupAdvertisementIdentifier humanReadableName] turns the identifier into the same 8-character
// "advertised name" that iOS 17 nanoregistryd parses from the BLE local name: "%05lu" id, then strategy, material
// and size, each as one character of NR's base-62 alphabet (NRStringRepresentationFromInteger).
// Verified against the repo fixture: 06 20 86 93 f4 ce 64 38 50 00 d0 10 00 → "26943EOT", Watch7,5, watchOS 26.2.0.

@interface W26PWatchSetupAdvert : NSObject
@property (nonatomic, readonly) NSData *raw;              // the 12 setup bytes (header + identifier + metadata)
@property (nonatomic, readonly) uint8_t pairingStrategy;
@property (nonatomic, readonly) uint32_t advertisingIdentifier;
@property (nonatomic, readonly) uint8_t deviceSize;
@property (nonatomic, readonly) uint8_t enclosureMaterial;
@property (nonatomic, readonly) uint8_t pairingVersion;
@property (nonatomic, readonly) uint8_t productMajor;
@property (nonatomic, readonly) uint8_t productMinor;
@property (nonatomic, readonly) uint32_t encodedSystemVersion;
@property (nonatomic, readonly) NSString *productType;    // "Watch7,5"
@property (nonatomic, readonly) NSString *systemVersion;  // "26.2.0"
@property (nonatomic, readonly) NSString *advertisedName; // "26943EOT", nil if a field is out of range

// serviceData: the FE25 entry of CBAdvertisementDataServiceDataKey. Returns nil for anything that is not a
// well-formed Watch setup advertisement.
+ (instancetype)advertFromServiceData:(NSData *)serviceData;
// Convenience: looks up FE25 in a full CoreBluetooth advertisementData dictionary.
+ (instancetype)advertFromAdvertisementData:(NSDictionary *)advertisementData;
@end

// Self-test against the physical fixture from the repo. Logged once per process in debug builds.
BOOL W26PAdvertSelfTest(void);
