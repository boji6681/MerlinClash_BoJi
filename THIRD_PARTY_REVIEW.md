# 第三方组件审查

公开发布或再分发前，应逐项确认以下组件的来源、版本、许可证和署名要求。

| 组件 | 仓库位置 | 审查要求 |
|---|---|---|
| Merlin Clash 脚本与 Web UI | `src/merlinclash/` | 核对上游许可证与保留声明 |
| Mihomo/Clash 内核 | `src/merlinclash/bin/core/` | 核对二进制版本、许可证与再分发条件 |
| SubConverter | `src/merlinclash/bin/subconverter`、`src/merlinclash/subconverter/` | 核对版本、许可证和 NOTICE |
| client_linux | `src/merlinclash/bin/client_linux` | 核对来源与许可证 |
| YACD | `src/merlinclash/dashboard/yacd/` | 核对构建来源与许可证 |
| MetaCubeXD | `src/merlinclash/dashboard/metacubexd/` | 核对构建来源与许可证 |
| GeoIP/Country 数据 | `src/merlinclash/clash/` | 核对数据来源与再分发条款 |

在审查完成前，不声明整个项目采用统一开源许可证，不删除已有署名，也不把可访问源码表述为已获得所有第三方组件的公开再分发许可。

