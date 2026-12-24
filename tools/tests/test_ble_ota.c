// Host fixture for test_ble_ota.py. Queue reads simulate one phone writing
// the next packet as soon as the receiver is ready, subject to ACK limits.
#include <assert.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>
#include <stdatomic.h>
#include <string.h>
#include <stdio.h>
#include <setjmp.h>

typedef int esp_err_t;
typedef unsigned TickType_t;
typedef int QueueHandle_t;
enum { ESP_OK, ESP_ERR_TIMEOUT, ESP_ERR_INVALID_ARG, ESP_ERR_INVALID_SIZE,
       ESP_ERR_INVALID_STATE, ESP_ERR_NO_MEM, ESP_FAIL };
enum { BLE_GATT_ACCESS_OP_WRITE_CHR, BLE_ATT_ERR_UNLIKELY, BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN,
       BLE_ATT_ERR_INSUFFICIENT_AUTHEN, BLE_ATT_ERR_INSUFFICIENT_RES };
struct os_mbuf { unsigned len; uint8_t data[256]; };
struct ble_gatt_access_ctxt { int op; struct os_mbuf *om; };
struct ble_gap_conn_desc { struct { bool encrypted, bonded; } sec_state; };
struct ble_gap_upd_params { int itvl_min, itvl_max, latency, supervision_timeout; };
static struct ble_gap_conn_desc mock_peer = { { true, true } };
static struct os_mbuf response;
static unsigned ticks;
static jmp_buf reboot_env;
static int enqueue(const void *p);
static int dequeue(void *p, unsigned timeout);
static int send_reply(struct os_mbuf *om);
static int boost_ota_begin(unsigned size, const uint8_t *hash);
static int boost_ota_write(const uint8_t *bytes, unsigned n);
static int boost_ota_finish(void);
static void boost_ota_abort(void);
bool boost_delta_matches(const uint8_t *digest);
bool boost_delta_read(uint32_t offset, uint8_t *dest, size_t len);
static unsigned head, tail;

#define pdTRUE 1
#define pdMS_TO_TICKS(t) (t)
#define xTaskGetTickCount() ticks
#define vTaskDelay(ms) (ticks += (ms))
#define esp_timer_get_time() ((int64_t)ticks * 1000)
#define esp_restart() longjmp(reboot_env, 1)
#define ESP_LOGI(...)
#define ESP_LOGW(...)
#define heap_caps_malloc(n, caps) malloc(n)
#define xQueueCreateWithCaps(...) 1
#define xQueueReset(q) (head = tail = 0)
#define xQueueSend(q, p, timeout) enqueue(p)
#define xQueueReceive(q, p, timeout) dequeue(p, timeout)
#define OS_MBUF_PKTLEN(om) ((om)->len)
#define os_mbuf_copydata(om, off, len, dest) (memcpy(dest, (om)->data + off, len), 0)
#define ble_gap_conn_find(conn, out) (*(out) = mock_peer, 0)
#define ble_gap_update_params(...) 0
#define ble_gap_set_data_len(...) 0
#define ble_gap_set_prefered_le_phy(...) 0
#define ble_hs_mbuf_from_flat(msg, n) (response.len = (n), memcpy(response.data, msg, n), &response)
#define ble_gatts_notify_custom(conn, attr, om) send_reply(om)

// Substitute host zlib for the ESP32-S3 ROM raw DEFLATE primitive.
#include <zlib.h>
typedef z_stream tinfl_decompressor;
typedef int tinfl_status;
#define TINFL_STATUS_DONE Z_STREAM_END
#define TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF 4
#define tinfl_init(p) memset(p, 0, sizeof(*(p)))
static int tinfl_decompress(z_stream *s, const uint8_t *src, size_t *n, uint8_t *base,
                            uint8_t *out, size_t *size, int flags)
{
    assert(flags == 4 && base == out && inflateInit2(s, -15) == Z_OK);
    s->next_in = (Bytef *)src;
    s->avail_in = *n;
    s->next_out = out;
    s->avail_out = *size;
    int result = inflate(s, Z_FINISH);
    *n = s->total_in;
    *size = s->total_out;
    inflateEnd(s);
    return result;
}

#include "boost_ble_ota.c"

enum scenario {
    VALID, TIMEOUT, CANCEL, EARLY_END, CROSS_WINDOW, WRONG_OFFSET, NOTIFY_FAILED,
    DISCONNECT_AT_BEGIN, BEGIN_FAILED, WRITE_FAILED, FINISH_FAILED, OVERFLOW, COUNT
};
static enum scenario mode;
static bool fast;
enum encoding { MIXED, BROKEN, TRAILING, SHORT, TOO_LONG, UNMARKED, SHORT_RAW };
static enum encoding encoding;
enum delta_case {
    NO_DELTA, DELTA_MIXED, DELTA_WRONG_BASE, DELTA_BAD_RANGE, DELTA_BAD_STREAM,
    DELTA_BAD_LENGTH, DELTA_TRAILING, DELTA_NO_STREAM, DELTA_RAW_SIZE,
    DELTA_WITHOUT_BEGIN, DELTA_DISCONNECT
};
static enum delta_case delta;
static unsigned begin_calls, base_checks, base_reads;
static unsigned sent, written, total, chunk, limit, acks, aborted, finished, success, errors;
static packet_t queue[QUEUE_DEPTH];
enum { SHIFTED_SOURCE = 323 };

static uint8_t source_byte(uint32_t offset)
{
    return (uint8_t)(offset ^ (offset >> 4));
}

bool boost_delta_matches(const uint8_t *digest)
{
    ++base_checks;
    for (unsigned i = 0; i < 32; ++i) {
        if (digest[i] != i) return false;
    }
    return true;
}

bool boost_delta_read(uint32_t offset, uint8_t *dest, size_t len)
{
    ++base_reads;
    assert(len == WINDOW);
    if (offset > 2 * WINDOW - len) return false;
    assert(offset == SHIFTED_SOURCE);
    for (size_t i = 0; i < len; ++i) dest[i] = source_byte(offset + i);
    if (delta == DELTA_DISCONNECT) boost_ble_ota_disconnect(1);
    return true;
}

static int enqueue(const void *p)
{
    if (tail - head >= QUEUE_DEPTH) return 0;
    memcpy(&queue[tail++ % QUEUE_DEPTH], p, sizeof(packet_t));
    return 1;
}

static int submit(struct os_mbuf *m)
{
    struct ble_gatt_access_ctxt ctxt = { BLE_GATT_ACCESS_OP_WRITE_CHR, m };
    bool start;
    int rc = boost_ble_ota_access(1, 2, &ctxt, &start);
    assert(start == ((m->data[0] == BEGIN || m->data[0] == BEGIN_V2 ||
                      m->data[0] == BEGIN_DELTA) && rc == 0));
    return rc;
}

static int dequeue(void *out, unsigned timeout)
{
    if (head == tail) {
        struct os_mbuf m = { 1, { 3 } };
        if (mode == TIMEOUT) {
            ticks += timeout;
            return 0;
        }
        if (mode == CANCEL) {
            m.data[0] = 4;
        } else if (mode == OVERFLOW) {
            for (int i = 0; i < QUEUE_DEPTH; ++i) assert(submit(&m) == 0);
        } else if (sent < total && mode != EARLY_END) {
            unsigned end = sent + chunk;
            if (end > limit && mode != CROSS_WINDOW) end = limit;
            if (end > total) end = total;
            m.len = 5 + end - sent;
            m.data[0] = 2;
            unsigned off = sent + (mode == WRONG_OFFSET);
            memcpy(m.data + 1, &off, 4);
            for (int i = 5; sent < end; ++sent, ++i) m.data[i] = (uint8_t)sent;
        }
        assert(submit(&m) == 0);
        ++ticks;
    }
    if (head == tail) return 0;
    memcpy(out, &queue[head++ % QUEUE_DEPTH], sizeof(packet_t));
    return 1;
}

// Fill a complete window on credit, before the previous write returns.
static void send_block(unsigned base)
{
    unsigned target = total - base < WINDOW ? total - base : WINDOW;
    uint8_t plain[WINDOW + 1], encoded[WINDOW];
    for (unsigned i = 0; i <= target; ++i) plain[i] = (uint8_t)(base + i);
    const uint8_t *bytes = plain;
    unsigned len = target;
    int last = RAW_LAST;
    bool patch = delta != NO_DELTA && base == 0;
    if (patch || (base == (delta == NO_DELTA ? 0 : WINDOW) &&
                  encoding != SHORT_RAW && encoding != UNMARKED)) {
        unsigned prefix = patch ? 4 : 0;
        if (patch) {
            uint32_t offset = delta == DELTA_BAD_RANGE ? UINT32_MAX : SHIFTED_SOURCE;
            for (unsigned i = 0; i < 4; ++i) encoded[i] = (uint8_t)(offset >> (8 * i));
            for (unsigned i = 0; i < target; ++i) plain[i] ^= source_byte(SHIFTED_SOURCE + i);
        }
        z_stream z = {0};
        assert(deflateInit2(&z, 6, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY) == Z_OK);
        z.next_in = plain;
        z.avail_in = target + (encoding == TOO_LONG) - (encoding == SHORT || delta == DELTA_BAD_LENGTH);
        z.next_out = encoded + prefix;
        z.avail_out = sizeof(encoded) - prefix;
        assert(deflate(&z, Z_FINISH) == Z_STREAM_END);
        len = prefix + z.total_out;
        deflateEnd(&z);
        if (encoding == BROKEN || delta == DELTA_BAD_STREAM) encoded[prefix] = 0xff;
        if (encoding == TRAILING || delta == DELTA_TRAILING) encoded[len++] = 0;
        if (delta == DELTA_NO_STREAM) len = prefix;
        if (delta == DELTA_RAW_SIZE) {
            memset(encoded + len, 0, target - len);
            len = target;
        }
        bytes = encoded;
        last = patch ? DELTA_LAST : DEFLATE_LAST;
    }
    if (encoding == SHORT_RAW) --len;
    if (encoding == UNMARKED) last = DATA;
    for (unsigned i = 0; i < len; i += chunk) {
        unsigned count = len - i < chunk ? len - i : chunk;
        unsigned offset = base + i + (mode == WRONG_OFFSET);
        struct os_mbuf m = { count + 5, { i + count == len ? last : DATA } };
        memcpy(m.data + 1, &offset, 4);
        memcpy(m.data + 5, bytes + i, count);
        assert(submit(&m) == 0);
    }
    sent = base + target;
}

static int send_reply(struct os_mbuf *om)
{
    assert(om->len == 5);
    uint32_t offset;
    memcpy(&offset, om->data + 1, 4);
    if (om->data[0] == 2) {
        if (mode == OVERFLOW) assert(offset == ESP_ERR_NO_MEM);
        if (mode == TIMEOUT) assert(offset == ESP_ERR_TIMEOUT);
        ++errors;
    } else {
        if (fast && offset && offset < total) assert(offset == written + WINDOW);
        else assert(offset == written);
        if (om->data[0] == 0) {
            if (mode == NOTIFY_FAILED) return 1;
            assert(offset == total || offset % 8192 == 0);
            ++acks;
            limit = offset + 8192;
            if (fast && offset < total) send_block(offset);
        } else {
            assert(om->data[0] == 1 && offset == total);
            ++success;
        }
    }
    return 0;
}

static int boost_ota_begin(unsigned size, const uint8_t *hash)
{
    ++begin_calls;
    assert(size == total && hash[0] == 42 && hash[31] == 42);
    assert(!boost_ble_ota_cancelled());
    if (mode == DISCONNECT_AT_BEGIN) {
        boost_ble_ota_disconnect(1);
        assert(boost_ble_ota_cancelled());
    }
    return mode == BEGIN_FAILED ? ESP_FAIL : ESP_OK;
}

static int boost_ota_write(const uint8_t *bytes, unsigned n)
{
    if (fast && written + n < total) assert(head < tail);
    if (fast && mode == CANCEL) boost_ble_ota_disconnect(1);
    assert(n == 8192 || written + n == total);
    for (unsigned i = 0; i < n; i++) assert(bytes[i] == (uint8_t)(written++));
    return mode == WRITE_FAILED ? ESP_FAIL : ESP_OK;
}

static void boost_ota_abort(void) { ++aborted; }
static int boost_ota_finish(void) { ++finished; return mode == FINISH_FAILED ? ESP_FAIL : ESP_OK; }

static void run_case(void)
{
    sent = written = acks = aborted = finished = errors = success = ticks = limit = 0;
    struct os_mbuf begin = { 37, { fast ? BEGIN_V2 : BEGIN } };
    memcpy(begin.data + 1, &total, 4);
    memset(begin.data + 5, 42, 32);
    assert(submit(&begin) == 0 && boost_ble_ota_busy());
    if (!setjmp(reboot_env)) {
        boost_ble_ota_worker();
        assert(!boost_ble_ota_busy() && (mode != VALID || encoding != MIXED) && !success);
        assert(aborted == (mode != BEGIN_FAILED && mode != FINISH_FAILED));
        assert(finished == (mode == FINISH_FAILED));
        assert(errors == (mode != DISCONNECT_AT_BEGIN && !(fast && mode == CANCEL)));
        if (fast && encoding != MIXED) assert(!written && acks == 1);
        if (mode == TIMEOUT) assert(ticks == 30000);
        if (mode == DISCONNECT_AT_BEGIN) assert(!acks);
    } else {
        assert(mode == VALID && written == total && !aborted && !errors);
        assert(finished == 1 && success == 1 && acks == (total == 16384 ? 3 : 4));
        atomic_store(&s_busy, false); // simulated reboot
    }
}

static void run_delta_case(void)
{
    sent = written = acks = aborted = finished = errors = success = ticks = limit = 0;
    begin_calls = base_checks = base_reads = 0;
    struct os_mbuf begin = delta == DELTA_WITHOUT_BEGIN
        ? (struct os_mbuf){ 37, { BEGIN_V2 } }
        : (struct os_mbuf){ 69, { BEGIN_DELTA } };
    memcpy(begin.data + 1, &total, 4);
    memset(begin.data + 5, 42, 32);
    for (unsigned i = 0; i < 32; ++i) begin.data[37 + i] = i;
    if (delta == DELTA_WRONG_BASE) begin.data[68] ^= 1;
    assert(submit(&begin) == 0 && boost_ble_ota_busy());
    if (!setjmp(reboot_env)) {
        boost_ble_ota_worker();
        assert(delta != DELTA_MIXED && !boost_ble_ota_busy());
        assert(!written && !finished && !success);
        assert(errors == (delta != DELTA_DISCONNECT));
        assert(acks == (delta != DELTA_WRONG_BASE));
        assert(aborted == begin_calls && begin_calls == (delta != DELTA_WRONG_BASE));
        assert(base_checks == (delta != DELTA_WITHOUT_BEGIN));
        assert(base_reads == (delta == DELTA_BAD_RANGE || delta == DELTA_DISCONNECT));
    } else {
        assert(delta == DELTA_MIXED && written == total);
        assert(begin_calls == 1 && base_checks == 1 && base_reads == 1);
        assert(finished == 1 && success == 1 && acks == 4 && !aborted && !errors);
        atomic_store(&s_busy, false); // simulated reboot
    }
}

int main(void)
{
    struct os_mbuf begin = { 37, { 1 } };
    struct os_mbuf delta_begin = { 69, { BEGIN_DELTA } };
    mock_peer.sec_state.encrypted = false;
    assert(submit(&begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(submit(&delta_begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    mock_peer.sec_state.encrypted = true;
    mock_peer.sec_state.bonded = false;
    assert(submit(&begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    assert(submit(&delta_begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    mock_peer.sec_state.bonded = true;
    --delta_begin.len;
    assert(submit(&delta_begin) != 0 && !boost_ble_ota_busy());
    unsigned cases = 0;
    for (mode = VALID; mode < COUNT; ++mode) {
        for (total = 16384; total <= 16385; ++total) {
            for (chunk = 177; chunk <= 239; chunk += 62) {
                run_case();
                ++cases;
            }
        }
    }
    fast = true;
    for (total = 16384; total <= 16385; ++total) {
        for (chunk = 132; chunk <= 239; chunk += 107) {
            for (encoding = MIXED; encoding <= SHORT_RAW; ++encoding) {
                mode = VALID;
                run_case();
                ++cases;
            }
            encoding = MIXED;
            enum scenario failures[] = { WRONG_OFFSET, WRITE_FAILED, CANCEL, FINISH_FAILED };
            for (int i = 0; i < 4; ++i) {
                mode = failures[i];
                run_case();
                ++cases;
            }
        }
    }
    total = 16385;
    chunk = 132;
    mode = VALID;
    encoding = MIXED;
    for (delta = DELTA_WRONG_BASE; delta <= DELTA_DISCONNECT; ++delta) {
        run_delta_case();
        ++cases;
    }
    delta = DELTA_MIXED;
    run_delta_case();
    ++cases;
    printf("PASS BLE OTA: %u transfer cases and encryption/bond guards\n", cases);
    return 0;
}
