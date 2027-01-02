#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <sys/ioctl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>

static void dump_read(int fd, int addr, unsigned char cmd, int len)
{
    struct i2c_msg msgs[2];
    unsigned char data[64];
    struct i2c_rdwr_ioctl_data rd;
    int i, rc;

    if (len > (int)sizeof(data)) len = sizeof(data);
    memset(data, 0, sizeof(data));
    msgs[0].addr = addr; msgs[0].flags = 0; msgs[0].len = 1; msgs[0].buf = &cmd;
    msgs[1].addr = addr; msgs[1].flags = I2C_M_RD; msgs[1].len = len; msgs[1].buf = data;
    rd.msgs = msgs; rd.nmsgs = 2;
    errno = 0;
    rc = ioctl(fd, I2C_RDWR, &rd);
    printf("read 0x%02x cmd 0x%02x len %d: rc=%d errno=%d (%s) data=", addr, cmd, len, rc, errno, strerror(errno));
    for (i = 0; i < len; i++) printf("%02x", data[i]);
    printf("\n");
}

int main(void)
{
    int fd, a, rc;
    unsigned char b;
    struct i2c_smbus_ioctl_data q;
    union i2c_smbus_data qd;

    fd = open("/dev/i2c-14", O_RDWR);
    if (fd < 0) { perror("open /dev/i2c-14"); return 1; }

    printf("== scan quick-write + read ==\n");
    for (a = 0x03; a <= 0x77; a++) {
        if (ioctl(fd, I2C_SLAVE, a) < 0) continue;
        memset(&qd, 0, sizeof(qd));
        q.read_write = 0; q.command = 0; q.size = I2C_SMBUS_QUICK; q.data = &qd;
        errno = 0;
        rc = ioctl(fd, I2C_SMBUS, &q);
        if (rc >= 0) printf("  ACK(quick) 0x%02x\n", a);
        errno = 0;
        b = 0;
        rc = read(fd, &b, 1);
        if (rc >= 0) printf("  ACK(read) 0x%02x rc=%d byte=0x%02x\n", a, rc, b);
        else if (errno != ENXIO && errno != EREMOTEIO && errno != EOPNOTSUPP)
            printf("  addr 0x%02x read errno=%d (%s)\n", a, errno, strerror(errno));
    }

    printf("== FTS event reads (cmd 0x86, 8 bytes) ==\n");
    dump_read(fd, 0x49, 0x86, 8);
    dump_read(fd, 0x38, 0x86, 8);
    dump_read(fd, 0x4a, 0x86, 8);

    printf("== FTS system info (cmd 0x83? probe) ==\n");
    dump_read(fd, 0x49, 0x83, 8);
    close(fd);
    return 0;
}
