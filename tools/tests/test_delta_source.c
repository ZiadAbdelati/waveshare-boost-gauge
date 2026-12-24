#include <assert.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

enum { ESP_OK, BLE_ATT_ERR_UNLIKELY, BLE_ATT_ERR_INSUFFICIENT_RES, BLE_GATT_ACCESS_OP_READ_CHR };
enum { IMAGE = 8192 * 17 + 48 };
typedef struct { uint32_t address, size; } esp_partition_t;
typedef struct { uint32_t offset, size; } esp_partition_pos_t;
typedef struct { struct { bool hash_appended; } image; uint32_t image_len; } esp_image_metadata_t;
static const esp_partition_t slot = { 0x420000, 0x400000 };
static bool read_failed = true;
#define esp_ota_get_running_partition() (&slot)
#define heap_caps_malloc(n, flags) malloc(n)
#define vTaskDelay(ticks) ((void)0)
static int esp_image_get_metadata(const esp_partition_pos_t *pos, esp_image_metadata_t *m)
{
    assert(pos->offset == slot.address && pos->size == slot.size);
    m->image.hash_appended = true;
    m->image_len = IMAGE;
    return 0;
}

static int esp_partition_read(const esp_partition_t *part, size_t at, uint8_t *out, size_t n)
{
    assert(part == &slot && at <= IMAGE && n <= IMAGE - at);
    if (read_failed) return -1;
    for (size_t i = 0; i < n; ++i) out[i] = (at + i) % 251;
    return 0;
}

// Check the exact bytes supplied to SHA, including the trailer and no padding.
typedef size_t mbedtls_sha256_context;
#define mbedtls_sha256_init(ctx) (*(ctx) = 0)
#define mbedtls_sha256_starts(ctx, mode) 0
#define mbedtls_sha256_free(ctx) ((void)0)
static int mbedtls_sha256_update(size_t *cursor, const uint8_t *buf, size_t n)
{
    for (size_t i = 0; i < n; ++i) assert(buf[i] == (*cursor)++ % 251);
    return 0;
}
static int mbedtls_sha256_finish(size_t *cursor, uint8_t *result)
{
    assert(*cursor == IMAGE);
    for (unsigned i = 0; i < 32; ++i) result[i] = 224 + i;
    return 0;
}

typedef struct { char version[32]; } esp_app_desc_t;
static esp_app_desc_t fake_desc = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" };
#define esp_app_get_description() (&fake_desc)
typedef int portMUX_TYPE;
#define portMUX_INITIALIZER_UNLOCKED 0
#define portENTER_CRITICAL(lock) ((void)0)
#define portEXIT_CRITICAL(lock) ((void)0)
struct ble_gatt_access_ctxt { int op; unsigned offset; char *om; };
#define os_mbuf_append(om, p, len) (memcpy((om), (p), (len)), 0)

// PRODUCTION

int main(void)
{
    uint8_t bytes[32] = {0};
    assert(!boost_ble_ota_source_sha256() && !boost_delta_matches(bytes));
    read_failed = false;
    const char *hex = boost_ble_ota_source_sha256();
    assert(hex && strlen(hex) == 64 && !boost_delta_matches(bytes));
    assert(boost_delta_read(IMAGE - 32, bytes, 32));
    assert(!boost_delta_read(IMAGE - 31, bytes, 32));
    assert(!boost_delta_read(UINT32_MAX, bytes, 32));
    snprintf(s_delta_info, sizeof(s_delta_info), ",\"delta\":1,\"sha256\":\"%s\"", hex);
    boost_app_ble_set_sta_ip("192.168.100.101");
    // NimBLE applies the offset to each callback's complete snapshot.
    for (unsigned pos = 0; ; pos += 22) {
        char buf[512] = {0};
        struct ble_gatt_access_ctxt ctx = { BLE_GATT_ACCESS_OP_READ_CHR, pos, buf };
        assert(app_dev_info_access(1, 2, &ctx, NULL) == 0 && pos <= strlen(buf));
        if (!pos) boost_app_ble_set_sta_ip("");
        size_t n = strlen(buf) - pos;
        fwrite(buf + pos, 1, n < 22 ? n : 22, stdout);
        if (n < 22) break;
    }
}
