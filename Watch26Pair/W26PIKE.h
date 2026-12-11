#import <Foundation/Foundation.h>

// One-line summary of an IKEv2 packet for the debug log: SPIs, exchange, flags, message ID and the payload chain.
// IKE_SA_INIT is cleartext, so its SA proposals (encryption/PRF/integrity/KE and ADDKE transforms), KE group and
// notify types are decoded too. That is where an iOS 17 phone and a watchOS 26 Watch are expected to disagree
// (e.g. Watch proposes Curve448 + ADDKE1 ML-KEM-768, phone answers NO_PROPOSAL_CHOSEN or INVALID_KE_PAYLOAD).
// Encrypted payloads (SK) are only reported by size. No key material is printed.
NSString *W26PDescribeIKEPacket(NSData *packet);
