#import <Foundation/Foundation.h>

// Values the version gate reports instead of the phone's real compatibility window (same as 34306/watched).
#define W26PMinPairingCompatibilityVersion 1LL
#define W26PMaxPairingCompatibilityVersion 999LL

// Describes an object for the log without leaking key material: NSData bodies longer than 16 bytes are replaced by
// their length (NE/NR descriptions print keys and nonces as hex).
NSString *W26PRedactedDescription(id object);
