#include "CPerch.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <libproc.h>
#include <net/if.h>
#include <net/route.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/sysctl.h>

#pragma mark - SMC

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } SMCVersion;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } SMCLimits;
typedef struct { uint32_t size, type; uint8_t attributes; } SMCInfo;
typedef struct {
    uint32_t key; SMCVersion version; SMCLimits limits; SMCInfo info;
    uint8_t result, status, command; uint32_t index; uint8_t bytes[32];
} SMCMessage;

enum { kReadValue = 5, kKeyAtIndex = 8, kKeyInfo = 9 };
static io_connect_t smc;

static bool smc_call(SMCMessage *in, SMCMessage *out) {
    size_t size = sizeof(*out);
    return IOConnectCallStructMethod(smc, 2, in, sizeof(*in), out, &size) == KERN_SUCCESS && out->result == 0;
}

bool perch_smc_open(void) {
    if (smc) return true;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return false;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &smc);
    IOObjectRelease(service);
    return kr == KERN_SUCCESS;
}

static bool smc_info(uint32_t key, SMCInfo *info) {
    SMCMessage in = {0}, out = {0};
    in.key = key; in.command = kKeyInfo;
    if (!smc_call(&in, &out)) return false;
    *info = out.info;
    return true;
}

static bool smc_bytes(uint32_t key, SMCInfo info, uint8_t bytes[32]) {
    SMCMessage in = {0}, out = {0};
    in.key = key; in.info.size = info.size; in.command = kReadValue;
    if (!smc_call(&in, &out)) return false;
    memcpy(bytes, out.bytes, 32);
    return true;
}

uint32_t perch_smc_key_count(void) {
    SMCInfo info; uint8_t b[32];
    if (!smc_info('#KEY', &info) || !smc_bytes('#KEY', info, b)) return 0;
    return (uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3];
}

uint32_t perch_smc_key_at(uint32_t index, PerchSensorFormat *format) {
    SMCMessage in = {0}, out = {0};
    in.command = kKeyAtIndex; in.index = index;
    *format = kPerchNotTemperature;
    if (!smc_call(&in, &out)) return 0;
    if ((out.key >> 24) != 'T') return out.key;
    SMCInfo info;
    if (smc_info(out.key, &info)) {
        if (info.type == 'flt ' && info.size == 4) *format = kPerchFloat;
        if (info.type == 'sp78' && info.size == 2) *format = kPerchFixedPoint;
    }
    return out.key;
}

bool perch_smc_read_temperature(uint32_t key, PerchSensorFormat format, float *celsius) {
    uint8_t b[32];
    SMCInfo info = { .size = format == kPerchFloat ? 4 : 2 };
    if (format == kPerchNotTemperature || !smc_bytes(key, info, b)) return false;
    if (format == kPerchFloat) memcpy(celsius, b, 4);
    else *celsius = (int16_t)((uint16_t)b[0] << 8 | b[1]) / 256.0f;
    return true;
}

#pragma mark - Network

void perch_net_bytes(uint64_t *received, uint64_t *sent) {
    *received = *sent = 0;
    int mib[] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0 };
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0) return;
    len += len / 4;
    char *buf = malloc(len);
    if (!buf) return;
    if (sysctl(mib, 6, buf, &len, NULL, 0) == 0) {
        for (char *p = buf; p < buf + len;) {
            struct if_msghdr *header = (struct if_msghdr *)p;
            if (header->ifm_msglen == 0) break;
            if (header->ifm_type == RTM_IFINFO2) {
                struct if_msghdr2 *m = (struct if_msghdr2 *)p;
                char name[IF_NAMESIZE] = "";
                // Only en*: VPN and bridge interfaces would count the same bytes twice.
                if (if_indextoname(m->ifm_index, name) && strncmp(name, "en", 2) == 0) {
                    *received += m->ifm_data.ifi_ibytes;
                    *sent += m->ifm_data.ifi_obytes;
                }
            }
            p += header->ifm_msglen;
        }
    }
    free(buf);
}

#pragma mark - Processes

uint64_t perch_footprint(pid_t pid) {
    struct rusage_info_v4 info;
    if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&info) != 0) return 0;
    return info.ri_phys_footprint;
}

static void *lookup(const char *image, const char *symbol) {
    if (image) dlopen(image, RTLD_LAZY);
    return dlsym(RTLD_DEFAULT, symbol);
}

pid_t perch_responsible_pid(pid_t pid) {
    static pid_t (*fn)(pid_t);
    if (!fn) fn = lookup(NULL, "responsibility_get_pid_responsible_for_pid");
    pid_t owner = fn ? fn(pid) : pid;
    return owner > 0 ? owner : pid;
}

#pragma mark - Switches
// macOS has no public API for these; every symbol is looked up at run time so a
// future release that drops one makes that switch fail instead of the whole app.

#define SKYLIGHT "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
#define LOGIN "/System/Library/PrivateFrameworks/login.framework/login"

bool perch_dark_mode_get(void) {
    bool (*fn)(void) = lookup(SKYLIGHT, "SLSGetAppearanceThemeLegacy");
    return fn && fn();
}
bool perch_dark_mode_set(bool on) {
    void (*fn)(bool) = lookup(SKYLIGHT, "SLSSetAppearanceThemeLegacy");
    if (!fn) return false;
    fn(on);
    return true;
}

bool perch_auto_appearance_get(void) {
    bool (*fn)(void) = lookup(SKYLIGHT, "SLSGetAppearanceThemeSwitchesAutomatically");
    return fn && fn();
}
bool perch_auto_appearance_set(bool on) {
    void (*fn)(bool) = lookup(SKYLIGHT, "SLSSetAppearanceThemeSwitchesAutomatically");
    if (!fn) return false;
    fn(on);
    return true;
}

// AppKit's own setters: they save the preference and tell every running app.
long perch_accent_get(void) {
    long (*fn)(void) = lookup(NULL, "NSColorGetUserAccentColor");
    return fn ? fn() : -2;
}
bool perch_accent_set(long key) {
    void (*fn)(long, bool) = lookup(NULL, "NSColorSetUserAccentColor");
    if (!fn) return false;
    fn(key, true);
    return true;
}
long perch_highlight_get(void) {
    // Also hands back the NSColor of a custom choice, which Perch doesn't need.
    void *custom = NULL;
    long (*fn)(void **) = lookup(NULL, "NSColorGetUserHighlightColor");
    return fn ? fn(&custom) : -1;
}
bool perch_highlight_set(long key) {
    void (*fn)(long, void *, bool) = lookup(NULL, "NSColorSetUserHighlightColor");
    if (!fn) return false;
    fn(key, NULL, true);
    return true;
}

static io_connect_t hid_connect(void) {
    static io_connect_t c;
    if (c) return c;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"));
    if (!s) return 0;
    if (IOServiceOpen(s, mach_task_self(), 1 /* kIOHIDParamConnectType */, &c) != KERN_SUCCESS) c = 0;
    IOObjectRelease(s);
    return c;
}
bool perch_fkeys_get(void) {
    kern_return_t (*fn)(io_connect_t, CFStringRef, CFTypeRef *) = lookup(NULL, "IOHIDCopyCFTypeParameter");
    CFTypeRef value = NULL;
    int mode = 0;
    if (fn && fn(hid_connect(), CFSTR("HIDFKeyMode"), &value) == KERN_SUCCESS && value) {
        if (CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue(value, kCFNumberIntType, &mode);
        CFRelease(value);
    }
    return mode == 1;
}
bool perch_fkeys_set(bool on) {
    kern_return_t (*fn)(io_connect_t, CFStringRef, CFTypeRef) = lookup(NULL, "IOHIDSetCFTypeParameter");
    if (!fn) return false;
    int mode = on ? 1 : 0;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &mode);
    kern_return_t kr = fn(hid_connect(), CFSTR("HIDFKeyMode"), number);
    CFRelease(number);
    return kr == KERN_SUCCESS;
}

bool perch_lock_available(void) { return lookup(LOGIN, "SACLockScreenImmediate") != NULL; }
bool perch_lock_screen(void) {
    int (*fn)(void) = lookup(LOGIN, "SACLockScreenImmediate");
    return fn && fn() == 0;
}
