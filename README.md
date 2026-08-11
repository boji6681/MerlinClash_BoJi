# Merlin Clash BoJi V1

面向 ASUS SBRAC3200P-R1 的 Merlin Clash 独立源码快照。

- 插件名称：`Merlin Clash`
- 页面标题：`Merlin Clash V5`
- 版本号：`20260803`
- 内核：`Mihomo Meta v1.14.5 ARMv5`
- 适用固件：`B5.1.2` 至 `B5.1.9`
- 本地转换模板：`波吉专用`
- 转换文件前缀：`BoJi_`

## 当前功能

1. 支持 Trojan 与 VLESS 节点。
2. Clash-Yaml 直接订阅在导入前使用 Mihomo v1.14.5 真实测试；遇到 Hysteria2/TUIC 时自动通过本地 SubConverter 重建兼容配置，保留 VLESS。
3. SubConverter 本地转换只显示“波吉专用”模板，并在生成策略组前过滤 Hysteria2/TUIC。
4. 波吉专用模板包含387条规则、3个自定义策略组以及 Mihomo 内置 `GLOBAL`。
5. Redir-Host DNS 模板启用规则感知解析，并关闭 DNS HTTP/3。
6. 运行时自动关闭不受目标固件支持的 TFO 配置。
7. Redir 与 TProxy-TCP 模式阻断客户端 QUIC，避免 UDP/443 绕过透明代理。
8. 每天06:00更新全部可订阅配置；每天06:10重启插件。
9. 安装日志保存在插件日志页面中。
10. 离线安装完成后自动校正软件中心显示标题和版本，避免被外层安装器回退为 `merlinclash` 与 `0.1`。
11. 转换结果必须通过不兼容协议残留、三分组节点覆盖和核心预检；失败时保留旧配置。
12. 启动配置错误会显示脱敏后的明确原因，原始诊断使用私有临时文件保存。

## 目录

- `src/merlinclash/`：完整插件源码与运行资源。
- `tools/build_package.py`：从当前源码生成独立离线安装包。
- `tools/verify_source.py`：当前源码静态校验。
- `docs/INSTALL.md`：安装和使用要求。
- `docs/BUILD.md`：本地构建与验证方法。
- `docs/FEATURES.md`：当前功能说明。
- `release/MerlinClash_BoJi_20260812_V1.tar.gz`：本分支独立离线安装包。

安装包校验：

- 大小：`17,266,703` 字节
- SHA-256：`A0AB32F27FF8AEB52760FD2C6CC0F68D29EEFF74B6D2F3D5E4E7C4C7559ECD64`

## 快速验证

```bash
python tools/verify_source.py
python tools/test_boji_v1.py
```

仅在明确需要生成新离线包时执行：

```bash
python tools/build_package.py --output release/MerlinClash_BoJi_20260812_V1.tar.gz
```

安装前请阅读 [安装说明](docs/INSTALL.md)。第三方组件及授权状态见 [THIRD_PARTY_REVIEW.md](THIRD_PARTY_REVIEW.md) 和 [NOTICE.md](NOTICE.md)。
