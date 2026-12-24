#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdatomic.h>
#include <string.h>
#define CONFIG_BT_ENABLED 1
#define CONFIG_BT_NIMBLE_ENABLED 1
#define CONFIG_BOOST_TPMS_BLE_ENABLED 1
#define pdMS_TO_TICKS(ms) (ms)
typedef int esp_err_t, esp_ota_handle_t, mbedtls_sha256_context;
typedef struct { size_t size; } esp_partition_t;
enum { ESP_OK, ESP_FAIL, ESP_ERR_INVALID_STATE, ESP_ERR_INVALID_SIZE,
       ESP_ERR_TIMEOUT, ESP_ERR_OTA_VALIDATE_FAILED, OTA_WITH_SEQUENTIAL_WRITES };
static esp_partition_t slot = { 100 };
static int tick, down, up, aborts, boots, begin_error, end_error;
static bool cancelled, wifi_off, obd_off;
static void vTaskDelay(int delay) { assert(delay == 20); tick++; }
static int boost_display_touch_point_count(void) { return tick >= down && tick < up ? 2 : 0; }
static bool boost_ble_ota_cancelled(void) { return cancelled; }
static int boost_network_pause(void) { assert(!wifi_off); wifi_off = true; return ESP_OK; }
static void boost_network_resume(void) { assert(wifi_off); wifi_off = false; }
static void boost_obd_pause_for_ota(bool off) { assert(off != obd_off); obd_off = off; }
static esp_partition_t *esp_ota_get_next_update_partition(void *p) { return &slot; }
static int esp_ota_begin(const esp_partition_t *p, int mode, int *h) {
    assert(p == &slot && mode == OTA_WITH_SEQUENTIAL_WRITES);
    return begin_error;
}
static void esp_ota_abort(int h) { aborts++; }
static int esp_ota_write(int h, const void *buf, size_t n) { return ESP_OK; }
static int esp_ota_end(int h) { return end_error; }
static int esp_ota_set_boot_partition(const esp_partition_t *p) { boots++; return ESP_OK; }
// Deterministic digest stand-in to check streaming and the comparison gate.
static void mbedtls_sha256_init(int *c) { *c = 0; }
static int mbedtls_sha256_starts(int *c, int mode) { return 0; }
static int mbedtls_sha256_update(int *c, const void *buf, size_t n) { *c += n; return 0; }
static int mbedtls_sha256_finish(int *c, uint8_t *d) { memset(d, *c, 32); return 0; }
static void mbedtls_sha256_free(int *c) {}
#include "boost_ota.c"

static uint8_t digest[32];
static int begin(void) {
    assert(!wifi_off && !obd_off);
    tick = 0;
    return boost_ota_begin(4, digest);
}
int main(void) {
    assert(boost_ota_begin(101, NULL) == ESP_ERR_INVALID_SIZE);
    assert(boost_ota_begin(4, NULL) == ESP_OK);
    assert(!wifi_off && !obd_off && begin() == ESP_ERR_INVALID_STATE);
    assert(boost_ota_write("data", 5) == ESP_ERR_INVALID_SIZE);
    boost_ota_abort();
    assert(begin() == ESP_ERR_TIMEOUT);                 // no consent
    up = 10;
    assert(begin() == ESP_ERR_TIMEOUT);                 // pre-existing touch
    down = 3; up = 154;
    assert(begin() == ESP_ERR_TIMEOUT);                 // QR hold
    up = 10; cancelled = true;
    assert(begin() == ESP_ERR_TIMEOUT && tick == 0);
    cancelled = false;
    begin_error = ESP_FAIL;
    assert(begin() == ESP_FAIL);
    begin_error = ESP_OK;
    assert(begin() == ESP_OK && wifi_off && obd_off);
    assert(boost_ota_begin(4, NULL) == ESP_ERR_INVALID_STATE);
    assert(boost_ota_finish() == ESP_ERR_OTA_VALIDATE_FAILED); // incomplete
    assert(begin() == ESP_OK);
    assert(boost_ota_write("data", 4) == ESP_OK);
    assert(boost_ota_finish() == ESP_ERR_OTA_VALIDATE_FAILED); // wrong digest
    assert(aborts == 3 && boots == 0);
    memset(digest, 4, sizeof(digest));
    end_error = ESP_ERR_OTA_VALIDATE_FAILED;
    assert(begin() == ESP_OK);
    assert(boost_ota_write("data", 4) == ESP_OK);
    assert(boost_ota_finish() == end_error && boots == 0);
    end_error = ESP_OK;
    assert(begin() == ESP_OK);
    assert(boost_ota_write("da", 2) == ESP_OK && boost_ota_write("ta", 2) == ESP_OK);
    assert(boost_ota_finish() == ESP_OK && boots == 1);
    assert(wifi_off && obd_off && boost_ota_begin(4, NULL) == ESP_ERR_INVALID_STATE);
}
