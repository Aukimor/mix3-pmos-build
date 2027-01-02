# CI trigger #19 —— 修复 prepare-pmaports.sh 的 pkgrel 行（run 53308767375 失败原因）

run 53308767375 在第 10 步 Enable Landlock in kernel config 失败：
prepare-pmaports.sh 里的 pkgrel re.sub 行被上次提交误截断，且文件尾部被重复。
本次从父提交重新生成该文件，只改内核 pkgrel +1 → +2 的四行，其余不变。
