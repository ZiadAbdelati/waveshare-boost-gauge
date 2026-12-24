#pragma once
#include <stdbool.h>
#include <stdint.h>
#include "host/ble_gatt.h"

// Driver task only, before advertising. NULL leaves full OTA available.
const char *boost_ble_ota_source_sha256(void);

// NimBLE host enqueues packets. The companion driver owns all flash calls.
int boost_ble_ota_access(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt,
                         bool *start_worker);
void boost_ble_ota_disconnect(uint16_t conn);
bool boost_ble_ota_busy(void);
bool boost_ble_ota_cancelled(void);
void boost_ble_ota_worker(void);
void boost_ble_ota_schedule_failed(void);
