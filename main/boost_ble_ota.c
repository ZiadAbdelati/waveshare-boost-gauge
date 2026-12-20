#include "sdkconfig.h"
#if CONFIG_BT_ENABLED && CONFIG_BT_NIMBLE_ENABLED && CONFIG_BOOST_TPMS_BLE_ENABLED
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_image_format.h"
#include "esp_ota_ops.h"
#include "mbedtls/sha256.h"
#include "miniz.h"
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

// The running slot is immutable for this boot. Hash the actual .bin, including
// its embedded validation hash but excluding erased space after the image.
// esp_partition_get_sha256 returns the embedded digest for hashed apps.
static const esp_partition_t *s_base;
static uint32_t s_base_len;
static uint8_t s_base_digest[32];

const char *boost_ble_ota_source_sha256(void)
{
    static char hex[65];
    if (s_base) return hex;
    const esp_partition_t *running = esp_ota_get_running_partition();
    if (!running) return NULL;
    const esp_partition_pos_t pos = { .offset = running->address, .size = running->size };
    esp_image_metadata_t meta = {0};
    if (esp_image_get_metadata(&pos, &meta) != ESP_OK || !meta.image.hash_appended ||
        !meta.image_len || meta.image_len > running->size) return NULL;

    const size_t chunk = 8192;
    uint8_t *buf = heap_caps_malloc(chunk, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!buf) return NULL;
    mbedtls_sha256_context sha;
    mbedtls_sha256_init(&sha);
    bool ok = mbedtls_sha256_starts(&sha, 0) == 0;
    for (size_t at = 0; ok && at < meta.image_len; at += chunk) {
        size_t n = meta.image_len - at;
        if (n > chunk) n = chunk;
        ok = esp_partition_read(running, at, buf, n) == ESP_OK &&
             mbedtls_sha256_update(&sha, buf, n) == 0;
        if ((at + n) % (128 * 1024) == 0) vTaskDelay(1);
    }
    ok = ok && mbedtls_sha256_finish(&sha, s_base_digest) == 0;
    mbedtls_sha256_free(&sha);
    free(buf);
    if (!ok) return NULL;
    static const char digits[] = "0123456789abcdef";
    for (size_t i = 0; i < sizeof(s_base_digest); ++i) {
        hex[2*i] = digits[s_base_digest[i] >> 4];
        hex[2*i+1] = digits[s_base_digest[i] & 15];
    }
    s_base_len = meta.image_len;
    s_base = running;
    return hex;
}

static bool boost_delta_matches(const uint8_t *digest)
{
    return s_base && memcmp(digest, s_base_digest, sizeof(s_base_digest)) == 0;
}

static bool boost_delta_read(uint32_t offset, uint8_t *dest, size_t len)
{
    return s_base && offset <= s_base_len && len <= s_base_len - offset &&
           esp_partition_read(s_base, offset, dest, len) == ESP_OK;
}

enum { BEGIN = 1, DATA, END, ABORT, BEGIN_V2, DEFLATE_LAST, RAW_LAST, BEGIN_DELTA, DELTA_LAST };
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
        bool full = (packet.bytes[0] == BEGIN || packet.bytes[0] == BEGIN_V2) && packet.len == 37;
        bool patch = packet.bytes[0] == BEGIN_DELTA && packet.len == 69;
        if (!full && !patch) return BLE_ATT_ERR_UNLIKELY;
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
    // Request 15 ms with zero peripheral latency. The central can choose
    // a slower interval. GAP events report the resulting link parameters.
    const struct ble_gap_upd_params params = {
        .itvl_min = 12, .itvl_max = 12, .latency = 0, .supervision_timeout = 600,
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

// The second block arrives in s_packets while the driver flashes the first.
// At the minimum v2 payload of 132 bytes, even a raw block fits in 63 packets.
_Static_assert((WINDOW + 131) / 132 <= QUEUE_DEPTH, "v2 credit exceeds queue");
typedef struct {
    tinfl_decompressor inflater;
    uint8_t decoded[WINDOW];
} decoder_t;

static bool unpack(decoder_t *decoder, const uint8_t *src, size_t len, size_t target)
{
    size_t consumed = len, produced = target;
    tinfl_init(&decoder->inflater);
    tinfl_status status = tinfl_decompress(&decoder->inflater, src, &consumed,
        decoder->decoded, decoder->decoded, &produced, TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF);
    return status == TINFL_STATUS_DONE && consumed == len && produced == target;
}

static esp_err_t transfer(uint8_t *window, decoder_t **workspace)
{
    packet_t packet;
    esp_err_t err = receive(&packet);
    if (err != ESP_OK) return err;
    uint32_t size = read_u32(packet.bytes + 1);
    if (!size) return ESP_ERR_INVALID_SIZE;
    const bool delta = packet.bytes[0] == BEGIN_DELTA;
    if (delta && !boost_delta_matches(packet.bytes + 37)) return ESP_ERR_INVALID_ARG;
    const bool fast = delta || packet.bytes[0] == BEGIN_V2;
    if (fast) {
        *workspace = heap_caps_malloc(sizeof(decoder_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!*workspace) return ESP_ERR_NO_MEM;
    }
    err = boost_ota_begin(size, packet.bytes + 5);
    if (err != ESP_OK) return err;
    tune_link();

    // Measure ACK(0) through verification and boot selection. Flash time
    // includes hashing and erase. Reception can overlap it in v2.
    const int64_t start_us = esp_timer_get_time();
    int64_t flash_us = 0, decode_us = 0;
    uint32_t wire = 0, offset = 0, patches = 0;
    if ((err = atomic_load(&s_cancel)) != ESP_OK) goto abort;
    if (!notify(ACK, 0)) { err = ESP_FAIL; goto abort; }
    while (offset < size) {
        const size_t target = size - offset < WINDOW ? size - offset : WINDOW;
        size_t used = 0;
        const uint8_t *out = window;
        for (;;) {
            err = receive(&packet);
            if (err != ESP_OK) goto abort;
            uint8_t op = packet.bytes[0];
            if (packet.len <= 5 || read_u32(packet.bytes + 1) != offset + used ||
                packet.len - 5u > target - used) {
                err = ESP_ERR_INVALID_ARG;
                goto abort;
            }
            memcpy(window + used, packet.bytes + 5, packet.len - 5);
            used += packet.len - 5;
            if (op == DATA) {
                if (used < target) continue;
                if (!fast) break;
            } else if (fast && op == RAW_LAST && used == target) {
                break;
            } else if (fast && used < target && (op == DEFLATE_LAST ||
                       (delta && op == DELTA_LAST && used > 4))) {
                int64_t before = esp_timer_get_time();
                const size_t prefix = op == DELTA_LAST ? 4 : 0;
                if (!unpack(*workspace, window + prefix, used - prefix, target)) {
                    err = ESP_ERR_INVALID_ARG;
                    goto abort;
                }
                if (op == DELTA_LAST) {
                    // Reuse the encoded buffer once the XOR mask is decoded.
                    if (!boost_delta_read(read_u32(window), window, target)) {
                        err = ESP_ERR_INVALID_ARG;
                        goto abort;
                    }
                    for (size_t i = 0; i < target; ++i) (*workspace)->decoded[i] ^= window[i];
                    ++patches;
                }
                decode_us += esp_timer_get_time() - before;
                out = (*workspace)->decoded;
                break;
            }
            err = ESP_ERR_INVALID_ARG;
            goto abort;
        }
        wire += used;
        const uint32_t next = offset + target;
        // A v2 intermediate ACK grants one block of credit. EOF always
        // confirms a completed flash write, as do all legacy ACKs.
        const bool early = fast && next < size;
        if ((err = atomic_load(&s_cancel)) != ESP_OK) goto abort;
        if (early && !notify(ACK, next)) { err = ESP_FAIL; goto abort; }
        const int64_t before = esp_timer_get_time();
        err = boost_ota_write(out, target);
        flash_us += esp_timer_get_time() - before;
        if (err != ESP_OK) goto abort;
        if ((err = atomic_load(&s_cancel)) != ESP_OK) goto abort;
        if (!early && !notify(ACK, next)) { err = ESP_FAIL; goto abort; }
        offset = next;
    }
    err = receive(&packet);
    if (err != ESP_OK) goto abort;
    if (packet.len != 1 || packet.bytes[0] != END) {
        err = ESP_ERR_INVALID_ARG;
        goto abort;
    }
    err = boost_ota_finish(); // consumes the session on all paths
    if (err != ESP_OK) return err;
    const int64_t elapsed_us = esp_timer_get_time() - start_us;
    notify(SUCCESS, size);
    ESP_LOGI("ble_ota", "installed %u bytes in %lld ms (%lld B/s)",
             (unsigned)size, (long long)(elapsed_us / 1000),
             elapsed_us > 0 ? (long long)size * 1000000 / elapsed_us : 0LL);
    ESP_LOGI("ble_ota", "v%d payload=%u delta_blocks=%u decode=%lld ms flash=%lld ms", fast ? 2 : 1,
             (unsigned)wire, (unsigned)patches, (long long)(decode_us / 1000), (long long)(flash_us / 1000));
    vTaskDelay(pdMS_TO_TICKS(1000));
    esp_restart();
abort:
    boost_ota_abort();
    return err;
}

void boost_ble_ota_worker(void)
{
    uint8_t *window = heap_caps_malloc(WINDOW, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    decoder_t *workspace = NULL;
    esp_err_t err = window ? transfer(window, &workspace) : ESP_ERR_NO_MEM;
    free(workspace);
    free(window);
    ESP_LOGW("ble_ota", "transfer stopped: %s", esp_err_to_name(err));
    notify(ERROR_REPLY, (uint32_t)err);
    atomic_store(&s_busy, false);
}
#endif
