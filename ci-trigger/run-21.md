# CI trigger #21 —— r4：保留 i2c14 dmas（r3 去掉 dmas 导致 GENI probe -ENODEV）

r3（commit 603fe035）已上机验证，启动后 dmesg：
  geni_i2c a98000.i2c: error -ENODEV: Failed to get tx DMA ch
i2c14 适配器没有注册，stmfts 完全没 probe。原因是该 QUP 硬件 FIFO 被禁用
（GENI_IF_DISABLE_RO.FIFO_IF_DISABLE=1），geni_i2c 必须走 GPI DMA；
disable-i2c-dma.py 的“删 dmas 走 FIFO”思路不成立，改为 no-op（保留 dmas）。
本版只保留 perseus FTS5 驱动修复（复位时序 500/100ms、CONTROLLER_READY 轮询、
scan mode 0xff + MS_MT_SENSE_ON(0x93)、resume 重启扫描、shutdown、原始 FIFO 日志），
内核 pkgrel +3 → +4（r4）。
