// Debug only (compiled when FMI_DEBUG=1).
//
// The Find My app decodes JSON with Swift's JSONDecoder, so hooking NSJSONSerialization sees
// nothing. Instead the NSURLSession completion handlers are wrapped; the response body is
// parsed here and the FMIP device entries (features, deviceStatus, ...) are logged.
// Coordinates, addresses and contact details are redacted.

#import <Foundation/Foundation.h>
#import "DebugNetwork.h"
#import "Log.h"

#pragma mark - JSON helpers

static BOOL FMIIsSensitiveKey(NSString *k) {
    NSString *l = k.lowercaseString;
    for (NSString *bad in @[@"latitude", @"longitude", @"altitude", @"address",
                            @"accuracy", @"email", @"phone", @"token", @"prsid",
                            @"dsid", @"owner", @"auth"]) {
        if ([l containsString:bad]) return YES;
    }
    return NO;
}

static id FMISanitize(id v) {
    if ([v isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        [(NSDictionary *)v enumerateKeysAndObjectsUsingBlock:^(id k, id obj, BOOL *stop) {
            NSString *ks = [k description];
            out[ks] = FMIIsSensitiveKey(ks) ? @"<redacted>" : FMISanitize(obj);
        }];
        return out;
    }
    if ([v isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id obj in (NSArray *)v) [out addObject:FMISanitize(obj)];
        return out;
    }
    if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]] ||
        [v isKindOfClass:[NSNull class]]) return v;
    return [v description] ?: @"nil";
}

static NSString *FMIJSONString(id obj) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:obj
                                                options:NSJSONWritingSortedKeys
                                                  error:nil];
    return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [obj description];
}

static NSMutableDictionary<NSString *, NSString *> *gSeenDevices;
static NSMutableSet<NSString *> *gSeenShapes;
static NSMutableSet<NSString *> *gSeenEndpoints;

static BOOL FMILooksLikeDevice(NSDictionary *d) {
    return d[@"deviceClass"] || d[@"features"] || d[@"deviceStatus"] || d[@"rawDeviceModel"];
}

// Logs every device in `content[]` whose contents changed since last time.
static void FMIInspectJSON(id root, NSData *raw) {
    if (![root isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *dict = root;
    id content = dict[@"content"];
    NSUInteger found = 0;
    if ([content isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)content) {
            if (![item isKindOfClass:[NSDictionary class]] || !FMILooksLikeDevice(item)) continue;
            found++;
            NSString *name = [item[@"name"] description] ?: @"?";
            NSString *key = [NSString stringWithFormat:@"%@|%@", name,
                             [item[@"deviceDisplayName"] description] ?: @""];
            NSString *json = FMIJSONString(FMISanitize(item));
            BOOL changed;
            @synchronized (gSeenDevices) {
                changed = ![gSeenDevices[key] isEqualToString:json];
                if (changed) gSeenDevices[key] = json;
            }
            if (!changed) continue;
            FMILog(@"[fmip] device '%@' class=%@ model=%@ status=%@ features=%@",
                   name, item[@"deviceClass"], item[@"rawDeviceModel"], item[@"deviceStatus"],
                   FMIJSONString(FMISanitize(item[@"features"] ?: @{})));
            FMILog(@"[fmip]  keys=%@", [[[(NSDictionary *)item allKeys]
                    sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","]);
            FMILog(@"[fmip]  full=%@", json);
        }
    }
    if (found) return;
    // Unexpected shape but mentions "AirPods": log the structure once.
    static NSData *needle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ needle = [@"AirPods" dataUsingEncoding:NSUTF8StringEncoding]; });
    if ([raw rangeOfData:needle options:0 range:NSMakeRange(0, raw.length)].location == NSNotFound) return;
    NSString *shape = [[dict.allKeys sortedArrayUsingSelector:@selector(compare:)]
                       componentsJoinedByString:@","];
    @synchronized (gSeenShapes) {
        if ([gSeenShapes containsObject:shape]) return;
        [gSeenShapes addObject:shape];
    }
    FMILog(@"[json-airpods] %lu bytes, top keys=%@", (unsigned long)raw.length, shape);
    NSString *full = FMIJSONString(FMISanitize(dict));
    if (full.length > 20000) full = [[full substringToIndex:20000] stringByAppendingString:@"...(truncated)"];
    FMILog(@"[json-airpods]  full=%@", full);
}

#pragma mark - Network

// Host + path with long digit runs (such as the account id) masked.
static NSString *FMIMaskedPath(NSURL *url) {
    NSString *path = url.path ?: @"";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"[0-9]{6,}"
                                                                        options:0 error:nil];
    path = [re stringByReplacingMatchesInString:path options:0
                                          range:NSMakeRange(0, path.length) withTemplate:@"<id>"];
    return [NSString stringWithFormat:@"%@%@", url.host ?: @"?", path];
}

static void FMIInspectResponse(NSURLRequest *req, NSData *data, NSURLResponse *resp, NSError *err) {
    NSString *ep = FMIMaskedPath(req.URL);
    NSInteger code = [resp isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)resp statusCode] : -1;
    NSString *line = [NSString stringWithFormat:@"%@ %@ -> %ld", req.HTTPMethod ?: @"GET", ep, (long)code];
    BOOL first;
    @synchronized (gSeenEndpoints) {
        first = ![gSeenEndpoints containsObject:line];
        [gSeenEndpoints addObject:line];
    }
    if (first) FMILog(@"[net] %@ (%lu bytes%@)", line, (unsigned long)data.length,
                      err ? [NSString stringWithFormat:@", err %ld", (long)err.code] : @"");
    if (data.length == 0) return;
    @try {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (json) FMIInspectJSON(json, data);
    } @catch (NSException *e) {
        FMILog(@"[fmip] exception while reading JSON: %@", e);
    }
}

%group Net

%hook NSURLSession

- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request
                            completionHandler:(void (^)(NSData *, NSURLResponse *, NSError *))completionHandler {
    if (!completionHandler) {
        FMILog(@"[net] (delegate) %@ %@", request.HTTPMethod ?: @"GET", FMIMaskedPath(request.URL));
        return %orig;
    }
    // Build the wrapper as a variable first: a block literal inside %orig(...) confuses Logos.
    void (^orig)(NSData *, NSURLResponse *, NSError *) = completionHandler;
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
        FMIInspectResponse(request, d, r, e);
        orig(d, r, e);
    };
    return %orig(request, wrapped);
}

- (NSURLSessionUploadTask *)uploadTaskWithRequest:(NSURLRequest *)request
                                         fromData:(NSData *)bodyData
                                completionHandler:(void (^)(NSData *, NSURLResponse *, NSError *))completionHandler {
    if (!completionHandler) {
        FMILog(@"[net] (delegate upload) %@ %@", request.HTTPMethod ?: @"POST", FMIMaskedPath(request.URL));
        return %orig;
    }
    void (^orig)(NSData *, NSURLResponse *, NSError *) = completionHandler;
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
        FMIInspectResponse(request, d, r, e);
        orig(d, r, e);
    };
    return %orig(request, bodyData, wrapped);
}

%end

%end

void FMIInstallNetworkHooks(void) {
    gSeenDevices = [NSMutableDictionary dictionary];
    gSeenShapes = [NSMutableSet set];
    gSeenEndpoints = [NSMutableSet set];
    %init(Net);
}
