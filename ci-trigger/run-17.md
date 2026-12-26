# CI trigger #17 —— 电源键切换熄屏/亮屏

perseus-tweaks pkgrel=2：新增 perseus-keyd（evtest --grab 独占 PMIC pwrkey），
短按电源键切换 fb blank；用 --grab 是因为内核 VT 会把任何按键当唤醒，
不独占的话刚写下的 blank 会被同一次按键撤销。

同时装入 systemd unit 与 openrc init.d，post-install 按 image 实际 init 自动 enable；
depends 增加 evtest（Alpine community）。
