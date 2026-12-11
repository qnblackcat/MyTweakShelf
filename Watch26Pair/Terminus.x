// Watch26Pair: terminusd instrumentation (no behaviour change yet).
//
// terminusd talks to NetworkExtension's IKEv2 engine through a small surface (same on iOS 17.1.1 and 18.6.2):
//   NEIKEv2Session  initWithIKEConfig:firstChildConfig:sessionConfig:queue:ipsecInterface:ikeSocketHandler:
//                   {kernelSASessionName:|saSession:}packetDelegate:, connect, disconnect, sendPrivateNotifies:…
//   NEIKEv2Listener initWithListenerIKEConfig:{kernelSASessionName:|saSession:}packetDelegate:listenerQueue:delegate:delegateQueue:
//   NEIKEv2PacketDelegate (terminusd side): NRPairingClient / NRLinkBluetooth / NRLinkQuickRelay -sendPacketData:
//   NEIKEv2Transport -receivePacketData: (inbound packets handed back to the engine)
//   NEIPSecSAKernelSession addSA:/updateSA:/removeSA:/addLarvalSA: (child SAs into the kernel via PF_KEY)
// iOS 17's engine has no IKE_INTERMEDIATE, multiple key exchanges, PPK, Curve448 or ML-KEM, so a watchOS 26 Watch
// is expected to fail in IKE_SA_INIT. Logging every packet here shows exactly which proposal/notify breaks, and is
// the seam where a replacement engine will plug in later.

#import <Foundation/Foundation.h>
#import "W26PLog.h"
#import "W26PIKE.h"
#import "W26PShared.h"

struct NEVirtualInterface_s;

@interface NEIKEv2Session : NSObject
@property (readonly) unsigned long long state;
@property (readonly) BOOL peerAuthenticated;
- (id)initWithIKEConfig:(id)ikeConfig firstChildConfig:(id)childConfig sessionConfig:(id)sessionConfig queue:(id)queue ipsecInterface:(struct NEVirtualInterface_s *)ipsecInterface ikeSocketHandler:(id)handler kernelSASessionName:(id)name packetDelegate:(id)delegate;
- (id)initWithIKEConfig:(id)ikeConfig firstChildConfig:(id)childConfig sessionConfig:(id)sessionConfig queue:(id)queue ipsecInterface:(struct NEVirtualInterface_s *)ipsecInterface ikeSocketHandler:(id)handler saSession:(id)session packetDelegate:(id)delegate;
- (void)connect;
- (void)disconnect;
- (void)sendPrivateNotifies:(id)notifies maxRetries:(unsigned int)retries retryIntervalInMilliseconds:(unsigned long long)milliseconds callbackQueue:(id)queue callback:(id)callback;
@end

@interface NEIKEv2Listener : NSObject
- (id)initWithListenerIKEConfig:(id)ikeConfig kernelSASessionName:(id)name packetDelegate:(id)packetDelegate listenerQueue:(id)queue delegate:(id)delegate delegateQueue:(id)delegateQueue;
- (id)initWithListenerIKEConfig:(id)ikeConfig saSession:(id)session packetDelegate:(id)packetDelegate listenerQueue:(id)queue delegate:(id)delegate delegateQueue:(id)delegateQueue;
@end

@interface NEIKEv2Transport : NSObject
- (void)receivePacketData:(NSData *)data;
@end

@interface NEIPSecSA : NSObject
@property (readonly) unsigned int spi;
@property (readonly) int direction;
@property int mode;
@property int protocol;
@property int encryptionAlgorithm;
@property int authenticationAlgorithm;
@property (copy) NSString *boundInterfaceName;
@property (copy) NSString *tunnelInterfaceName;
@property (strong) id localAddress;
@property (strong) id remoteAddress;
@end

@interface NEIPSecSAKernelSession : NSObject
- (BOOL)addSA:(NEIPSecSA *)sa;
- (BOOL)addLarvalSA:(NEIPSecSA *)sa;
- (BOOL)updateSA:(NEIPSecSA *)sa;
- (BOOL)removeSA:(NEIPSecSA *)sa;
@end

@interface NRPairingClient : NSObject
- (BOOL)sendPacketData:(NSData *)data;
- (void)requestConfigurationForListener:(id)listener session:(id)session sessionConfig:(id)sessionConfig childConfig:(id)childConfig validateAuthBlock:(id)validateAuthBlock responseBlock:(id)responseBlock;
@end

@interface NRLinkBluetooth : NSObject
- (BOOL)sendPacketData:(NSData *)data;
@end

@interface NRLinkQuickRelay : NSObject
- (BOOL)sendPacketData:(NSData *)data;
@end

// Child SA summary without keys.
static NSString *W26PDescribeChildSA(NEIPSecSA *sa) {
	if (!sa) return @"(nil SA)";
	return [NSString stringWithFormat:@"spi=0x%08x dir=%d mode=%d proto=%d enc=%d auth=%d bound=%@ tunnel=%@ local=%@ remote=%@",
		sa.spi, sa.direction, sa.mode, sa.protocol, sa.encryptionAlgorithm, sa.authenticationAlgorithm,
		sa.boundInterfaceName, sa.tunnelInterfaceName, sa.localAddress, sa.remoteAddress];
}

%group TerminusIKE

%hook NEIKEv2Session

- (id)initWithIKEConfig:(id)ikeConfig firstChildConfig:(id)childConfig sessionConfig:(id)sessionConfig queue:(id)queue ipsecInterface:(struct NEVirtualInterface_s *)ipsecInterface ikeSocketHandler:(id)handler kernelSASessionName:(id)name packetDelegate:(id)delegate {
	id session = %orig;
	W26PLog(@"ike", @"session %p init (kernelSA=%@) delegate=%@ ipsecIf=%p\n  ikeConfig=%@\n  childConfig=%@\n  sessionConfig=%@",
		session, name, [delegate class], ipsecInterface, W26PRedactedDescription(ikeConfig), W26PRedactedDescription(childConfig), W26PRedactedDescription(sessionConfig));
	return session;
}

- (id)initWithIKEConfig:(id)ikeConfig firstChildConfig:(id)childConfig sessionConfig:(id)sessionConfig queue:(id)queue ipsecInterface:(struct NEVirtualInterface_s *)ipsecInterface ikeSocketHandler:(id)handler saSession:(id)saSession packetDelegate:(id)delegate {
	id session = %orig;
	W26PLog(@"ike", @"session %p init (saSession=%@) delegate=%@ ipsecIf=%p\n  ikeConfig=%@\n  childConfig=%@\n  sessionConfig=%@",
		session, [saSession class], [delegate class], ipsecInterface, W26PRedactedDescription(ikeConfig), W26PRedactedDescription(childConfig), W26PRedactedDescription(sessionConfig));
	return session;
}

- (void)connect {
	W26PLog(@"ike", @"session %p connect (state=%llu)", self, self.state);
	%orig;
}

- (void)disconnect {
	W26PLog(@"ike", @"session %p disconnect (state=%llu peerAuthenticated=%d)", self, self.state, self.peerAuthenticated);
	%orig;
}

- (void)sendPrivateNotifies:(id)notifies maxRetries:(unsigned int)retries retryIntervalInMilliseconds:(unsigned long long)milliseconds callbackQueue:(id)queue callback:(id)callback {
	W26PLog(@"ike", @"session %p sendPrivateNotifies retries=%u interval=%llums notifies=%@", self, retries, milliseconds, W26PRedactedDescription(notifies));
	%orig;
}

%end

%hook NEIKEv2Listener

- (id)initWithListenerIKEConfig:(id)ikeConfig kernelSASessionName:(id)name packetDelegate:(id)packetDelegate listenerQueue:(id)queue delegate:(id)delegate delegateQueue:(id)delegateQueue {
	id listener = %orig;
	W26PLog(@"ike", @"listener %p init (kernelSA=%@) packetDelegate=%@ delegate=%@\n  ikeConfig=%@", listener, name, [packetDelegate class], [delegate class], W26PRedactedDescription(ikeConfig));
	return listener;
}

- (id)initWithListenerIKEConfig:(id)ikeConfig saSession:(id)session packetDelegate:(id)packetDelegate listenerQueue:(id)queue delegate:(id)delegate delegateQueue:(id)delegateQueue {
	id listener = %orig;
	W26PLog(@"ike", @"listener %p init (saSession=%@) packetDelegate=%@ delegate=%@\n  ikeConfig=%@", listener, [session class], [packetDelegate class], [delegate class], W26PRedactedDescription(ikeConfig));
	return listener;
}

%end

%hook NEIKEv2Transport

- (void)receivePacketData:(NSData *)data {
	W26PLog(@"pkt", @"<- in  transport %p %@", self, W26PDescribeIKEPacket(data));
	%orig;
}

%end

%hook NEIPSecSAKernelSession

- (BOOL)addSA:(NEIPSecSA *)sa {
	BOOL ok = %orig;
	W26PLog(@"sa", @"addSA %@ -> %d", W26PDescribeChildSA(sa), ok);
	return ok;
}

- (BOOL)addLarvalSA:(NEIPSecSA *)sa {
	BOOL ok = %orig;
	W26PLog(@"sa", @"addLarvalSA %@ -> %d", W26PDescribeChildSA(sa), ok);
	return ok;
}

- (BOOL)updateSA:(NEIPSecSA *)sa {
	BOOL ok = %orig;
	W26PLog(@"sa", @"updateSA %@ -> %d", W26PDescribeChildSA(sa), ok);
	return ok;
}

- (BOOL)removeSA:(NEIPSecSA *)sa {
	BOOL ok = %orig;
	W26PLog(@"sa", @"removeSA %@ -> %d", W26PDescribeChildSA(sa), ok);
	return ok;
}

%end

%end

%group TerminusLinks

%hook NRPairingClient

- (BOOL)sendPacketData:(NSData *)data {
	BOOL ok = %orig;
	W26PLog(@"pkt", @"-> out pairing %p %@ sent=%d", self, W26PDescribeIKEPacket(data), ok);
	return ok;
}

- (void)requestConfigurationForListener:(id)listener session:(id)session sessionConfig:(id)sessionConfig childConfig:(id)childConfig validateAuthBlock:(id)validateAuthBlock responseBlock:(id)responseBlock {
	W26PLog(@"pair", @"pairing client %p: Watch started IKE (listener %p session %p)\n  sessionConfig=%@\n  childConfig=%@", self, listener, session, W26PRedactedDescription(sessionConfig), W26PRedactedDescription(childConfig));
	%orig;
}

%end

%hook NRLinkBluetooth

- (BOOL)sendPacketData:(NSData *)data {
	BOOL ok = %orig;
	W26PLog(@"pkt", @"-> out link-bt %p %@ sent=%d", self, W26PDescribeIKEPacket(data), ok);
	return ok;
}

%end

%hook NRLinkQuickRelay

- (BOOL)sendPacketData:(NSData *)data {
	BOOL ok = %orig;
	W26PLog(@"pkt", @"-> out link-qr %p %@ sent=%d", self, W26PDescribeIKEPacket(data), ok);
	return ok;
}

%end

%end

%ctor {
	@autoreleasepool {
		if (![[NSProcessInfo processInfo].processName isEqualToString:@"terminusd"]) return;
		// Instrumentation only: release builds leave terminusd untouched until the replacement engine exists.
		// (A runtime flag instead of #if so Logos still sees exactly one %init per group.)
#if W26P_DEBUG
		static const BOOL instrument = YES;
#else
		static const BOOL instrument = NO;
#endif
		if (!instrument) return;
		if (%c(NEIKEv2Session) && %c(NEIKEv2Listener) && %c(NEIKEv2Transport) && %c(NEIPSecSAKernelSession)) {
			%init(TerminusIKE);
		} else {
			W26PLogAlways(@"init", @"NetworkExtension IKE classes missing, IKE logging skipped");
		}
		if (%c(NRPairingClient) && %c(NRLinkBluetooth) && %c(NRLinkQuickRelay)) {
			%init(TerminusLinks);
		} else {
			W26PLogAlways(@"init", @"terminusd link classes missing (NRPairingClient=%@ NRLinkBluetooth=%@ NRLinkQuickRelay=%@)", %c(NRPairingClient), %c(NRLinkBluetooth), %c(NRLinkQuickRelay));
		}
		W26PLog(@"init", @"terminusd instrumentation installed");
	}
}
