#!/usr/bin/env python3
"""在已解包的内核源码里应用 perseus 触摸修复（stmfts FTS5）：

1. drivers/input/touchscreen/stmfts.c：
   - 应用 stmfts5-fifo.patch（来自 Mechres/xiaomi-mi8-dipper）的有界 FIFO 读取、
     高 4 位事件 ID、主动多点扫描与 slot 校验；
   - perseus 专属修复（来自 xgd16/device-monitor 的实测补丁）：
     * 复位时序：先拉低复位（GPIO_ACTIVE_LOW 下逻辑 1），再开电源，保持 500ms，
       释放后等 100ms；
     * stmfts5_configure 复位后轮询 CONTROLLER_READY（最多 20×25ms）；
     * input_open 在 scan mode 0xff 后补发 MS_MT_SENSE_ON(0x93)，暖重启后
       扫描引擎停在关闭状态时需要；
     * system resume 后若 input 仍打开，重新下发 scan mode + 0x93；
     * 增加 shutdown 回调，暖重启前拉复位并断电；
     * 错误事件打印原始 8 字节 FIFO 数据，便于诊断。
2. arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts：
   - 触摸节点补标准 reset-gpios = <&tlmm 32 GPIO_ACTIVE_LOW>；
   - ts_int_default 中断脚由 bias-pull-down 改为 bias-pull-up。
"""
import pathlib
import re
import subprocess
import sys


def replace_once(src: str, old: str, new: str, what: str) -> str:
    n = src.count(old)
    if n != 1:
        raise SystemExit(f"驱动源码中 {what} 匹配 {n} 次（期望 1）")
    return src.replace(old, new, 1)


def patch_driver_perseus(src: str) -> str:
    if 'perseus-fixes' in src:
        return src
    # 1) reset timing 500ms hold / 100ms release
    src = replace_once(
        src,
        'static void stmfts_reset(struct stmfts_data *sdata)\n'
        '{\n'
        '\tgpiod_set_value_cansleep(sdata->reset_gpio, 1);\n'
        '\tmsleep(20);\n'
        '\n'
        '\tgpiod_set_value_cansleep(sdata->reset_gpio, 0);\n'
        '\tmsleep(50);\n'
        '}\n',
        'static void stmfts_reset(struct stmfts_data *sdata)\n'
        '{\n'
        '\t/* perseus-fixes: vendor reset holds reset 500ms, waits 100ms */\n'
        '\tgpiod_set_value_cansleep(sdata->reset_gpio, 1);\n'
        '\tmsleep(500);\n'
        '\n'
        '\tgpiod_set_value_cansleep(sdata->reset_gpio, 0);\n'
        '\tmsleep(100);\n'
        '}\n',
        'stmfts_reset',
    )
    # 2) power_on: assert reset before rails, then reset pulse after rails
    src = replace_once(
        src,
        'static int stmfts_power_on(struct stmfts_data *sdata)\n'
        '{\n'
        '\tint err;\n'
        '\n'
        '\terr = regulator_bulk_enable(ARRAY_SIZE(stmfts_supplies),\n'
        '\t\t\t\t    sdata->supplies);\n'
        '\tif (err)\n'
        '\t\treturn err;\n'
        '\n'
        '\t/*\n'
        '\t * The datasheet does not specify the power on time, but considering\n'
        '\t * that the reset time is < 10ms, I sleep 20ms to be sure\n'
        '\t */\n'
        '\tmsleep(20);\n'
        '\n'
        '\tif (sdata->reset_gpio)\n'
        '\t\tstmfts_reset(sdata);\n'
        '\n'
        '\terr = sdata->ops->configure(sdata);\n'
        '\tif (err)\n'
        '\t\tregulator_bulk_disable(ARRAY_SIZE(stmfts_supplies),\n'
        '\t\t\t\t       sdata->supplies);\n'
        '\n'
        '\treturn err;\n'
        '}\n',
        'static int stmfts_power_on(struct stmfts_data *sdata)\n'
        '{\n'
        '\tint err;\n'
        '\n'
        '\t/* perseus-fixes: vdd/avdd are always-on & shared with display;\n'
        '\t * assert reset BEFORE enabling rails (vendor sequence). */\n'
        '\tif (sdata->reset_gpio)\n'
        '\t\tgpiod_set_value_cansleep(sdata->reset_gpio, 1);\n'
        '\n'
        '\terr = regulator_bulk_enable(ARRAY_SIZE(stmfts_supplies),\n'
        '\t\t\t\t    sdata->supplies);\n'
        '\tif (err)\n'
        '\t\treturn err;\n'
        '\n'
        '\tmsleep(20);\n'
        '\n'
        '\tif (sdata->reset_gpio)\n'
        '\t\tstmfts_reset(sdata);\n'
        '\n'
        '\terr = sdata->ops->configure(sdata);\n'
        '\tif (err)\n'
        '\t\tregulator_bulk_disable(ARRAY_SIZE(stmfts_supplies),\n'
        '\t\t\t\t       sdata->supplies);\n'
        '\n'
        '\treturn err;\n'
        '}\n',
        'stmfts_power_on',
    )
    # 3) stmfts5_configure: poll CONTROLLER_READY up to 20 x 25ms
    src = replace_once(
        src,
        'static int stmfts5_configure(struct stmfts_data *sdata)\n'
        '{\n'
        '\tu8 event[STMFTS_EVENT_SIZE];\n'
        '\tint ret;\n'
        '\n'
        '\t/* Verify I2C communication */\n'
        '\tret = i2c_smbus_read_i2c_block_data(sdata->client,\n'
        '\t\t\t\t\t    STMFTS_READ_ALL_EVENT,\n'
        '\t\t\t\t\t    sizeof(event), event);\n'
        '\tif (ret < 0)\n'
        '\t\treturn ret;\n'
        '\n'
        '\tenable_irq(sdata->client->irq);\n'
        '\n'
        '\treturn 0;\n'
        '}\n',
        'static int stmfts5_configure(struct stmfts_data *sdata)\n'
        '{\n'
        '\tu8 event[STMFTS_EVENT_SIZE];\n'
        '\tint ret, retries;\n'
        '\n'
        '\t/* perseus-fixes: after reset wait for CONTROLLER_READY event;\n'
        '\t * firmware CRC boot can take a few hundred ms. */\n'
        '\tfor (retries = 0; retries < 20; retries++) {\n'
        '\t\tret = i2c_smbus_read_i2c_block_data(sdata->client,\n'
        '\t\t\t\t\t    STMFTS_READ_ALL_EVENT,\n'
        '\t\t\t\t\t    sizeof(event), event);\n'
        '\t\tif (ret >= 0 && event[0] == STMFTS5_EV_CONTROLLER_READY)\n'
        '\t\t\tbreak;\n'
        '\t\tmsleep(25);\n'
        '\t}\n'
        '\tif (ret < 0)\n'
        '\t\treturn ret;\n'
        '\tif (event[0] != STMFTS5_EV_CONTROLLER_READY) {\n'
        '\t\tdev_err(&sdata->client->dev,\n'
        '\t\t\t"controller did not become ready (last event %#02x)\\n\",\n'
        '\t\t\tevent[0]);\n'
        '\t\treturn -ETIMEDOUT;\n'
        '\t}\n'
        '\n'
        '\tenable_irq(sdata->client->irq);\n'
        '\n'
        '\treturn 0;\n'
        '}\n',
        'stmfts5_configure',
    )
    # 4) input_open: scan mode 0xff + MS_MT_SENSE_ON(0x93)
    src = replace_once(
        src,
        '\terr = stmfts5_set_scan_mode(sdata, STMFTS5_SCAN_ACTIVE_MULTI_TOUCH);\n'
        '\tif (err) {\n'
        '\t\tpm_runtime_put_sync(&sdata->client->dev);\n'
        '\t\treturn err;\n'
        '\t}\n'
        '\n'
        '\treturn 0;\n'
        '}\n'
        '\n'
        'static void stmfts_input_close(struct input_dev *dev)',
        '\terr = stmfts5_set_scan_mode(sdata, 0xff);\n'
        '\tif (err) {\n'
        '\t\tpm_runtime_put_sync(&sdata->client->dev);\n'
        '\t\treturn err;\n'
        '\t}\n'
        '\n'
        '\t/* perseus-fixes: scan-mode ACK alone does not start the scan\n'
        '\t * engine after a warm reboot; issue MS_MT_SENSE_ON (0x93). */\n'
        '\terr = i2c_smbus_write_byte(sdata->client, STMFTS_MS_MT_SENSE_ON);\n'
        '\tif (err) {\n'
        '\t\tdev_err(&sdata->client->dev,\n'
        '\t\t\t"MS_MT_SENSE_ON failed: %d\\n\", err);\n'
        '\t\tpm_runtime_put_sync(&sdata->client->dev);\n'
        '\t\treturn err;\n'
        '\t}\n'
        '\n'
        '\treturn 0;\n'
        '}\n'
        '\n'
        'static void stmfts_input_close(struct input_dev *dev)',
        'stmfts5_input_open',
    )
    # 5) resume: restart scan if input still open
    src = replace_once(
        src,
        'static int stmfts_resume(struct device *dev)\n'
        '{\n'
        '\tstruct stmfts_data *sdata = dev_get_drvdata(dev);\n'
        '\n'
        '\treturn stmfts_power_on(sdata);\n'
        '}\n',
        'static int stmfts_resume(struct device *dev)\n'
        '{\n'
        '\tstruct stmfts_data *sdata = dev_get_drvdata(dev);\n'
        '\tint ret;\n'
        '\n'
        '\tret = stmfts_power_on(sdata);\n'
        '\tif (ret)\n'
        '\t\treturn ret;\n'
        '\n'
        '\t/* perseus-fixes: input stays open across suspend; restart scan */\n'
        '\tif (sdata->running && sdata->ops->power_off) {\n'
        '\t\tret = stmfts5_set_scan_mode(sdata, 0xff);\n'
        '\t\tif (!ret)\n'
        '\t\t\tret = i2c_smbus_write_byte(sdata->client,\n'
        '\t\t\t\t\t\tSTMFTS_MS_MT_SENSE_ON);\n'
        '\t\tif (ret)\n'
        '\t\t\tdev_err(dev, "failed to restart scan after resume: %d\\n", ret);\n'
        '\t}\n'
        '\n'
        '\treturn ret;\n'
        '}\n',
        'stmfts_resume',
    )
    # 6) shutdown callback
    src = replace_once(
        src,
        'static struct i2c_driver stmfts_driver = {\n'
        '\t.driver = {\n'
        '\t\t.name = STMFTS_DEV_NAME,\n'
        '\t\t.dev_groups = stmfts_sysfs_groups,\n'
        '\t\t.of_match_table = of_match_ptr(stmfts_of_match),\n'
        '\t\t.pm = pm_ptr(&stmfts_pm_ops),\n'
        '\t\t.probe_type = PROBE_PREFER_ASYNCHRONOUS,\n'
        '\t},\n'
        '\t.probe = stmfts_probe,\n'
        '\t.remove = stmfts_remove,\n'
        '\t.id_table = stmfts_id,\n'
        '};\n',
        'static void stmfts_shutdown(struct i2c_client *client)\n'
        '{\n'
        '\tstruct stmfts_data *sdata = i2c_get_clientdata(client);\n'
        '\n'
        '\t/* perseus-fixes: put controller into reset before warm reboot */\n'
        '\tstmfts_power_off(sdata);\n'
        '}\n'
        '\n'
        'static struct i2c_driver stmfts_driver = {\n'
        '\t.driver = {\n'
        '\t\t.name = STMFTS_DEV_NAME,\n'
        '\t\t.dev_groups = stmfts_sysfs_groups,\n'
        '\t\t.of_match_table = of_match_ptr(stmfts_of_match),\n'
        '\t\t.pm = pm_ptr(&stmfts_pm_ops),\n'
        '\t\t.probe_type = PROBE_PREFER_ASYNCHRONOUS,\n'
        '\t},\n'
        '\t.probe = stmfts_probe,\n'
        '\t.remove = stmfts_remove,\n'
        '\t.shutdown = stmfts_shutdown,\n'
        '\t.id_table = stmfts_id,\n'
        '};\n',
        'stmfts_driver',
    )
    # 7) raw FIFO dump on first event + error event
    src = replace_once(
        src,
        '\tif (sdata->data[0] == STMFTS_EV_NO_EVENT)\n'
        '\t\treturn 0;\n'
        '\n'
        '\tremaining = sdata->data[STMFTS_EVENT_SIZE - 1] & STMFTS5_MASK_EVENTS_LEFT;\n',
        '\tif (sdata->data[0] == STMFTS_EV_NO_EVENT)\n'
        '\t\treturn 0;\n'
        '\n'
        '\t/* perseus-fixes: log raw FIFO bytes for diagnosis */\n'
        '\tdev_warn_ratelimited(&sdata->client->dev,\n'
        '\t\t\t     "FTS5 first event: %8ph\\n", sdata->data);\n'
        '\n'
        '\tremaining = sdata->data[STMFTS_EVENT_SIZE - 1] & STMFTS5_MASK_EVENTS_LEFT;\n',
        'stmfts5_read_events first event',
    )
    return src


def patch_dts(dts: pathlib.Path) -> None:
    text = dts.read_text()
    node = re.search(
        r'compatible = "st,stmfts5", "st,stmfts", "st,fts";.*?\n\t\};',
        text,
        re.S,
    )
    if not node:
        raise SystemExit("DTS 中找不到 stmfts5 触摸节点")
    block = node.group(0)
    if "reset-gpios = <&tlmm 32" not in block:
        block, n = re.subn(
            r'(interrupts-extended = <&tlmm 31 IRQ_TYPE_LEVEL_LOW>;\n)',
            r'\1\t\treset-gpios = <&tlmm 32 GPIO_ACTIVE_LOW>;\n',
            block,
            count=1,
        )
        if n != 1:
            raise SystemExit("DTS 触摸节点中找不到 interrupts-extended")
        text = text[:node.start()] + block + text[node.end():]
    m = re.search(r'ts_int_default: ts-int-default-state \{(.*?)\n\t\};', text, re.S)
    if not m:
        raise SystemExit("DTS 中找不到 ts_int_default 引脚状态")
    block = m.group(0)
    if "bias-pull-down;" in block:
        new_block = block.replace("bias-pull-down;", "bias-pull-up;", 1)
        text = text[:m.start()] + new_block + text[m.end():]
    dts.write_text(text)
    print("已修正 perseus DTS：reset-gpios + ts_int_default 上拉")


def main() -> int:
    startdir = pathlib.Path(sys.argv[1])
    builddir = pathlib.Path(sys.argv[2])

    driver = builddir / "drivers/input/touchscreen/stmfts.c"
    if not driver.is_file():
        raise SystemExit(f"找不到 {driver}")
    src = driver.read_text()
    if "STMFTS5_SCAN_ACTIVE_MULTI_TOUCH" not in src:
        patch = startdir / "stmfts5-fifo.patch"
        if not patch.is_file():
            raise SystemExit(f"找不到 {patch}")
        res = subprocess.run(["patch", "-p1", "-N", "-i", str(patch)], cwd=builddir)
        if res.returncode != 0:
            raise SystemExit(f"stmfts5-fifo.patch 应用失败: rc={res.returncode}")
        print("已应用 stmfts5-fifo.patch")
    else:
        print("stmfts5-fifo.patch 已应用，跳过")
    src = driver.read_text()
    src = patch_driver_perseus(src)
    driver.write_text(src)
    print("已应用 perseus FTS5 修复（复位时序/CONTROLLER_READY/sense-on/resume/shutdown）")

    dts = builddir / "arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts"
    if not dts.is_file():
        raise SystemExit(f"找不到 {dts}")
    patch_dts(dts)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
