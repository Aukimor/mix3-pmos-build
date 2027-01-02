# CI trigger #22 —— r5：FTS5 scan mode 改回 0x01（active multi-touch），去掉 0x93

r4（commit a9daf75d）上机结果：probe 正常、无 DMA 报错，但触摸时仍刷：
  FTS5 first event: ff ff ff ff ff ff ff ff
  FTS5 first event: 03 00 00 00 00 00 00 00   (CONTROLLER_READY，IC 反复复位)
  error code: 0xffffffffffff
触摸风暴后 0x49 彻底 NACK（需重启才恢复）。
对照：下游 fts_521 与 moonwater 的 stmfts5.c 都用 {0xA0,0x00,0x01} 启动扫描，
不发 0x93（FTS4 的 MS_MT_SENSE_ON）；xgd16 的 0xff+0x93 组合在本机导致 IC 复位。
本版保留复位时序 500/100ms 与 CONTROLLER_READY 轮询，input_open/resume 改用 0x01，
内核 pkgrel +4 → +5（r5）。
