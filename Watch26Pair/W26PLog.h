#import <Foundation/Foundation.h>

// Debug log (W26P_DEBUG=1, set by `build.sh … debug`): every line goes to the console with the "[Watch26Pair]" prefix
// and is appended to a per-process file <process>.log in BOTH places (each capped at W26PLogFileMaxBytes, rotated
// to <process>.log.1):
//   1. /var/mobile/tmp/Watch26Pair (real system path), when the process sandbox allows it;
//   2. the first writable jbroot directory: /var/mobile/Library/Caches/Watch26Pair, else
//      /var/mobile/Library/Watch26Pair/Logs, else /var/tmp/Watch26Pair.
// The directories in use are printed to the console once ("[Watch26Pair] [log] writing log to …").
// Reading it:
//   roothide (ip15, SSH shell is inside jbroot):
//     ssh ip15 'tail -f /rootfs/private/var/mobile/tmp/Watch26Pair/nanoregistryd.log'
//     ssh ip15 'tail -f /var/mobile/Library/Caches/Watch26Pair/nanoregistryd.log'
//   rootless (ip12):
//     ssh ip12 'tail -f /var/mobile/tmp/Watch26Pair/nanoregistryd.log'
//     ssh ip12 'tail -f /var/jb/var/mobile/Library/Caches/Watch26Pair/nanoregistryd.log'
// Release builds compile the log calls away; only W26PLogAlways() lines (one per process start) remain.
#define W26PLogFileMaxBytes (1024 * 1024)

void W26PLogWrite(NSString *tag, NSString *text);
// Hex dump for advertisement payloads and other short binary blobs (never key material).
NSString *W26PHex(NSData *data);

// Variadic because ObjC message sends put bare commas in the arguments. Without W26P_DEBUG the arguments are still
// compiled (log-only variables are not "unused") but never evaluated.
#if W26P_DEBUG
#define W26PLog(tag, ...) W26PLogWrite(tag, [NSString stringWithFormat:__VA_ARGS__])
#else
#define W26PLog(tag, ...) do { if (0) W26PLogWrite(tag, [NSString stringWithFormat:__VA_ARGS__]); } while (0)
#endif

#define W26PLogAlways(tag, ...) W26PLogWrite(tag, [NSString stringWithFormat:__VA_ARGS__])
