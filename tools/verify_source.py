#!/usr/bin/env python3
"""Verify the MerlinClash_BoJi_V2 source snapshot and offline package."""

from __future__ import annotations

import hashlib
import io
import json
import re
import sys
import tarfile
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[1]
SOURCE_ROOT = REPO_ROOT / "src" / "merlinclash"
PACKAGE = REPO_ROOT / "release" / "MerlinClash_BoJi_20260812_V2.tar.gz"
PACKAGE_SHA256 = "1BA251210F18B5239848A43F3277C52D6E646120968B3C48D77764E51D991F6F"
CORE_SHA256 = "3A08D9B4B829E15CFC337E902F6D07115ED040E90C9F3EE8BFF541F343C49752"
SUBCONVERTER_SHA256 = "946A59A58A869E8EB86510A528E8B00626CCC94455582E2E207D357AA82F274F"
UNINSTALL_SHA256 = "D0C0062ADDF441366BB6A660608E4726D8D3E35A2B9EFCD8FC038C19F10885D6"
EXPECTED_SOURCE_FILES = 442
EXPECTED_DIRECTORIES = 27
EXPECTED_EXECUTABLES = 75


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def text(relative: str) -> str:
    return (SOURCE_ROOT / relative).read_text(encoding="utf-8")


def executable_mode(relative: Path) -> bool:
    return relative.suffix == ".sh" or relative.as_posix() in {
        "bin/clash",
        "bin/subconverter",
    }


def verify_archive() -> dict[str, object]:
    if not PACKAGE.is_file():
        raise AssertionError(f"package not found: {PACKAGE}")
    actual_sha = sha256_file(PACKAGE)
    if actual_sha != PACKAGE_SHA256:
        raise AssertionError(f"package SHA-256 mismatch: {actual_sha}")
    checksum_file = REPO_ROOT / "release" / "SHA256SUMS"
    expected_checksum_line = f"{PACKAGE_SHA256}  {PACKAGE.name}\n"
    if checksum_file.read_text(encoding="ascii") != expected_checksum_line:
        raise AssertionError("release/SHA256SUMS does not match the current package")

    source_files = sorted(path for path in SOURCE_ROOT.rglob("*") if path.is_file())
    source_dirs = sorted(path for path in SOURCE_ROOT.rglob("*") if path.is_dir())
    expected_names = {"merlinclash"}
    expected_names.update(
        f"merlinclash/{path.relative_to(SOURCE_ROOT).as_posix()}" for path in source_dirs
    )
    expected_names.update(
        f"merlinclash/{path.relative_to(SOURCE_ROOT).as_posix()}" for path in source_files
    )

    executable_count = 0
    with tarfile.open(PACKAGE, "r:gz") as archive:
        members = archive.getmembers()
        names = [member.name for member in members]
        if len(names) != len(set(names)):
            raise AssertionError("archive contains duplicate member names")
        if set(names) != expected_names:
            missing = sorted(expected_names - set(names))
            extra = sorted(set(names) - expected_names)
            raise AssertionError(f"archive member mismatch: missing={missing}, extra={extra}")
        for member in members:
            if member.issym() or member.islnk() or not (member.isfile() or member.isdir()):
                raise AssertionError(f"unexpected archive member type: {member.name}")
            if member.uid != 0 or member.gid != 0 or member.uname != "root" or member.gname != "root":
                raise AssertionError(f"unexpected owner metadata: {member.name}")
            if member.mtime != 0:
                raise AssertionError(f"non-deterministic mtime: {member.name}")
            if member.isdir():
                if member.mode != 0o755:
                    raise AssertionError(f"unexpected directory mode: {member.name}")
                continue
            relative = Path(member.name.removeprefix("merlinclash/"))
            expected_mode = 0o755 if executable_mode(relative) else 0o644
            if member.mode != expected_mode:
                raise AssertionError(f"unexpected file mode: {member.name}")
            if expected_mode == 0o755:
                executable_count += 1
            extracted = archive.extractfile(member)
            payload = extracted.read() if extracted is not None else b""
            source_payload = (SOURCE_ROOT / relative).read_bytes()
            if payload != source_payload:
                raise AssertionError(f"archive payload mismatch: {member.name}")

    if len(source_files) != EXPECTED_SOURCE_FILES:
        raise AssertionError(f"unexpected source file count: {len(source_files)}")
    if len(source_dirs) + 1 != EXPECTED_DIRECTORIES:
        raise AssertionError(f"unexpected directory count: {len(source_dirs) + 1}")
    if executable_count != EXPECTED_EXECUTABLES:
        raise AssertionError(f"unexpected executable count: {executable_count}")
    return {
        "sha256": actual_sha,
        "bytes": PACKAGE.stat().st_size,
        "members": len(expected_names),
        "files": len(source_files),
        "directories": len(source_dirs) + 1,
        "executables": executable_count,
    }


def validate() -> dict[str, object]:
    version = text("version").strip()
    web = text("webs/Module_merlinclash.asp")
    installer = text("install.sh")
    postinstall_metadata = text("scripts/clash_postinstall_metadata.sh")
    converter = text("scripts/clash_online_yaml4.sh")
    direct = text("scripts/clash_online_yaml.sh")
    updater = text("scripts/clash_update_sc.sh")
    launcher = text("bin/clash")
    clashconfig = text("clash/clashconfig.sh")
    filter_script = text("subconverter/snippets/core_v1145_compat_filter.js")
    regular_update = text("scripts/clash_regular_update.sh")
    restart_update = text("scripts/clash_restart_update.sh")
    redir = text("yaml_dns/redirhost.yaml")
    bypass = text("yaml_dns/rhbypass.yaml")
    template_path = SOURCE_ROOT / "subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini"
    template_bytes = template_path.read_bytes()
    template = template_bytes.decode("utf-8")
    compact_dir = SOURCE_ROOT / "subconverter/snippets/boji_rules"
    compact_hashes = {
        "ChinaAI.list": "79D055D8567AE3F243F195CF6B5CBBDB8501557C6B41E6CDF17FC213E78D0CFC",
        "GlobalAIPrimary.list": "F4BA82AF41193C6B3A485765A8BC9AF65239216A7594E4ADA8027699ACA890D1",
        "GlobalAIRegional.list": "10C8F93833C0EF33E185ECC73727BE2E703C9D078FC7D29D37EF5937D812C291",
        "GlobalMedia.list": "46F806DD59B18BE9277E63BA0B1914B85A6518FC6FB6EC224C906EFD2D25A55E",
    }
    foreign_brand = "\u6dd8\u661f\u7f51"
    foreign_prefix = "T" + "XW_"

    groups = {
        line.split("`", 1)[0].removeprefix("custom_proxy_group=")
        for line in template.splitlines()
        if line.startswith("custom_proxy_group=")
    }
    rule_count = sum(line.startswith("ruleset=") for line in template.splitlines())
    expanded_rules: list[str] = []
    compact_rule_count = 0
    for line in template.splitlines():
        if not line.startswith("ruleset="):
            continue
        match = re.fullmatch(
            r"ruleset=([^,]+),snippets/boji_rules/([^/]+\.list)", line
        )
        if not match:
            expanded_rules.append(line)
            continue
        group, name = match.groups()
        rule_lines = [
            item
            for item in (compact_dir / name).read_text(encoding="utf-8").splitlines()
            if item and not item.startswith("#")
        ]
        compact_rule_count += len(rule_lines)
        expanded_rules.extend(f"ruleset={group},[]{item}" for item in rule_lines)
    expanded_rules_sha256 = hashlib.sha256(
        ("\n".join(expanded_rules) + "\n").encode("utf-8")
    ).hexdigest().upper()

    checks = {
        "version": version == "20260812",
        "page_title": '<div class="formfonttitle">Merlin Clash BoJi V2</div>' in web,
        "fixed_intro": (
            'href="https://github.com/boji6681/MerlinClash_BoJi"' in web
            and "版本号：20260812" in web
            and "3.本插件适用于固件版本 B5.1.2 至 B5.1.9" in web
        ),
        "dynamic_notice_unchanged": (
            '<p id="dingyue2" style="display:none"></p>' in web
            and "https://gist.githubusercontent.com/zusterben/0bb8c4245ee0145cbf24de6170957f19/" in web
        ),
        "no_foreign_branding": foreign_brand not in web and foreign_prefix not in web,
        "core_display": 'dbus set merlinclash_clash_version="Meta v1.14.5 ARMv5"' in installer,
        "software_center_identity": (
            'dbus set softcenter_module_merlinclash_name="merlinclash"' in installer
            and 'dbus set softcenter_module_merlinclash_title="Merlin Clash"' in installer
        ),
        "software_center_postinstall_fix": (
            '/bin/sh /jffs/softcenter/scripts/clash_postinstall_metadata.sh' in installer
            and "sleep 5" in postinstall_metadata
            and 'dbus set softcenter_module_merlinclash_title="Merlin Clash"' in postinstall_metadata
            and 'dbus set softcenter_module_merlinclash_version="20260812"' in postinstall_metadata
        ),
        "boji_menu": web.count('>波吉专用</option>') == 2,
        "boji_prefix": converter.count('_name="BoJi_"') == 5,
        "boji_groups": groups == {"🚀节点选择", "♻️自动选择", "🔯故障转移"},
        "boji_template_entries": rule_count == 165,
        "boji_expanded_rules": (
            compact_rule_count == 226
            and len(expanded_rules) == 387
            and expanded_rules_sha256
            == "7E0661CDB9894249A12501DF4DEBAE86D5DB767C716A4DDF1BA09ABF9D07A968"
        ),
        "compact_rule_integrity": (
            compact_dir.is_dir()
            and {path.name for path in compact_dir.iterdir() if path.is_file()}
            == set(compact_hashes)
            and all(
                sha256_file(compact_dir / name) == expected
                and not (compact_dir / name).read_bytes().startswith(b"\xef\xbb\xbf")
                and b"\r" not in (compact_dir / name).read_bytes()
                for name, expected in compact_hashes.items()
            )
        ),
        "template_encoding": (
            not template_bytes.startswith(b"\xef\xbb\xbf")
            and b"\r" not in template_bytes
            and template_bytes.startswith(b"[custom]\n")
        ),
        "local_compat_filter": (
            "BOJI_CORE_FILTER_QUERY=" in converter
            and 'case "$upname" in' in converter
            and "BoJi_*.yaml)" in converter
            and 'type === "HYSTERIA2"' in filter_script
            and 'type === "TUIC"' in filter_script
        ),
        "direct_yaml_compat": (
            "count_direct_incompatible_proxies" in direct
            and "prepare_direct_yaml_for_import" in direct
            and '--data-urlencode "filter_script=path:$DIRECT_FILTER_FILE"' in direct
            and "validate_direct_group_coverage" in direct
        ),
        "compact_resource_self_heal": (
            'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_SOURCE_DIR"' in installer
            and 'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"' in installer
            and 'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"'
            in installer
            and 'cmp -s "$BOJI_RULE_TARGET" "$BOJI_RULE_BACKUP"' in installer
            and "validate_direct_compact_rule_dir" in direct
            and "validate_boji_compact_rule_dir" in converter
            and "validate_boji_update_compact_rule_dir" in updater
        ),
        "subconverter_memory_release": (
            "stop_subconverter_before_core_preflight || return 1" in converter
            and converter.index("stop_subconverter_before_core_preflight || return 1")
            < converter.index("/jffs/softcenter/bin/clash -t")
            and 'kill -9 "$SUBCONVERTER_PID"' in converter
            and "SubConverter已退出并释放内存" in converter
        ),
        "online_rule_update_165_fix": (
            '[ "$template_rules" = "165" ]' in updater
            and "BOJI_RULE_COUNT" not in updater
            and 'cp -f "$BOJI_COMPACT_RULE_BACKUP_DIR"/*.list' in updater
            and 'validate_boji_update_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"'
            in updater
        ),
        "core_preflight_and_diagnostics": (
            "MERLINCLASH_CORE_ERROR=" in launcher
            and "runtime-test-$$.yaml" in launcher
            and "MERLINCLASH_CORE_ERROR=" in clashconfig
            and "yaml_online_update.lock" in converter
            and "yaml_online_update.lock" in direct
        ),
        "install_filter_integrity": (
            "BOJI_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d" in installer
            and "DIRECT_YAML_EXPECTED_MD5=9a14b8b0e78a5eb2ff8541b325a31b9d" in installer
            and 'cp -f "$BOJI_FILTER_SOURCE" "$BOJI_FILTER_TARGET"' in installer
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
        "legacy_core_permission": "clash.meta-linux-arm-v1.10.0.gz" in installer,
        "build_info": (SOURCE_ROOT / "BUILD_INFO.txt").is_file(),
        "core_unchanged": sha256_file(SOURCE_ROOT / "bin/core/clash.meta-linux-armv5-v1.14.5.gz") == CORE_SHA256,
        "subconverter_unchanged": sha256_file(SOURCE_ROOT / "bin/subconverter") == SUBCONVERTER_SHA256,
        "uninstall_unchanged": sha256_file(SOURCE_ROOT / "uninstall.sh") == UNINSTALL_SHA256,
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
        if not path.is_file() or ".git" in path.parts or path.suffix.lower() in {
            ".gz", ".png", ".jpg", ".jpeg", ".woff", ".woff2", ".mmdb"
        }:
            continue
        data = path.read_bytes()
        if b"\x00" in data[:8192]:
            continue
        for name, pattern in secret_patterns.items():
            if pattern.search(data):
                findings.append(f"{name}: {path.relative_to(REPO_ROOT).as_posix()}")
    if findings:
        raise AssertionError(f"potential secrets found: {findings}")

    archive = verify_archive()
    return {
        "version": version,
        "template_entries": rule_count,
        "expanded_rules": len(expanded_rules),
        "expanded_rules_sha256": expanded_rules_sha256,
        "custom_groups": sorted(groups),
        "source_files": sum(path.is_file() for path in SOURCE_ROOT.rglob("*")),
        "core_sha256": CORE_SHA256,
        "subconverter_sha256": SUBCONVERTER_SHA256,
        "uninstall_sha256": UNINSTALL_SHA256,
        "archive": archive,
        "checks": checks,
        "secret_scan": "PASS",
    }


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    print(json.dumps(validate(), ensure_ascii=False, indent=2))
