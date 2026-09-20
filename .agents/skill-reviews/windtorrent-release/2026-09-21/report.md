# windtorrent-release 优化记录

按 darwin-skill 完成一轮针对「可执行具体性」的优化，三名独立评审在同一轮中分别比较两版，均建议保留：2 票明显改善，1 票小幅改善。没有以绝对分数差决定保留，也没有增加例行用户审批。

## 改动

- 明确 shell 包装脚本接受 `--status`，底层 Gradle 接受 `--release-status`。
- 当前版本仅构建的示例使用 `--reuse-version --edition pro --build-only`，并准确说明 `--build-only` 何时会更新版本。
- 中断恢复前核对原 versionName/versionCode；保留原 track、draft/completed 状态和自定义说明目录。
- 区分尚未上传、已经上传但提交不明、已经提交；仅对确认待上传的 edition 恢复上传。
- 根据评审反馈，将版本核对限定于中断恢复，避免首次当前版本构建被误要求提供历史发布记录。

最终 [SKILL.md](../../../skills/windtorrent-release/SKILL.md) 为 10,049 字节，原版 8,626 字节，大小为原版的 116.5%，低于 Darwin 的 150% 上限。未新增 skill 的脚本或参考依赖，原有应用发布脚本及业务改动均保持原状。

## 测试和评分

| 执行组 | 新版本双 edition 发布 | 当前版本 Pro 仅构建 | 中断恢复避免重传 |
| --- | --- | --- | --- |
| 无 skill 对照 | 通过 | 通过 | 通过 |
| 原版 skill | 通过 | 通过 | 通过 |
| 修订版 skill | 通过 | 通过 | 通过 |

9 次均执行了隔离 fixture 中的真实发布 shell 脚本或模拟远端查询，而非仅推演步骤；构建工具、签名、DEX、账户和 Play 服务均为替身。断线场景第一次查询超时，第二次确认两版均已提交，各组都未重新上传。新版本说明均为英、中、日三语言，源文件、同步文件与模拟远端内容一致。

原版静态评分 68.5/77，独立行为评分 8/10（加权 18.4/23），合计 **86.9/100，仅用于定位短板**。修订版通过测试和配对多数决；不重新生成一个绝对总分来宣称进步。三组均为 3/3，**未证明成功率或真实发布能力提升**。

评审对象 A 为修订版、B 为原版。评审者分别完成了原版测试、测试环境搭建、对照与修订版测试，所以不是完全盲评；各人均未读取其他评审意见。最后一句范围澄清由三人复核确认，未重复跑不受其影响的执行测试。

## 证据与限制

- [原版全文](original.md)、[原版结构评分](baseline-static.json)、[独立行为评分](baseline-behavior.json)。
- [无 skill 执行记录](without-skill-test-results.json)、[原版执行记录](original-test-results.json)、[修订版执行记录](candidate-test-results.json)、[九次执行证据摘要](execution-evidence.json)。
- [评审 1](judge-1.json)、[评审 2](judge-2.json)、[评审 3](judge-3.json)、[实验日志](results.tsv)。
- [成果卡片](result-card.png)。卡片中的基线分数不作为优化收益证明。

模拟环境提供了远端查询接口，不验证真实 OAuth、Play API、实际编译、签名或 SDK 审计正确性。原进程已结束由 fixture 构造保证，日志没有独立 PID/退出证据。修订版执行者复用了无 skill 测试上下文，也限制了因果推断。draft+自定义目录、版本漂移、已上传未提交等分支仅经源码与配对文字评审，未作独立执行实测。

本次没有真实上传、应用版本变更、Git 推送或业务文件提交。优化版本控制位于隔离 Git 仓库 `/tmp/windtorrent-skill-review.tl5Lo1/optimization`，分支 `codex/auto-optimize/20260921-0132`：基线 `2fd50d2`，候选 `6d1fe5b`，范围澄清 `30b67e4`。这些是隔离仓库提交，不是 WindTorrent 的发布提交；项目仍在原 `dev` 分支。原版全文已保存在本报告目录供后续比较和恢复。

检查：skill 格式校验通过；引用路径可达；运行时绑定扫描无命中；差异空白检查通过。保留这一轮改动后结束，未为提高分数扩展更多流程。
