#!/usr/bin/env python3
"""Verify the current standalone Merlin Clash V5 source snapshot."""

from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[1]
SOURCE_ROOT = REPO_ROOT / "src" / "merlinclash"
PACKAGE = REPO_ROOT / "release" / "MerlinClash_BoJi_v1.tar.gz"
PACKAGE_SHA256 = "43A8B06E931C2F2CACF7D9A4E76540AECB145B1991294CF47EC8428248F1C290"


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def text(relative: str) -> str:
    return (SOURCE_ROOT / relative).read_text(encoding="utf-8")


def validate() -> dict[str, object]:
    version = text("version").strip()
    web = text("webs/Module_merlinclash.asp")
    installer = text("install.sh")
    postinstall_metadata = text("scripts/clash_postinstall_metadata.sh")
    converter = text("scripts/clash_online_yaml4.sh")
    regular_update = text("scripts/clash_regular_update.sh")
    restart_update = text("scripts/clash_restart_update.sh")
    redir = text("yaml_dns/redirhost.yaml")
    bypass = text("yaml_dns/rhbypass.yaml")
    template_path = SOURCE_ROOT / "subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini"
    template_bytes = template_path.read_bytes()
    template = template_bytes.decode("utf-8")

    groups = {
        line.split("`", 1)[0].removeprefix("custom_proxy_group=")
        for line in template.splitlines()
        if line.startswith("custom_proxy_group=")
    }
    rule_count = sum(line.startswith("ruleset=") for line in template.splitlines())

    checks = {
        "version": version == "20260803",
        "page_title": '<div class="formfonttitle">Merlin Clash V5</div>' in web,
        "current_intro": "Ai修正版" in web and "版本号：20260803" in web,
        "intro_runtime_anchor": '<p id="dingyue2" style="display:none"></p>' in web,
        "core_display": 'dbus set merlinclash_clash_version="Meta v1.14.5 ARMv5"' in installer,
        "software_center_module_id": 'dbus set softcenter_module_merlinclash_name="merlinclash"' in installer,
        "software_center_postinstall_fix": (
            '/bin/sh /jffs/softcenter/scripts/clash_postinstall_metadata.sh' in installer
            and 'sleep 5' in postinstall_metadata
            and 'dbus set softcenter_module_merlinclash_title="Merlin Clash"' in postinstall_metadata
            and 'dbus set softcenter_module_merlinclash_version="20260803"' in postinstall_metadata
        ),
        "boji_menu": web.count('>波吉专用</option>') == 2,
        "boji_prefix": converter.count('_name="BoJi_"') == 5,
        "boji_groups": groups == {"🚀节点选择", "♻️自动选择", "🔯故障转移"},
        "boji_rules": rule_count == 387,
        "template_encoding": (
            not template_bytes.startswith(b"\xef\xbb\xbf")
            and b"\r" not in template_bytes
            and template_bytes.startswith(b"[custom]\n")
        ),
        "redir_host": "enhanced-mode: redir-host" in redir and "enhanced-mode: redir-host" in bypass,
        "dns_respects_rules": "respect-rules: true" in redir and "respect-rules: true" in bypass,
        "dns_http3_disabled": "prefer-h3: false" in redir and "prefer-h3: false" in bypass,
        "direct_then_proxy_update": (
            "MERLINCLASH_PROXY_RETRY=1" in regular_update
            and "直连与代理重试均失败，保留原配置不变" in regular_update
        ),
        "scheduled_restart_guard": (
            "MAX_WAIT=1800" in restart_update
            and "订阅更新完成时已重启Clash，跳过重复重启" in restart_update
        ),
        "dns_backup_baseline": "yaml_dns_backup_20260727" in installer,
        "legacy_core_permission": "[ -f /jffs/softcenter/merlinclash/core/clash.meta-linux-arm-v1.10.0.gz ] && chmod 644" in installer,
        "build_info": (SOURCE_ROOT / "BUILD_INFO.txt").is_file(),
        "package_present": PACKAGE.is_file(),
        "package_unchanged": PACKAGE.is_file() and sha256_file(PACKAGE) == PACKAGE_SHA256,
    }
    failed = [name for name, passed in checks.items() if not passed]
    if failed:
        raise AssertionError(f"source checks failed: {failed}")

    secret_patterns = {
        "private_key": re.compile(rb"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
        "github_token": re.compile(rb"(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})"),
        "api_key": re.compile(rb"sk-[A-Za-z0-9_-]{20,}"),
    }
    findings: list[str] = []
    for path in REPO_ROOT.rglob("*"):
        if not path.is_file() or path.suffix.lower() in {".gz", ".png", ".jpg", ".jpeg", ".woff", ".woff2", ".mmdb"}:
            continue
        data = path.read_bytes()
        if b"\x00" in data[:8192]:
            continue
        for name, pattern in secret_patterns.items():
            if pattern.search(data):
                findings.append(f"{name}: {path.relative_to(REPO_ROOT).as_posix()}")
    if findings:
        raise AssertionError(f"potential secrets found: {findings}")

    return {
        "version": version,
        "rules": rule_count,
        "custom_groups": sorted(groups),
        "source_files": sum(path.is_file() for path in SOURCE_ROOT.rglob("*")),
        "package_sha256": sha256_file(PACKAGE),
        "checks": checks,
        "secret_scan": "PASS",
    }


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    print(json.dumps(validate(), ensure_ascii=False, indent=2))
