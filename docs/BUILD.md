# 构建与验证

构建和验证均在本地完成。

## 静态校验

```bash
python tools/verify_source.py
```

## Shell 语法

在提供 `sh` 的环境中执行：

```bash
sh -n src/merlinclash/install.sh
sh -n src/merlinclash/uninstall.sh
sh -n src/merlinclash/clash/clashconfig.sh
```

## 生成离线安装包

只有在明确需要新安装包时才执行：

```bash
python tools/build_package.py --output release/MerlinClash_BoJi_v1.tar.gz
```

构建器从 `src/merlinclash/` 读取当前源码，生成顶层目录为 `merlinclash/` 的确定性 `tar.gz`，不会覆盖已经存在的文件。
