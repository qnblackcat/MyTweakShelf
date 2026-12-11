#import "W26PAdvert.h"
#import <CoreBluetooth/CoreBluetooth.h>

// NanoRegistry's base-62 alphabet (iOS 17 nanoregistryd advertised-name parser, iOS 18 NRStringRepresentationFromInteger).
static NSString *const W26PAlphabet = @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz1234567890";

static NSString *W26PCharFor(NSUInteger value) {
	if (value >= W26PAlphabet.length) return nil;
	return [W26PAlphabet substringWithRange:NSMakeRange(value, 1)];
}

@implementation W26PWatchSetupAdvert

+ (instancetype)advertFromAdvertisementData:(NSDictionary *)advertisementData {
	NSDictionary *serviceData = advertisementData[CBAdvertisementDataServiceDataKey];
	if (![serviceData isKindOfClass:NSDictionary.class]) return nil;
	NSData *fe25 = serviceData[[CBUUID UUIDWithString:@"FE25"]];
	if (![fe25 isKindOfClass:NSData.class]) return nil;
	return [self advertFromServiceData:fe25];
}

+ (instancetype)advertFromServiceData:(NSData *)serviceData {
	if (serviceData.length < 1) return nil;
	const uint8_t *bytes = serviceData.bytes;
	uint8_t subtype = bytes[0];
	if ((subtype & 0x7f) != 6) return nil;
	NSRange range;
	if (subtype & 0x80) {
		if (serviceData.length < 2) return nil;
		NSUInteger length = bytes[1] & 0x1f;
		if (serviceData.length < 2 + length) return nil;
		range = NSMakeRange(2, length);
	} else {
		range = NSMakeRange(1, serviceData.length - 1);
	}
	if (range.length < 12) return nil;
	const uint8_t *d = bytes + range.location;
	if ((d[0] & 0xe0) != 0x20) return nil;
	const uint8_t *m = d + 5;
	if (m[6] & 7) return nil;

	W26PWatchSetupAdvert *advert = [self new];
	advert->_raw = [NSData dataWithBytes:d length:12];
	advert->_pairingStrategy = d[1] >> 5;
	advert->_advertisingIdentifier = ((uint32_t)(d[1] & 0x1f) << 12) | ((uint32_t)d[2] << 4) | (d[3] >> 4);
	advert->_deviceSize = (uint8_t)(((d[3] & 0x0f) << 2) | (d[4] >> 6));
	advert->_enclosureMaterial = d[4] & 0x3f;
	advert->_pairingVersion = m[0] >> 2;
	advert->_productMajor = (uint8_t)(((m[0] & 3) << 5) | (m[1] >> 3));
	advert->_productMinor = (uint8_t)(((m[1] & 7) << 4) | (m[2] >> 4));
	advert->_encodedSystemVersion = ((uint32_t)(m[2] & 7) << 29) | ((uint32_t)m[3] << 21) | ((uint32_t)m[4] << 13) | ((uint32_t)m[5] << 5) | (m[6] >> 3);
	if (advert->_productMajor == 0) return nil;
	return advert;
}

- (NSString *)productType {
	return [NSString stringWithFormat:@"Watch%u,%u", self.productMajor, self.productMinor];
}

- (NSString *)systemVersion {
	uint32_t v = self.encodedSystemVersion;
	return [NSString stringWithFormat:@"%u.%u.%u", v >> 16, (v >> 8) & 0xff, v & 0xff];
}

- (NSString *)advertisedName {
	if (self.advertisingIdentifier > 99999) return nil;
	NSString *strategy = W26PCharFor(self.pairingStrategy), *material = W26PCharFor(self.enclosureMaterial), *size = W26PCharFor(self.deviceSize);
	if (!strategy || !material || !size) return nil;
	return [NSString stringWithFormat:@"%05u%@%@%@", self.advertisingIdentifier, strategy, material, size];
}

- (NSString *)description {
	return [NSString stringWithFormat:@"<WatchSetup name=%@ id=%u strategy=%u material=%u size=%u pairingVersion=%u product=%@ os=%@ raw=%@>",
		self.advertisedName, self.advertisingIdentifier, self.pairingStrategy, self.enclosureMaterial, self.deviceSize,
		self.pairingVersion, self.productType, self.systemVersion, self.raw];
}

@end

BOOL W26PAdvertSelfTest(void) {
	static const uint8_t fixture[] = {6, 0x20, 0x86, 0x93, 0xf4, 0xce, 0x64, 0x38, 0x50, 0, 0xd0, 0x10, 0};
	W26PWatchSetupAdvert *advert = [W26PWatchSetupAdvert advertFromServiceData:[NSData dataWithBytes:fixture length:sizeof(fixture)]];
	return [advert.advertisedName isEqualToString:@"26943EOT"] && [advert.productType isEqualToString:@"Watch7,5"] &&
		[advert.systemVersion isEqualToString:@"26.2.0"] && advert.pairingVersion == 25 && advert.pairingStrategy == 4;
}
