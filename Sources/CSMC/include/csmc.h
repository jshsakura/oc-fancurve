#pragma once
#include <stdint.h>
#include <IOKit/IOKitLib.h>

typedef struct { uint32_t size, type; uint8_t attr; } smc_info_t;

kern_return_t smc_open(io_connect_t *conn);
void smc_close(io_connect_t conn);
// All return 0 on success, a kern_return_t, or the SMC result byte (0x84 = no such key).
int smc_info(io_connect_t conn, uint32_t key, smc_info_t *info);
int smc_read(io_connect_t conn, uint32_t key, const smc_info_t *info, uint8_t out[32]);
int smc_write(io_connect_t conn, uint32_t key, const smc_info_t *info, const uint8_t in[32]);
int smc_key_at(io_connect_t conn, uint32_t index, uint32_t *key);
