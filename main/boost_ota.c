#include "boost_ota.h"

#include <stdatomic.h>
#include <string.h>
#include "boost_display.h"
#include "boost_network.h"
#include "boost_obd.h"
#include "esp_ota_ops.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "mbedtls/sha256.h"
#if CONFIG_BT_ENABLED && CONFIG_BT_NIMBLE_ENABLED && CONFIG_BOOST_TPMS_BLE_ENABLED
#include "boost_ble_ota.h"
#endif

static atomic_flag s_busy = ATOMIC_FLAG_INIT;
static const esp_partition_t *s_partition;
static esp_ota_handle_t s_handle;
static size_t s_remaining;
static bool s_ble;
static uint8_t s_expected[32];
static mbedtls_sha256_context s_sha;

/* Just Works encryption doesn't establish the owner's intent. Require
 * a fresh tap and release, never a held touch or the 3 s QR gesture. */
static bool confirm_install(void)
{
    bool armed = false;
    int down = -1;
    for (int tick = 0; tick < 750; ++tick) {
#if CONFIG_BT_ENABLED && CONFIG_BT_NIMBLE_ENABLED && CONFIG_BOOST_TPMS_BLE_ENABLED
        if (boost_ble_ota_cancelled()) return false;
#endif
        uint32_t points = boost_display_touch_point_count();
        if (points == 0) {
            if (down >= 0 && tick - down < 50) return true;
            armed = true;
            down = -1;
        } else if (armed && points >= 2 && down < 0) {
            down = tick;
        }
        vTaskDelay(pdMS_TO_TICKS(20));
    }
    return false;
}

static void release_writer(bool rebooting)
{
    if (s_ble) {
        mbedtls_sha256_free(&s_sha);
        if (rebooting) return;  /* Keep exclusive ownership until esp_restart. */
        boost_network_resume();
        boost_obd_pause_for_ota(false);
    }
    atomic_flag_clear(&s_busy);
}

esp_err_t boost_ota_begin(size_t size, const uint8_t *sha256)
{
    if (atomic_flag_test_and_set(&s_busy)) return ESP_ERR_INVALID_STATE;
    s_partition = esp_ota_get_next_update_partition(NULL);
    if (!s_partition || !size || size > s_partition->size) {
        atomic_flag_clear(&s_busy);
        return ESP_ERR_INVALID_SIZE;
    }
    s_ble = sha256 != NULL;
    if (s_ble) {
        if (!confirm_install()) {
            atomic_flag_clear(&s_busy);
            return ESP_ERR_TIMEOUT;
        }
        esp_err_t err = boost_network_pause();
        if (err != ESP_OK) {
            atomic_flag_clear(&s_busy);
            return err;
        }
        boost_obd_pause_for_ota(true);
        memcpy(s_expected, sha256, sizeof(s_expected));
        mbedtls_sha256_init(&s_sha);
        if (mbedtls_sha256_starts(&s_sha, 0) != 0) {
            release_writer(false);
            return ESP_FAIL;
        }
    }
    s_remaining = size;
    /* Erase as we stream to avoid a multi-second erase before the first ACK. */
    esp_err_t err = esp_ota_begin(s_partition, OTA_WITH_SEQUENTIAL_WRITES, &s_handle);
    if (err != ESP_OK) release_writer(false);
    return err;
}

esp_err_t boost_ota_write(const void *buf, size_t len)
{
    if (!len || len > s_remaining) return ESP_ERR_INVALID_SIZE;
    if (s_ble && mbedtls_sha256_update(&s_sha, buf, len) != 0) return ESP_FAIL;
    esp_err_t err = esp_ota_write(s_handle, buf, len);
    if (err == ESP_OK) s_remaining -= len;
    return err;
}

void boost_ota_abort(void)
{
    esp_ota_abort(s_handle);
    release_writer(false);
}

esp_err_t boost_ota_finish(void)
{
    uint8_t digest[32];
    if (s_remaining || (s_ble && (mbedtls_sha256_finish(&s_sha, digest) != 0 ||
                                  memcmp(digest, s_expected, sizeof(digest)) != 0))) {
        boost_ota_abort();
        return ESP_ERR_OTA_VALIDATE_FAILED;
    }
    esp_err_t err = esp_ota_end(s_handle);
    if (err == ESP_OK) err = esp_ota_set_boot_partition(s_partition);
    release_writer(err == ESP_OK);
    return err;
}
