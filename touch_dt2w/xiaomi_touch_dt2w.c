/*
 * xiaomi_touch_dt2w — Enable Xiaomi Touch Double-Tap-to-Wake (LPWG) in recovery.
 * Verified on Xiaomi 15 (dada, tarostream-6.12.x xiaomi_touch.ko):
 *   SELECT_TOUCH_ID(0) -> rc=0
 *   Touch_Doubletap_Mode (mode=14, cmd=SET_CUR_VALUE=0, val=1) -> rc=0 (gesture type: 7)
 */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define TOUCH_MAGIC 'T'
#define TOUCH_ID_PRIMARY 0
#define CMD_SET_CUR_VALUE 0
#define MODE_DOUBLETAP 14

struct common_data_t {
    int8_t touch_id;
    uint8_t cmd;
    uint16_t mode;
    uint16_t data_len;
    int32_t data_buf[256];
};

#define COMMON_DATA_CMD _IOWR(TOUCH_MAGIC, 0, struct common_data_t)
#define SELECT_TOUCH_ID _IO(TOUCH_MAGIC, 3)

int main(void) {
    int fd = -1;
    for (int i = 0; i < 10; ++i) {
        fd = open("/dev/xiaomi-touch", O_RDWR);
        if (fd >= 0) break;
        usleep(50000);
    }
    if (fd < 0) {
        fprintf(stderr, "xiaomi_touch_dt2w: /dev/xiaomi-touch unavailable (%s)\n", strerror(errno));
        return 0;
    }

    if (ioctl(fd, SELECT_TOUCH_ID, TOUCH_ID_PRIMARY) < 0) {
        fprintf(stderr, "xiaomi_touch_dt2w: SELECT_TOUCH_ID(0) failed (%s)\n", strerror(errno));
    }

    struct common_data_t d;
    memset(&d, 0, sizeof(d));
    d.touch_id = TOUCH_ID_PRIMARY;
    d.cmd = CMD_SET_CUR_VALUE;
    d.mode = MODE_DOUBLETAP;
    d.data_len = 1;
    d.data_buf[0] = 1;

    if (ioctl(fd, COMMON_DATA_CMD, &d) < 0) {
        fprintf(stderr, "xiaomi_touch_dt2w: Touch_Doubletap_Mode=1 failed (%s)\n", strerror(errno));
        close(fd);
        return 1;
    }

    close(fd);
    return 0;
}
