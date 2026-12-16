// Research instrument: interposes IOKit HID report calls in a copy of Ulanzi Studio and logs raw reports.
// See docs/reverse-engineering.md step 4. Not part of the app.
#include <IOKit/hid/IOHIDDevice.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static FILE *out;

static void logbytes(const char *tag, IOHIDReportType type, CFIndex id, const uint8_t *b, CFIndex n) {
    pthread_mutex_lock(&lock);
    if (!out) { const char *p = getenv("HIDLOG_FILE"); out = fopen(p ? p : "/tmp/iokitlog.txt", "a"); }
    struct timespec ts; clock_gettime(CLOCK_REALTIME, &ts);
    fprintf(out, "%ld.%03ld %s type=%d id=%ld len=%ld:", (long)ts.tv_sec, ts.tv_nsec / 1000000, tag, (int)type, (long)id, (long)n);
    for (CFIndex i = 0; i < n && i < 1100; i++) fprintf(out, " %02x", b[i]);
    fputc('\n', out); fflush(out);
    pthread_mutex_unlock(&lock);
}

static IOReturn my_set(IOHIDDeviceRef d, IOHIDReportType t, CFIndex id, const uint8_t *r, CFIndex n) {
    logbytes("W", t, id, r, n); return IOHIDDeviceSetReport(d, t, id, r, n);
}
static IOReturn my_set_cb(IOHIDDeviceRef d, IOHIDReportType t, CFIndex id, const uint8_t *r, CFIndex n,
                          CFTimeInterval to, IOHIDReportCallback cb, void *ctx) {
    logbytes("W", t, id, r, n); return IOHIDDeviceSetReportWithCallback(d, t, id, r, n, to, cb, ctx);
}

#define MAX_CB 16
static struct { IOHIDReportCallback cb; void *ctx; } slots[MAX_CB];
static int nslots;
static void relay(void *ctx, IOReturn res, void *sender, IOHIDReportType t, uint32_t id, uint8_t *r, CFIndex n) {
    long i = (long)ctx;
    logbytes("R", t, id, r, n);
    slots[i].cb(slots[i].ctx, res, sender, t, id, r, n);
}
static void my_register(IOHIDDeviceRef d, uint8_t *r, CFIndex n, IOHIDReportCallback cb, void *ctx) {
    pthread_mutex_lock(&lock);
    long i = nslots < MAX_CB ? nslots++ : -1;
    if (i >= 0) { slots[i].cb = cb; slots[i].ctx = ctx; }
    pthread_mutex_unlock(&lock);
    if (i < 0 || !cb) { IOHIDDeviceRegisterInputReportCallback(d, r, n, cb, ctx); return; }
    IOHIDDeviceRegisterInputReportCallback(d, r, n, relay, (void *)i);
}

#define INTERPOSE(rep, orig) \
    __attribute__((used)) static struct { const void *r; const void *o; } _i_##orig \
    __attribute__((section("__DATA,__interpose"))) = { (const void *)rep, (const void *)orig }
INTERPOSE(my_set, IOHIDDeviceSetReport);
INTERPOSE(my_set_cb, IOHIDDeviceSetReportWithCallback);
INTERPOSE(my_register, IOHIDDeviceRegisterInputReportCallback);
