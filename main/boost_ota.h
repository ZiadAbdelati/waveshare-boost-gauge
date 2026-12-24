#pragma once

#include <stddef.h>
#include <stdint.h>
#include "esp_err.h"

/* One writer across HTTP and BLE. Only the task that successfully began
 * the transfer may write, abort or finish. Finish always consumes it.
 * HTTP supplies NULL. BLE supplies a 32-byte SHA-256 and requires consent. */
esp_err_t boost_ota_begin(size_t size, const uint8_t *sha256);
esp_err_t boost_ota_write(const void *buf, size_t len);
esp_err_t boost_ota_finish(void);
void boost_ota_abort(void);
