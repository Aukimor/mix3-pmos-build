# CI trigger #7 —— 内核缓存与 kernel-only 改动后的首次构建

验证 commit de29935f 引入的工作流改动：

- 新增 `Compute kernel cache key` / `Restore kernel package` 两个步骤；
- `workflow_dispatch` 增加 `task` 输入（full / kernel-only）；
- 本次由 push 触发，`inputs.task` 为空，按 full 分支完整构建。

注意：内核缓存首次运行必然 miss（之前没有缓存过 `$WORK/packages`），
所以这次仍是完整编译（约 60 分钟）；本轮的 job 结束时会保存缓存，
下一次同 key 的运行才能验证命中加速。
