#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <sys/types.h>

// Temperature sensors (AppleSMC, read-only).
bool perch_smc_open(void);
uint32_t perch_smc_key_count(void);
typedef enum {
    kPerchNotTemperature = 0,
    kPerchFloat,        // Apple silicon, and Intel Macs with a T2 chip
    kPerchFixedPoint,   // other Intel Macs: signed, 8 bits after the point
} PerchSensorFormat;
/// Returns the key at `index`, or 0. `format` says how to read it, if it is a temperature at all.
uint32_t perch_smc_key_at(uint32_t index, PerchSensorFormat *format);
bool perch_smc_read_temperature(uint32_t key, PerchSensorFormat format, float *celsius);

// Total bytes through the physical network interfaces since boot.
void perch_net_bytes(uint64_t *received, uint64_t *sent);

// Memory footprint of a process, 0 when not readable.
uint64_t perch_footprint(pid_t pid);
/// The app that a helper process belongs to (itself when unknown).
pid_t perch_responsible_pid(pid_t pid);

// System switches. Those that return bool report success.
bool perch_dark_mode_get(void);
bool perch_dark_mode_set(bool on);
/// Light during the day, dark at night.
bool perch_auto_appearance_get(void);
bool perch_auto_appearance_set(bool on);
/// AppKit's numbers: 0 red, 1 orange, 2 yellow, 3 green, 4 blue, 5 purple, 6 pink, -1 graphite, -2 multicolor.
long perch_accent_get(void);
bool perch_accent_set(long key);
/// As above for 0 to 6, then 7 brown, 8 graphite, -1 to follow the theme color, -2 a custom color.
long perch_highlight_get(void);
bool perch_highlight_set(long key);
bool perch_fkeys_get(void);
bool perch_fkeys_set(bool on);
bool perch_lock_available(void);
bool perch_lock_screen(void);
