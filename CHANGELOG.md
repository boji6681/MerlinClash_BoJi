# Current Release

## MerlinClash_BoJi_V1

- 基于公开仓库 `main` 提交 `95c556d6f2fb4ee8ba06b9b547cc069d0b7c7b66` 创建独立分支，不修改 `main`。
- Mihomo Meta v1.14.5 ARMv5 内核与 ARM SubConverter 二进制保持原字节。
- 本地 SubConverter 转换在生成配置前排除 Hysteria2/TUIC，保留 VLESS，并继续使用“波吉专用”与 `BoJi_` 前缀。
- Clash-Yaml 直下载遇到 Hysteria2/TUIC 时自动用同一订阅地址和波吉三分组模板生成兼容配置；兼容 YAML 保持原样。
- 原样或重建配置都必须通过 Mihomo v1.14.5 导入前测试；重建结果还必须通过协议残留和 N/N+1/N 分组覆盖检查。
- 任一检查失败都拒绝导入并保留旧配置；订阅流程增加单实例锁、同步预处理和脱敏诊断。
- 保留 `clash_postinstall_metadata.sh` 软件中心标题/版本修复，以及未修复的无害 `music` ipset 清理提示。
- 首页固定说明中的“Ai修正版”链接到公开仓库，固件范围显示为 B5.1.2 至 B5.1.9；外部 Gist 动态公告不变。
- 独立离线包：`MerlinClash_BoJi_20260812_V1.tar.gz`，17,266,703 字节，SHA-256 `A0AB32F27FF8AEB52760FD2C6CC0F68D29EEFF74B6D2F3D5E4E7C4C7559ECD64`。

## 20260803

- 软件中心名称为 `Merlin Clash`，页面标题为 `Merlin Clash V5`。
- 修复外层离线安装器在插件安装完成后覆盖软件中心标题和版本的问题；安装后显示 `Merlin Clash` 和 `20260803`。
- 内部模块 ID 保持为 `merlinclash`，只修正软件中心面向用户的显示标题。
- 恢复页面初始化所需的隐藏订阅说明节点，确保本地转换界面正确隐藏在线后端地址。
- 内置 `Mihomo Meta v1.14.5 ARMv5`。
- 支持 Trojan 与 VLESS 节点。
- 提供“波吉专用”本地转换模板，生成配置使用 `BoJi_` 前缀。
- 模板包含387条规则和3个自定义策略组。
- 修正 Redir-Host DNS、订阅下载兼容性、运行时 TFO 以及 QUIC 旁路问题。
- 默认每天06:00更新全部配置，每天06:10重启插件。
- 日志页面支持查看安装日志。
- 保持 V5 已验证的 DNS 模板备份路径和旧核心文件兼容赋权逻辑。
