#import "W26PShared.h"

NSString *W26PRedactedDescription(id object) {
	if (!object) return @"(nil)";
	NSString *text = [object description];
	if (!text) return @"(no description)";
	static NSRegularExpression *nsDataLong, *angleHex, *bytesHex;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		// NSData description on iOS 13+: {length = 32, bytes = 0x0011... ...}
		nsDataLong = [NSRegularExpression regularExpressionWithPattern:@"\\{length = (\\d+), bytes = [^}]*\\}" options:0 error:NULL];
		// Legacy/pretty forms: <00112233 44556677 ...> with 16+ bytes
		angleHex = [NSRegularExpression regularExpressionWithPattern:@"<(?:[0-9a-fA-F]{8} ?){4,}[0-9a-fA-F ]*>" options:0 error:NULL];
		bytesHex = [NSRegularExpression regularExpressionWithPattern:@"0x[0-9a-fA-F]{33,}" options:0 error:NULL];
	});
	NSMutableString *out = [text mutableCopy];
	[nsDataLong replaceMatchesInString:out options:0 range:NSMakeRange(0, out.length) withTemplate:@"{length = $1, redacted}"];
	[angleHex replaceMatchesInString:out options:0 range:NSMakeRange(0, out.length) withTemplate:@"<redacted>"];
	[bytesHex replaceMatchesInString:out options:0 range:NSMakeRange(0, out.length) withTemplate:@"0x<redacted>"];
	return out;
}
