#include "sdkconfig.h"
#if CONFIG_BT_ENABLED && CONFIG_BT_NIMBLE_ENABLED && CONFIG_BOOST_TPMS_BLE_ENABLED
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/idf_additions.h"
#include "freertos/queue.h"
#include "freertos/task.h"
#include "host/ble_gap.h"
#include "host/ble_hs.h"
#include "host/ble_hs_mbuf.h"
#include "os/os_mbuf.h"
#include "boost_ble_ota.h"
#include "boost_ota.h"

enum { BEGIN = 1, DATA, END, ABORT };
enum { ACK = 0, SUCCESS, ERROR_REPLY };
enum { WINDOW = 8192, MAX_PACKET = 244, QUEUE_DEPTH = 64 };
typedef struct {
    uint16_t len;
    uint8_t bytes[MAX_PACKET];
} packet_t;

// Single companion. Host resets the persistent queue only on a new BEGIN.
// Keeping it alive makes a racing last packet safe even after timeout.
static QueueHandle_t s_packets;
static uint16_t s_conn, s_attr;
static atomic_bool s_busy, s_disconnected;
static atomic_int s_cancel;

bool boost_ble_ota_busy(void)
{
    return atomic_load(&s_busy);
}

bool boost_ble_ota_cancelled(void)
{
    return atomic_load(&s_cancel) != ESP_OK;
}

void boost_ble_ota_disconnect(uint16_t conn)
{
    if (boost_ble_ota_busy() && conn == s_conn) {
        atomic_store(&s_disconnected, true);
        atomic_store(&s_cancel, ESP_ERR_INVALID_STATE);
    }
}

void boost_ble_ota_schedule_failed(void)
{
    atomic_store(&s_busy, false);
}

int boost_ble_ota_access(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt,
                         bool *start_worker)
{
    *start_worker = false;
    if (ctxt->op != BLE_GATT_ACCESS_OP_WRITE_CHR) return BLE_ATT_ERR_UNLIKELY;
    packet_t packet;
    packet.len = OS_MBUF_PKTLEN(ctxt->om);
    if (!packet.len || packet.len > MAX_PACKET ||
        os_mbuf_copydata(ctxt->om, 0, packet.len, packet.bytes) != 0) {
        if (boost_ble_ota_busy() && conn == s_conn) atomic_store(&s_cancel, ESP_ERR_INVALID_SIZE);
        return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    }
    if (!boost_ble_ota_busy()) {
        if (packet.bytes[0] != BEGIN || packet.len != 37) return BLE_ATT_ERR_UNLIKELY;
        struct ble_gap_conn_desc peer;
        if (ble_gap_conn_find(conn, &peer) != 0 ||
            !peer.sec_state.encrypted || !peer.sec_state.bonded) {
            return BLE_ATT_ERR_INSUFFICIENT_AUTHEN;
        }
        if (!s_packets) {
            s_packets = xQueueCreateWithCaps(QUEUE_DEPTH, sizeof(packet_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
            if (!s_packets) return BLE_ATT_ERR_INSUFFICIENT_RES;
        }
        xQueueReset(s_packets);
        s_conn = conn;
        s_attr = attr;
        atomic_store(&s_disconnected, false);
        atomic_store(&s_cancel, ESP_OK);
        atomic_store(&s_busy, true);
        *start_worker = true;
    } else if (conn != s_conn) {
        return BLE_ATT_ERR_UNLIKELY;
    }
    if (packet.bytes[0] == ABORT) {
        atomic_store(&s_cancel, ESP_ERR_INVALID_STATE);
        return 0;
    }
    // Write Commands have no ATT response. Abort on overrun.
    if (xQueueSend(s_packets, &packet, 0) != pdTRUE) atomic_store(&s_cancel, ESP_ERR_NO_MEM);
    return 0;
}

// ESP32-S3 native byte order is little endian. Fields are unaligned.
static uint32_t read_u32(const uint8_t *p)
{
    uint32_t v;
    memcpy(&v, p, sizeof(v));
    return v;
}

static bool notify(uint8_t type, uint32_t value)
{
    uint8_t msg[5] = { type };
    memcpy(msg + 1, &value, sizeof(value));
    for (int i = 0; i < 5 && !atomic_load(&s_disconnected); ++i) {
        struct os_mbuf *om = ble_hs_mbuf_from_flat(msg, sizeof(msg));
        if (om && ble_gatts_notify_custom(s_conn, s_attr, om) == 0) return true;
        vTaskDelay(pdMS_TO_TICKS(20));
    }
    return false;
}

static void tune_link(void)
{
    // Best effort. Older peers may keep their defaults.
    const struct ble_gap_upd_params params = {
        .itvl_min = 12, .itvl_max = 24, .latency = 0, .supervision_timeout = 400,
    };
    int interval = ble_gap_update_params(s_conn, &params);
    int length = ble_gap_set_data_len(s_conn, 251, 2120);
    int phy = ble_gap_set_prefered_le_phy(s_conn, BLE_GAP_LE_PHY_2M_MASK, BLE_GAP_LE_PHY_2M_MASK, 0);
    ESP_LOGI("ble_ota", "link requests: interval=%d data length=%d PHY=%d", interval, length, phy);
}

static esp_err_t receive(packet_t *packet)
{
    TickType_t start = xTaskGetTickCount();
    while (xTaskGetTickCount() - start < pdMS_TO_TICKS(30000)) {
        int cancel = atomic_load(&s_cancel);
        if (cancel) return cancel;
        if (xQueueReceive(s_packets, packet, pdMS_TO_TICKS(100)) == pdTRUE) {
            return atomic_load(&s_cancel);
        }
    }
    return ESP_ERR_TIMEOUT;
}

static esp_err_t transfer(uint8_t *window)
{
    packet_t packet;
    esp_err_t err = receive(&packet);
    if (err != ESP_OK) return err;
    uint32_t size = read_u32(packet.bytes + 1);
    if (!size) return ESP_ERR_INVALID_SIZE;
    tune_link();
    err = boost_ota_begin(size, packet.bytes + 5);
    if (err != ESP_OK) return err;

    // Measure from ACK(0) through verification and boot selection. Exclude
    // the user's confirmation delay, radio setup and reboot grace period.
    const int64_t start_us = esp_timer_get_time();
    uint32_t offset = 0;
    while ((err = atomic_load(&s_cancel)) == ESP_OK) {
        if (!notify(ACK, offset)) {
            err = ESP_FAIL;
            break;
        }
        if (offset == size) {
            err = receive(&packet);
            if (err != ESP_OK) break;
            if (packet.len != 1 || packet.bytes[0] != END) {
                err = ESP_ERR_INVALID_ARG;
                break;
            }
            err = boost_ota_finish(); // consumes the session on all paths
            if (err != ESP_OK) return err;
            const int64_t elapsed_us = esp_timer_get_time() - start_us;
            ESP_LOGI("ble_ota", "installed %u bytes in %lld ms (%lld B/s)",
                     (unsigned)size, (long long)(elapsed_us / 1000),
                     elapsed_us > 0 ? (long long)size * 1000000 / elapsed_us : 0LL);
            notify(SUCCESS, size);
            vTaskDelay(pdMS_TO_TICKS(1000));
            esp_restart();
        }
        size_t target = size - offset < WINDOW ? size - offset : WINDOW;
        size_t used = 0;
        while (used < target) {
            err = receive(&packet);
            if (err != ESP_OK) goto abort;
            if (packet.len <= 5 || packet.bytes[0] != DATA ||
                read_u32(packet.bytes + 1) != offset + used ||
                packet.len - 5u > target - used) {
                err = ESP_ERR_INVALID_ARG;
                goto abort;
            }
            memcpy(window + used, packet.bytes + 5, packet.len - 5);
            used += packet.len - 5;
        }
        err = boost_ota_write(window, used);
        if (err != ESP_OK) break;
        offset += used;
    }
abort:
    boost_ota_abort();
    return err;
}

void boost_ble_ota_worker(void)
{
    uint8_t *window = heap_caps_malloc(WINDOW, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    esp_err_t err = window ? transfer(window) : ESP_ERR_NO_MEM;
    free(window);
    ESP_LOGW("ble_ota", "transfer stopped: %s", esp_err_to_name(err));
    notify(ERROR_REPLY, (uint32_t)err);
    atomic_store(&s_busy, false);
}
#endif
