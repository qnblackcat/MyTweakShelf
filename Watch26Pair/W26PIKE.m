#import "W26PIKE.h"

static uint16_t W26PBE16(const uint8_t *p) { return (uint16_t)((p[0] << 8) | p[1]); }
static uint32_t W26PBE32(const uint8_t *p) { return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3]; }

static NSString *W26PExchangeName(uint8_t type) {
	switch (type) {
		case 34: return @"IKE_SA_INIT";
		case 35: return @"IKE_AUTH";
		case 36: return @"CREATE_CHILD_SA";
		case 37: return @"INFORMATIONAL";
		case 43: return @"IKE_INTERMEDIATE";
		case 44: return @"IKE_FOLLOWUP_KE";
		default: return [NSString stringWithFormat:@"EXCHANGE_%u", type];
	}
}

static NSString *W26PPayloadName(uint8_t type) {
	switch (type) {
		case 33: return @"SA";
		case 34: return @"KE";
		case 35: return @"IDi";
		case 36: return @"IDr";
		case 37: return @"CERT";
		case 38: return @"CERTREQ";
		case 39: return @"AUTH";
		case 40: return @"Nonce";
		case 41: return @"N";
		case 42: return @"D";
		case 43: return @"V";
		case 44: return @"TSi";
		case 45: return @"TSr";
		case 46: return @"SK";
		case 47: return @"CP";
		case 48: return @"EAP";
		case 53: return @"SKF";
		default: return [NSString stringWithFormat:@"P%u", type];
	}
}

static NSString *W26PKEName(uint16_t id) {
	switch (id) {
		case 0: return @"NONE";
		case 14: return @"MODP2048";
		case 19: return @"ECP256";
		case 20: return @"ECP384";
		case 21: return @"ECP521";
		case 31: return @"Curve25519";
		case 32: return @"Curve448";
		case 35: return @"ML-KEM-512";
		case 36: return @"ML-KEM-768";
		case 37: return @"ML-KEM-1024";
		default: return [NSString stringWithFormat:@"KE%u", id];
	}
}

static NSString *W26PTransformName(uint8_t type, uint16_t id) {
	switch (type) {
		case 1:
			switch (id) {
				case 12: return @"ENCR_AES_CBC";
				case 18: return @"ENCR_AES_GCM_8";
				case 19: return @"ENCR_AES_GCM_12";
				case 20: return @"ENCR_AES_GCM_16";
				case 28: return @"ENCR_CHACHA20_POLY1305";
				default: return [NSString stringWithFormat:@"ENCR_%u", id];
			}
		case 2:
			switch (id) {
				case 5: return @"PRF_HMAC_SHA2_256";
				case 6: return @"PRF_HMAC_SHA2_384";
				case 7: return @"PRF_HMAC_SHA2_512";
				default: return [NSString stringWithFormat:@"PRF_%u", id];
			}
		case 3: return [NSString stringWithFormat:@"INTEG_%u", id];
		case 4: return [@"KE:" stringByAppendingString:W26PKEName(id)];
		case 5: return [NSString stringWithFormat:@"ESN_%u", id];
		default:
			if (type >= 6 && type <= 12) return [NSString stringWithFormat:@"ADDKE%u:%@", type - 5, W26PKEName(id)];
			return [NSString stringWithFormat:@"T%u_%u", type, id];
	}
}

static NSString *W26PNotifyName(uint16_t type) {
	switch (type) {
		case 1: return @"UNSUPPORTED_CRITICAL_PAYLOAD";
		case 4: return @"INVALID_IKE_SPI";
		case 5: return @"INVALID_MAJOR_VERSION";
		case 7: return @"INVALID_SYNTAX";
		case 9: return @"INVALID_MESSAGE_ID";
		case 11: return @"INVALID_SPI";
		case 14: return @"NO_PROPOSAL_CHOSEN";
		case 17: return @"INVALID_KE_PAYLOAD";
		case 24: return @"AUTHENTICATION_FAILED";
		case 34: return @"SINGLE_PAIR_REQUIRED";
		case 35: return @"NO_ADDITIONAL_SAS";
		case 36: return @"INTERNAL_ADDRESS_FAILURE";
		case 37: return @"FAILED_CP_REQUIRED";
		case 38: return @"TS_UNACCEPTABLE";
		case 43: return @"TEMPORARY_FAILURE";
		case 44: return @"CHILD_SA_NOT_FOUND";
		case 16388: return @"NAT_DETECTION_SOURCE_IP";
		case 16389: return @"NAT_DETECTION_DESTINATION_IP";
		case 16390: return @"COOKIE";
		case 16391: return @"USE_TRANSPORT_MODE";
		case 16393: return @"REKEY_SA";
		case 16394: return @"ESP_TFC_PADDING_NOT_SUPPORTED";
		case 16395: return @"NON_FIRST_FRAGMENTS_ALSO";
		case 16396: return @"MOBIKE_SUPPORTED";
		case 16430: return @"IKEV2_FRAGMENTATION_SUPPORTED";
		case 16431: return @"SIGNATURE_HASH_ALGORITHMS";
		case 16435: return @"USE_PPK";
		case 16436: return @"PPK_IDENTITY";
		case 16437: return @"NO_PPK_AUTH";
		case 16438: return @"INTERMEDIATE_EXCHANGE_SUPPORTED";
		case 16441: return @"ADDITIONAL_KEY_EXCHANGE";
		default:
			if (type >= 40960) return [NSString stringWithFormat:@"PRIVATE_%u(0x%04x)", type, type];
			return [NSString stringWithFormat:@"N%u", type];
	}
}

static NSString *W26PDescribeSA(const uint8_t *p, NSUInteger length) {
	NSMutableArray *proposals = [NSMutableArray array];
	NSUInteger offset = 0;
	while (offset + 8 <= length) {
		const uint8_t *prop = p + offset;
		uint8_t more = prop[0];
		uint16_t propLength = W26PBE16(prop + 2);
		uint8_t number = prop[4], protocol = prop[5], spiSize = prop[6], count = prop[7];
		if (propLength < 8 || offset + propLength > length) break;
		NSMutableArray *transforms = [NSMutableArray array];
		NSUInteger t = 8 + spiSize;
		for (uint8_t i = 0; i < count && t + 8 <= propLength; i++) {
			const uint8_t *tr = prop + t;
			uint16_t trLength = W26PBE16(tr + 2);
			if (trLength < 8 || t + trLength > propLength) break;
			NSString *name = W26PTransformName(tr[4], W26PBE16(tr + 6));
			// Attribute 14 = key length (TV form, high bit set)
			if (trLength >= 12 && (W26PBE16(tr + 8) & 0x7fff) == 14) name = [name stringByAppendingFormat:@"/%u", W26PBE16(tr + 10)];
			[transforms addObject:name];
			t += trLength;
		}
		[proposals addObject:[NSString stringWithFormat:@"#%u proto=%u [%@]", number, protocol, [transforms componentsJoinedByString:@","]]];
		offset += propLength;
		if (more == 0) break;
	}
	return [proposals componentsJoinedByString:@" | "];
}

NSString *W26PDescribeIKEPacket(NSData *packet) {
	if (packet.length < 28) return [NSString stringWithFormat:@"(short %lu bytes)", (unsigned long)packet.length];
	const uint8_t *b = packet.bytes;
	NSUInteger base = 0;
	// Some transports prepend a 4-byte non-ESP marker.
	if (b[17] != 0x20 && packet.length >= 32 && W26PBE32(b) == 0 && b[21] == 0x20) base = 4;
	const uint8_t *h = b + base;
	if (h[17] != 0x20) return [NSString stringWithFormat:@"(not IKEv2, %lu bytes, head %02x %02x %02x %02x)", (unsigned long)packet.length, b[0], b[1], b[2], b[3]];

	uint8_t next = h[16], exchange = h[18], flags = h[19];
	uint32_t messageID = W26PBE32(h + 20), declared = W26PBE32(h + 24);
	NSMutableString *out = [NSMutableString stringWithFormat:@"%@ %s%s mid=%u len=%u/%lu spiI=%016llx spiR=%016llx",
		W26PExchangeName(exchange), (flags & 0x08) ? "I" : "R", (flags & 0x20) ? " response" : " request", messageID, declared,
		(unsigned long)(packet.length - base), (unsigned long long)(((uint64_t)W26PBE32(h) << 32) | W26PBE32(h + 4)),
		(unsigned long long)(((uint64_t)W26PBE32(h + 8) << 32) | W26PBE32(h + 12))];

	NSUInteger offset = 28, end = MIN((NSUInteger)declared, packet.length - base);
	NSMutableArray *payloads = [NSMutableArray array];
	while (next != 0 && offset + 4 <= end) {
		const uint8_t *p = h + offset;
		uint8_t following = p[0];
		uint16_t length = W26PBE16(p + 2);
		if (length < 4 || offset + length > end) {
			[payloads addObject:[NSString stringWithFormat:@"%@(bad length %u)", W26PPayloadName(next), length]];
			break;
		}
		const uint8_t *body = p + 4;
		NSUInteger bodyLength = length - 4;
		NSString *item;
		switch (next) {
			case 33: item = [NSString stringWithFormat:@"SA{%@}", W26PDescribeSA(body, bodyLength)]; break;
			case 34: item = bodyLength >= 4 ? [NSString stringWithFormat:@"KE{%@,%lu bytes}", W26PKEName(W26PBE16(body)), (unsigned long)(bodyLength - 4)] : @"KE{?}"; break;
			case 41: item = bodyLength >= 4 ? [NSString stringWithFormat:@"N{%@,data=%lu}", W26PNotifyName(W26PBE16(body + 2)), (unsigned long)(bodyLength - 4 - body[1])] : @"N{?}"; break;
			case 39: item = bodyLength >= 1 ? [NSString stringWithFormat:@"AUTH{method=%u,%lu bytes}", body[0], (unsigned long)bodyLength] : @"AUTH{?}"; break;
			case 46:
			case 53:
				// SK/SKF: the first inner payload type is in the generic header, the rest is ciphertext.
				item = [NSString stringWithFormat:@"%@{inner=%@,%lu bytes}", W26PPayloadName(next), W26PPayloadName(following), (unsigned long)bodyLength];
				following = 0;
				break;
			default: item = [NSString stringWithFormat:@"%@(%lu)", W26PPayloadName(next), (unsigned long)bodyLength]; break;
		}
		[payloads addObject:item];
		next = following;
		offset += length;
	}
	[out appendFormat:@" payloads=[%@]", [payloads componentsJoinedByString:@" "]];
	return out;
}
