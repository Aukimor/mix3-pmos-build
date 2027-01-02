#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <sys/ioctl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>

static int do_xfer(int fd, int addr, unsigned char cmd, int rlen)
{
    struct i2c_msg msgs[2];
    unsigned char data[64];
    struct i2c_rdwr_ioctl_data rd;
    int i, rc;

    if (rlen > (int)sizeof(data)) rlen = sizeof(data);
    memset(data, 0, sizeof(data));

    /* write-only probe: does the address ACK? */
    msgs[0].addr = addr; msgs[0].flags = 0; msgs[0].len = 1; msgs[0].buf = &cmd;
    rd.msgs = msgs; rd.nmsgs = 1;
    errno = 0;
    rc = ioctl(fd, I2C_RDWR, &rd);
    printf("probe 0x%02x write 0x%02x: rc=%d errno=%d (%s)\n", addr, cmd, rc, errno, strerror(errno));

    if (rlen <= 0)
        return 0;

    msgs[0].addr = addr; msgs[0].flags = 0; msgs[0].len = 1; msgs[0].buf = &cmd;
    msgs[1].addr = addr; msgs[1].flags = I2C_M_RD; msgs[1].len = rlen; msgs[1].buf = data;
    rd.msgs = msgs; rd.nmsgs = 2;
    errno = 0;
    rc = ioctl(fd, I2C_RDWR, &rd);
    printf("read  0x%02x cmd 0x%02x len %d: rc=%d errno=%d (%s) data=", addr, cmd, rlen, rc, errno, strerror(errno));
    for (i = 0; i < rlen; i++) printf("%02x", data[i]);
    printf("\n");
    return 0;
}

int main(void)
{
    int fd;

    fd = open("/dev/i2c-14", O_RDWR);
    if (fd < 0) { perror("open /dev/i2c-14"); return 1; }

    printf("== ST FTS 0x49 ==\n");
    do_xfer(fd, 0x49, 0x86, 8);
    do_xfer(fd, 0x49, 0x83, 8);
    do_xfer(fd, 0x49, 0x00, 4);

    printf("== FocalTech 0x38 ==\n");
    do_xfer(fd, 0x38, 0x00, 4);
    do_xfer(fd, 0x38, 0x86, 8);

    printf("== Atmel mXT 0x4a ==\n");
    do_xfer(fd, 0x4a, 0x00, 4);
    do_xfer(fd, 0x4a, 0x86, 8);

    close(fd);
    return 0;
}
