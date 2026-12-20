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
static jmp_buf reboot;
static int enqueue(const void *p);
static int dequeue(void *p, unsigned timeout);
static int send_reply(struct os_mbuf *om);
static int boost_ota_begin(unsigned size, const uint8_t *hash);
static int boost_ota_write(const uint8_t *bytes, unsigned n);
static int boost_ota_finish(void);
static void boost_ota_abort(void);
static unsigned head, tail;

#define pdTRUE 1
#define pdMS_TO_TICKS(t) (t)
#define xTaskGetTickCount() ticks
#define vTaskDelay(ms) (ticks += (ms))
#define esp_timer_get_time() ((int64_t)ticks * 1000)
#define esp_restart() longjmp(reboot, 1)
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

#include "boost_ble_ota.c"

enum scenario {
    VALID, TIMEOUT, CANCEL, EARLY_END, CROSS_WINDOW, WRONG_OFFSET, NOTIFY_FAILED,
    DISCONNECT_AT_BEGIN, BEGIN_FAILED, WRITE_FAILED, FINISH_FAILED, OVERFLOW, COUNT
};
static enum scenario mode;
static unsigned sent, written, total, chunk, limit, acks, aborted, finished, success, errors;
static packet_t queue[QUEUE_DEPTH];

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
    assert(start == (m->data[0] == 1 && rc == 0));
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
        assert(offset == written);
        if (om->data[0] == 0) {
            if (mode == NOTIFY_FAILED) return 1;
            assert(offset == total || offset % 8192 == 0);
            ++acks;
            limit = offset + 8192;
        } else {
            assert(om->data[0] == 1 && offset == total);
            ++success;
        }
    }
    return 0;
}

static int boost_ota_begin(unsigned size, const uint8_t *hash)
{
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
    assert(n == 8192 || written + n == total);
    for (unsigned i = 0; i < n; i++) assert(bytes[i] == (uint8_t)(written++));
    return mode == WRITE_FAILED ? ESP_FAIL : ESP_OK;
}

static void boost_ota_abort(void) { ++aborted; }
static int boost_ota_finish(void) { ++finished; return mode == FINISH_FAILED ? ESP_FAIL : ESP_OK; }

static void run_case(void)
{
    sent = written = acks = aborted = finished = errors = success = ticks = limit = 0;
    struct os_mbuf begin = { 37, { 1 } };
    memcpy(begin.data + 1, &total, 4);
    memset(begin.data + 5, 42, 32);
    assert(submit(&begin) == 0 && boost_ble_ota_busy());
    if (!setjmp(reboot)) {
        boost_ble_ota_worker();
        assert(!boost_ble_ota_busy() && mode != VALID && !success);
        assert(aborted == (mode != BEGIN_FAILED && mode != FINISH_FAILED));
        assert(finished == (mode == FINISH_FAILED));
        assert(errors == (mode != DISCONNECT_AT_BEGIN));
        if (mode == TIMEOUT) assert(ticks == 30000);
        if (mode == DISCONNECT_AT_BEGIN) assert(!acks);
    } else {
        assert(mode == VALID && written == total && !aborted && !errors);
        assert(finished == 1 && success == 1 && acks == (total == 16384 ? 3 : 4));
        atomic_store(&s_busy, false); // simulated reboot
    }
}

int main(void)
{
    struct os_mbuf begin = { 37, { 1 } };
    mock_peer.sec_state.encrypted = false;
    assert(submit(&begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    mock_peer.sec_state.encrypted = true;
    mock_peer.sec_state.bonded = false;
    assert(submit(&begin) == BLE_ATT_ERR_INSUFFICIENT_AUTHEN);
    mock_peer.sec_state.bonded = true;
    unsigned cases = 0;
    for (mode = VALID; mode < COUNT; ++mode) {
        for (total = 16384; total <= 16385; ++total) {
            for (chunk = 177; chunk <= 239; chunk += 62) {
                run_case();
                ++cases;
            }
        }
    }
    printf("PASS BLE OTA: %u transfer cases and encryption/bond guards\n", cases);
    return 0;
}
