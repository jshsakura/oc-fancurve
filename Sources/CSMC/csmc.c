#include "csmc.h"
#include <string.h>

// AppleSMC user client: selector 2, 80-byte struct in and out.
typedef struct {
    uint32_t key;
    uint8_t vers[8];
    uint8_t plimit[16];
    uint32_t size, type;
    uint8_t attr, pad[3];
    uint8_t result, status, command;
    uint32_t index;
    uint8_t bytes[32];
} smc_msg_t;
_Static_assert(sizeof(smc_msg_t) == 80, "AppleSMC expects an 80-byte struct");

enum { CMD_READ = 5, CMD_WRITE = 6, CMD_KEY_AT = 8, CMD_INFO = 9 };

static int call(io_connect_t c, const smc_msg_t *in, smc_msg_t *out) {
    size_t n = sizeof *out;
    memset(out, 0, sizeof *out);
    kern_return_t kr = IOConnectCallStructMethod(c, 2, in, sizeof *in, out, &n);
    return kr ? kr : out->result;
}

kern_return_t smc_open(io_connect_t *conn) {
    io_service_t s = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (!s) return kIOReturnNoDevice;
    kern_return_t kr = IOServiceOpen(s, mach_task_self(), 0, conn);
    IOObjectRelease(s);
    return kr;
}

void smc_close(io_connect_t conn) { IOServiceClose(conn); }

int smc_info(io_connect_t c, uint32_t key, smc_info_t *info) {
    smc_msg_t in = {.key = key, .command = CMD_INFO}, out;
    int r = call(c, &in, &out);
    if (r) return r;
    *info = (smc_info_t){out.size, out.type, out.attr};
    return out.size > 32 ? kIOReturnOverrun : 0;
}

int smc_read(io_connect_t c, uint32_t key, const smc_info_t *info, uint8_t buf[32]) {
    smc_msg_t in = {.key = key, .size = info->size, .command = CMD_READ}, out;
    int r = call(c, &in, &out);
    if (!r) memcpy(buf, out.bytes, 32);
    return r;
}

int smc_write(io_connect_t c, uint32_t key, const smc_info_t *info, const uint8_t buf[32]) {
    smc_msg_t in = {.key = key, .size = info->size, .command = CMD_WRITE}, out;
    memcpy(in.bytes, buf, info->size);
    return call(c, &in, &out);
}

int smc_key_at(io_connect_t c, uint32_t index, uint32_t *key) {
    smc_msg_t in = {.command = CMD_KEY_AT, .index = index}, out;
    int r = call(c, &in, &out);
    if (!r) *key = out.key;
    return r;
}
