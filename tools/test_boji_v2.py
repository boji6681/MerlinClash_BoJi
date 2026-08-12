#!/usr/bin/env python3
"""Local static and behavior-focused tests for MerlinClash_BoJi_V2."""

from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src" / "merlinclash"
SH = Path(
    os.environ.get(
        "MC_BOJI_SH",
        r"C:\Users\Administrator\.cache\codex-runtimes\codex-primary-runtime"
        r"\dependencies\native\git\usr\bin\sh.exe",
    )
)
NODE = Path(
    os.environ.get(
        "MC_BOJI_NODE",
        r"C:\Users\Administrator\.cache\codex-runtimes\codex-primary-runtime"
        r"\dependencies\node\bin\node.exe",
    )
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def run(command: list[str], *, cwd: Path = ROOT) -> subprocess.CompletedProcess[str]:
    environment = os.environ.copy()
    environment["PATH"] = str(SH.parent) + os.pathsep + environment.get("PATH", "")
    result = subprocess.run(
        command,
        cwd=cwd,
        env=environment,
        text=True,
        encoding="utf-8",
        errors="replace",
        capture_output=True,
        check=False,
    )
    if result.returncode:
        raise AssertionError(
            f"command failed ({result.returncode}): {command}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def extract_shell_function(text: str, name: str) -> str:
    match = re.search(rf"(?ms)^{re.escape(name)}\(\)\s*\{{.*?^\}}", text)
    assert match, f"shell function not found: {name}"
    return match.group(0)


def test_shell_syntax_and_encoding() -> None:
    shell_files = [
        SRC / "bin" / "clash",
        SRC / "clash" / "clashconfig.sh",
        SRC / "install.sh",
        SRC / "uninstall.sh",
        SRC / "scripts" / "clash_online_yaml.sh",
        SRC / "scripts" / "clash_online_yaml4.sh",
        SRC / "scripts" / "clash_update_sc.sh",
    ]
    assert SH.is_file(), f"Git sh not found: {SH}"
    for path in shell_files:
        payload = path.read_bytes()
        assert not payload.startswith(b"\xef\xbb\xbf"), f"UTF-8 BOM: {path}"
        assert b"\r" not in payload, f"CR line ending: {path}"
        run([str(SH), "-n", str(path)])


def test_filter_javascript() -> None:
    assert NODE.is_file(), f"Node.js not found: {NODE}"
    filter_path = SRC / "subconverter" / "snippets" / "core_v1145_compat_filter.js"
    source = filter_path.read_text(encoding="utf-8")
    cases = [
        ({"ProxyInfo": json.dumps({"Type": 12})}, True, "remove numeric Hysteria2"),
        ({"ProxyInfo": json.dumps({"Type": 13})}, True, "remove numeric TUIC"),
        ({"ProxyInfo": json.dumps({"Type": 10})}, False, "retain numeric VLESS"),
        ({"ProxyInfo": json.dumps({"Type": 4})}, False, "retain numeric Trojan"),
        ({"ProxyInfo": json.dumps({"Type": "hysteria-2"})}, True, "remove string Hysteria2"),
        ({"ProxyInfo": json.dumps({"Type": "hy2"})}, True, "remove string HY2"),
        ({"ProxyInfo": json.dumps({"Type": "tuic"})}, True, "remove string TUIC"),
        ({"ProxyInfo": json.dumps({"Type": "VLESS"})}, False, "retain string VLESS"),
        ({"ProxyInfo": json.dumps({"Type": "VMess"})}, False, "retain VMess"),
        ({"ProxyInfo": "not-json"}, False, "retain malformed metadata"),
        ({"type": "tuic"}, True, "remove direct lowercase TUIC"),
        ({"Protocol": "vless"}, False, "retain direct VLESS fallback"),
        ({}, False, "retain unknown type"),
    ]
    harness = source + "\n" + f"const cases = {json.dumps(cases)};\n" + r"""
for (const [node, expected, label] of cases) {
    const actual = filter(node);
    if (actual !== expected) {
        throw new Error(`${label}: expected ${expected}, got ${actual}`);
    }
}
const retainedTypes = [10, 12, 13, 4].filter(
    type => !filter({ProxyInfo: JSON.stringify({Type: type})})
);
if (JSON.stringify(retainedTypes) !== JSON.stringify([10, 4])) {
    throw new Error(`remove_if semantics: retained ${JSON.stringify(retainedTypes)}`);
}
console.log(`filter cases: ${cases.length} PASS`);
"""
    result = run([str(NODE), "-e", harness])
    assert "PASS" in result.stdout


def test_compact_boji_rule_semantics() -> None:
    template_path = (
        SRC
        / "subconverter"
        / "ruleconfig"
        / "ACL4SSR_Online_Mini_MultiCountry.ini"
    )
    compact_template = template_path.read_text(encoding="utf-8")
    compact_rules = [
        line for line in compact_template.splitlines() if line.startswith("ruleset=")
    ]
    assert len(compact_rules) == 165

    expected_hashes = {
        "ChinaAI.list": "79D055D8567AE3F243F195CF6B5CBBDB8501557C6B41E6CDF17FC213E78D0CFC",
        "GlobalAIPrimary.list": "F4BA82AF41193C6B3A485765A8BC9AF65239216A7594E4ADA8027699ACA890D1",
        "GlobalAIRegional.list": "10C8F93833C0EF33E185ECC73727BE2E703C9D078FC7D29D37EF5937D812C291",
        "GlobalMedia.list": "46F806DD59B18BE9277E63BA0B1914B85A6518FC6FB6EC224C906EFD2D25A55E",
    }
    compact_dir = SRC / "subconverter" / "snippets" / "boji_rules"
    assert {path.name for path in compact_dir.iterdir() if path.is_file()} == set(
        expected_hashes
    )
    for name, expected_hash in expected_hashes.items():
        path = compact_dir / name
        assert sha256(path) == expected_hash
        payload = path.read_bytes()
        assert not payload.startswith(b"\xef\xbb\xbf")
        assert b"\r" not in payload
        assert payload.startswith(b"# Merlin Clash BoJi compact rules\n")

    expanded_rules: list[str] = []
    compact_rule_count = 0
    for line in compact_rules:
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

    assert compact_rule_count == 226
    assert len(expanded_rules) == 387
    expanded_payload = ("\n".join(expanded_rules) + "\n").encode("utf-8")
    assert hashlib.sha256(expanded_payload).hexdigest().upper() == (
        "7E0661CDB9894249A12501DF4DEBAE86D5DB767C716A4DDF1BA09ABF9D07A968"
    ), "compaction changed the BoJi V1 rule bytes or order"


def test_exact_residual_guard() -> None:
    online_path = SRC / "scripts" / "clash_online_yaml4.sh"
    online = online_path.read_text(encoding="utf-8")
    function = extract_shell_function(online, "count_boji_incompatible_proxies")
    fixtures = {
        "mixed-flow.yaml": (
            "proxies:\n"
            "  - {name: 'tuic helper name', type: vless, server: a}\n"
            "  - {name: h2, type: hysteria2, server: b}\n"
            "  - {name: t5, type: tuic, server: c}\n"
            "proxy-groups:\n  - name: test\n",
            "1:1",
        ),
        "name-only.yaml": (
            "proxies:\n"
            "  - name: 'type: tuic'\n    type: vless\n"
            "  - name: Hysteria2\n    type: vmess\n"
            "rules:\n  - MATCH,DIRECT\n",
            "0:0",
        ),
        "quoted-block.yaml": (
            "proxies:\n"
            "  - name: one\n    type: 'HYSTERIA2'\n"
            "  - name: two\n    type: \"TUIC\"\n"
            "rules:\n  - MATCH,DIRECT\n",
            "1:1",
        ),
        "legacy-hysteria.yaml": (
            "proxies:\n  - {name: old, type: hysteria, server: a}\n"
            "rules:\n  - MATCH,DIRECT\n",
            "0:0",
        ),
    }
    rejected_fixtures = {
        "missing-proxies.yaml": "rules:\n  - MATCH,DIRECT\n",
        "anchored-proxies.yaml": (
            "proxies: &proxy-anchor\n"
            "  - {name: h2, type: hysteria2, server: a}\n"
            "rules:\n  - MATCH,DIRECT\n"
        ),
    }
    with tempfile.TemporaryDirectory(prefix="mc-v6-guard-") as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        script_lines = ["#!/bin/sh", function]
        for index, (name, (content, expected)) in enumerate(fixtures.items()):
            fixture = temp_dir / name
            fixture.write_text(content, encoding="utf-8", newline="\n")
            script_lines.extend(
                [
                    f'result_{index}=$(count_boji_incompatible_proxies "{fixture.as_posix()}")',
                    f'[ "$result_{index}" = "{expected}" ] || {{ echo "{name}:$result_{index}"; exit 1; }}',
                ]
            )
        for index, (name, content) in enumerate(rejected_fixtures.items()):
            fixture = temp_dir / name
            fixture.write_text(content, encoding="utf-8", newline="\n")
            script_lines.extend(
                [
                    f'if rejected_{index}=$(count_boji_incompatible_proxies "{fixture.as_posix()}"); then',
                    f'  echo "{name}:unexpected-success:$rejected_{index}"; exit 1',
                    "fi",
                ]
            )
        script_lines.append('echo "residual guard cases: PASS"')
        harness = temp_dir / "guard-test.sh"
        harness.write_text("\n".join(script_lines) + "\n", encoding="utf-8", newline="\n")
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def test_exact_error_sanitizer() -> None:
    launcher = (SRC / "bin" / "clash").read_text(encoding="utf-8")
    function = extract_shell_function(launcher, "safe_core_error")
    cases = [
        (
            'time="x" level=error msg="proxy 6: unsupport proxy type: hysteria2"\n',
            "proxy 6: 当前Mihomo v1.14.5不支持协议hysteria2（原始错误：unsupport proxy type）",
        ),
        (
            'time="x" level=error msg="proxy 0: key \'token\' missing"\n',
            "proxy 0: TUIC节点缺少v1.14.5要求的token（疑似TUIC V5）",
        ),
        (
            'time="x" level=error msg="failed URL https://secret.example/path"\n',
            "当前YAML未通过Mihomo v1.14.5配置测试；详细原因仅保留在受限诊断日志中",
        ),
        (
            'time="x" level=error msg="mapping values are not allowed here"\n',
            "当前YAML未通过Mihomo v1.14.5配置测试；详细原因仅保留在受限诊断日志中",
        ),
        (
            'time="x" level=error msg="dial failed token=top-secret"\n',
            "当前YAML未通过Mihomo v1.14.5配置测试；详细原因仅保留在受限诊断日志中",
        ),
    ]
    with tempfile.TemporaryDirectory(prefix="mc-v6-errors-") as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        script_lines = ["#!/bin/sh", function]
        for index, (content, expected) in enumerate(cases):
            log = temp_dir / f"error-{index}.log"
            log.write_text(content, encoding="utf-8", newline="\n")
            script_lines.extend(
                [
                    f'result_{index}=$(safe_core_error "{log.as_posix()}")',
                    f'[ "$result_{index}" = "{expected}" ] || {{ echo "case {index}:$result_{index}"; exit 1; }}',
                ]
            )
        script_lines.append('echo "safe error cases: PASS"')
        harness = temp_dir / "error-test.sh"
        harness.write_text("\n".join(script_lines) + "\n", encoding="utf-8", newline="\n")
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def test_install_package_preflight() -> None:
    install = (SRC / "install.sh").read_text(encoding="utf-8")
    filter_value_reader = extract_shell_function(install, "read_enable_filter_value")
    ruleset_value_reader = extract_shell_function(install, "read_ruleset_limit_value")
    compact_rule_validator = extract_shell_function(
        install, "validate_boji_compact_rule_dir"
    )
    function = extract_shell_function(install, "validate_boji_v2_package_inputs")
    filter_source = (
        SRC / "subconverter" / "snippets" / "core_v1145_compat_filter.js"
    ).read_text(encoding="utf-8")
    direct_source = (SRC / "scripts" / "clash_online_yaml.sh").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory(prefix="mc-boji-v2-install-") as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        filter_path = temp_dir / "filter.js"
        direct_path = temp_dir / "clash_online_yaml.sh"
        pref_path = temp_dir / "pref.toml"
        compact_rule_dir = temp_dir / "boji_rules"
        compact_rule_dir.mkdir()
        compact_reference_dir = SRC / "subconverter" / "snippets" / "boji_rules"
        for source in compact_reference_dir.iterdir():
            if source.is_file():
                (compact_rule_dir / source.name).write_bytes(source.read_bytes())
        filter_path.write_text(filter_source, encoding="utf-8", newline="\n")
        direct_path.write_text(direct_source, encoding="utf-8", newline="\n")
        pref_path.write_text(
            'api_access_token = "password"\n'
            '\t enable_filter = false   # request-scoped filter remains separate\n',
            encoding="utf-8",
            newline="\n",
        )
        script = f'''#!/bin/sh
{filter_value_reader}
{ruleset_value_reader}
{compact_rule_validator}
{function}
echo_date() {{ printf '%s\n' "$*"; }}
tr() {{ return 99; }}
FILTER_REFERENCE="{(SRC / 'subconverter' / 'snippets' / 'core_v1145_compat_filter.js').as_posix()}"
DIRECT_REFERENCE="{(SRC / 'scripts' / 'clash_online_yaml.sh').as_posix()}"
COMPACT_REFERENCE_DIR="{compact_reference_dir.as_posix()}"
md5sum() {{
    if cmp -s "$1" "$FILTER_REFERENCE"; then
        printf '%s  %s\n' 'a1f51a8a42377a0aeff98b08d9a7326d' "$1"
    elif cmp -s "$1" "$DIRECT_REFERENCE"; then
        printf '%s  %s\n' '9a14b8b0e78a5eb2ff8541b325a31b9d' "$1"
    elif cmp -s "$1" "$COMPACT_REFERENCE_DIR/${{1##*/}}"; then
        case "${{1##*/}}" in
            ChinaAI.list) value=fb3751a3bb90f949b19f3597a61c3172 ;;
            GlobalAIPrimary.list) value=eef8f0c76c92d4cd92924345f19a7df0 ;;
            GlobalAIRegional.list) value=a5eaff9693fc8b87c2114e56de811a0f ;;
            GlobalMedia.list) value=8812f36334914c8ceb532e6ca9820a40 ;;
            *) value=00000000000000000000000000000000 ;;
        esac
        printf '%s  %s\n' "$value" "$1"
    else
        printf '%s  %s\n' '00000000000000000000000000000000' "$1"
    fi
}}
BOJI_FILTER_SOURCE="{filter_path.as_posix()}"
BOJI_PREF_SOURCE="{pref_path.as_posix()}"
BOJI_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d
BOJI_COMPACT_RULE_SOURCE_DIR="{compact_rule_dir.as_posix()}"
DIRECT_YAML_SOURCE="{direct_path.as_posix()}"
DIRECT_YAML_EXPECTED_MD5=9a14b8b0e78a5eb2ff8541b325a31b9d
validate_boji_v2_package_inputs || exit 11
printf 'damaged\n' > "$DIRECT_YAML_SOURCE"
if validate_boji_v2_package_inputs; then exit 17; fi
cp "{(SRC / 'scripts' / 'clash_online_yaml.sh').as_posix()}" "$DIRECT_YAML_SOURCE"
printf '%s\n' '  max_allowed_rulesets = 512   # old BusyBox-safe numeric parse' > "{(temp_dir / 'ruleset-pref.toml').as_posix()}"
[ "$(read_ruleset_limit_value "{(temp_dir / 'ruleset-pref.toml').as_posix()}")" = "512" ] || exit 16
for value in true falsex ''; do
    if [ -n "$value" ]; then
        printf '%s\n' 'api_access_token = "password"' "enable_filter = $value" > "$BOJI_PREF_SOURCE"
    else
        printf '%s\n' 'api_access_token = "password"' > "$BOJI_PREF_SOURCE"
    fi
    if validate_boji_v2_package_inputs; then exit 12; fi
done
printf '%s\n' 'api_access_token = "password"' '  enable_filter = false   ' > "$BOJI_PREF_SOURCE"
validate_boji_v2_package_inputs || exit 13
printf 'damaged\n' > "$BOJI_COMPACT_RULE_SOURCE_DIR/ChinaAI.list"
if validate_boji_v2_package_inputs; then exit 18; fi
cp "$COMPACT_REFERENCE_DIR/ChinaAI.list" "$BOJI_COMPACT_RULE_SOURCE_DIR/ChinaAI.list"
validate_boji_v2_package_inputs || exit 19
printf 'damaged\n' > "$BOJI_FILTER_SOURCE"
if validate_boji_v2_package_inputs; then exit 14; fi
cp "{(SRC / 'subconverter' / 'snippets' / 'core_v1145_compat_filter.js').as_posix()}" "$BOJI_FILTER_SOURCE"
printf '%s\n' 'api_access_token = "wrong"' 'enable_filter = false' > "$BOJI_PREF_SOURCE"
if validate_boji_v2_package_inputs; then exit 15; fi
echo 'install preflight cases: PASS'
'''
        harness = temp_dir / "install-preflight-test.sh"
        harness.write_text(script, encoding="utf-8", newline="\n")
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def test_static_scope_and_immutable_binaries() -> None:
    online = (SRC / "scripts" / "clash_online_yaml4.sh").read_text(encoding="utf-8")
    launcher = (SRC / "bin" / "clash").read_text(encoding="utf-8")
    pref = (SRC / "subconverter" / "pref.example.toml").read_text(encoding="utf-8")
    web = (SRC / "webs" / "Module_merlinclash.asp").read_text(encoding="utf-8")
    install = (SRC / "install.sh").read_text(encoding="utf-8")
    updater = (SRC / "scripts" / "clash_update_sc.sh").read_text(encoding="utf-8")

    assert (SRC / "version").read_text(encoding="utf-8").strip() == "20260812"
    assert '<div class="formfonttitle">Merlin Clash BoJi V2</div>' in web
    assert 'href="https://github.com/boji6681/MerlinClash_BoJi"' in web
    assert ">Ai修正版</a>" in web
    assert "3.本插件适用于固件版本 B5.1.2 至 B5.1.9" in web
    foreign_brand = "\u6dd8\u661f\u7f51"
    foreign_prefix = "T" + "XW_"
    assert foreign_brand not in web and foreign_prefix not in web
    assert "enable_filter = false" in pref
    expected_query = (
        "filter_script=path%3A%2Fjffs%2Fsoftcenter%2Fmerlinclash%2Fsubconverter"
        "%2Fsnippets%2Fcore_v1145_compat_filter.js&token=password"
    )
    assert expected_query in online
    expected_calls = {
        "start_online_update_hnd": 1,
        "start_dc_online_update_hnd": 1,
        "start_regular_update_hnd": 1,
        "start_online_update_384": 0,
        "start_regular_update_384": 0,
    }
    for function_name, expected_count in expected_calls.items():
        function = extract_shell_function(online, function_name)
        actual_count = function.count(
            "append_boji_core_filter || failed_warning_clash"
        )
        assert actual_count == expected_count, (
            f"{function_name}: expected {expected_count} filter calls, got {actual_count}"
        )
        if expected_count:
            assert '生成订阅链接：$links' not in function
            assert 'redact_subconverter_link "$links"' in function
    assert "MERLINCLASH_CORE_ERROR=" in launcher
    assert "runtime-test-$$.yaml" in launcher
    assert "core-test-$$.log" in launcher
    assert "clash.new.$$" in launcher and 'runtime_root/clash.new"' not in launcher
    assert "MERLINCLASH_CORE_DIAGNOSTIC=" in launcher
    assert "umask 077" in launcher
    assert "trap cleanup_test_files 0" in launcher
    assert "trap 'cleanup_test_files; exit 1' 1 2 15" in launcher
    assert "echo \"v1.14.5\" > \"$ACTIVE_FILE\"\n\texec \"$CANDIDATE_BIN\" -t" not in launcher
    assert 'core_import_test_$$.log' in online
    assert 'set_lock || exit 1' in online
    assert 'chmod 600 "$SUBCONVERTER_LOG"' in online
    assert 'SUBCONVERTER_PID=$!' in online
    assert 'kill -0 "$SUBCONVERTER_PID"' in online
    assert 'exec 9>&-' in online
    compatibility = extract_shell_function(online, "validate_boji_core_compatibility")
    stop_before_preflight = extract_shell_function(
        online, "stop_subconverter_before_core_preflight"
    )
    assert compatibility.count(
        "stop_subconverter_before_core_preflight || return 1"
    ) == 1
    assert compatibility.index("stop_subconverter_before_core_preflight") < (
        compatibility.index("/jffs/softcenter/bin/clash -t")
    )
    assert 'kill "$SUBCONVERTER_PID"' in stop_before_preflight
    assert 'kill -9 "$SUBCONVERTER_PID"' in stop_before_preflight
    assert 'wait "$SUBCONVERTER_PID"' in stop_before_preflight
    assert 'SUBCONVERTER_PID=""' in stop_before_preflight
    assert "SubConverter已退出并释放内存" in stop_before_preflight
    assert '订阅地址是：$merlinc_link' not in online
    assert '生成订阅链接：$links' not in online
    assert 'redact_subconverter_link "$links"' in online
    assert "BOJI_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d" in install
    assert "DIRECT_YAML_EXPECTED_MD5=9a14b8b0e78a5eb2ff8541b325a31b9d" in install
    assert 'DIRECT_YAML_SOURCE=${DIR}/scripts/clash_online_yaml.sh' in install
    assert 'DIRECT_YAML_TARGET=/jffs/softcenter/scripts/clash_online_yaml.sh' in install
    assert 'cp -f "$BOJI_FILTER_SOURCE" "$BOJI_FILTER_TARGET"' in install
    assert 'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_SOURCE_DIR"' in install
    assert 'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"' in install
    assert 'validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"' in install
    assert 'cmp -s "$BOJI_RULE_TARGET" "$BOJI_RULE_BACKUP"' in install
    assert "保护副本写入校验失败" in install
    assert "165个模板入口承载原387条规则" in install
    assert "/jffs/softcenter/merlinclash/subconverter/snippets" in install
    assert "grep -Fq" not in install
    assert "tr -d '[:space:]'" not in install
    assert install.count('read_enable_filter_value "$BOJI_PREF_SOURCE"') == 1
    assert install.count('read_enable_filter_value "$BOJI_PREF_TARGET"') == 1
    assert install.count('read_ruleset_limit_value "$BOJI_PREF_TARGET"') == 1
    assert install.index("validate_boji_v2_package_inputs; then") < install.index(
        'echo_date "清理旧文件"'
    )
    assert 'template_rules=$(grep -c' in updater
    assert '[ "$template_rules" = "165" ]' in updater
    assert "BOJI_RULE_COUNT" not in updater
    assert 'validate_boji_update_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"' in updater
    assert 'validate_boji_update_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"' in updater
    assert 'cp -f "$BOJI_COMPACT_RULE_BACKUP_DIR"/*.list' in updater

    expected_hashes = {
        SRC / "bin" / "core" / "clash.meta-linux-armv5-v1.14.5.gz":
            "3A08D9B4B829E15CFC337E902F6D07115ED040E90C9F3EE8BFF541F343C49752",
        SRC / "bin" / "subconverter":
            "946A59A58A869E8EB86510A528E8B00626CCC94455582E2E207D357AA82F274F",
    }
    for path, expected in expected_hashes.items():
        assert sha256(path) == expected, f"immutable binary changed: {path}"

    assert sha256(SRC / "uninstall.sh") == (
        "D0C0062ADDF441366BB6A660608E4726D8D3E35A2B9EFCD8FC038C19F10885D6"
    ), "uninstall.sh changed; the pending ipset warning must remain unfixed"


def test_exact_filter_scope() -> None:
    online = (SRC / "scripts" / "clash_online_yaml4.sh").read_text(encoding="utf-8")
    redact_function = extract_shell_function(online, "redact_subconverter_link")
    validate_function = extract_shell_function(online, "validate_boji_filter_file")
    append_function = extract_shell_function(online, "append_boji_core_filter")
    expected_query = (
        "filter_script=path%3A%2Fjffs%2Fsoftcenter%2Fmerlinclash%2Fsubconverter"
        "%2Fsnippets%2Fcore_v1145_compat_filter.js&token=password"
    )
    with tempfile.TemporaryDirectory(prefix="mc-v6-scope-") as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        filter_file = temp_dir / "filter.js"
        filter_file.write_text(
            'function filter(node) {\n'
            '  return type === "HYSTERIA2" || type === "TUIC";\n'
            '}\n',
            encoding="utf-8",
            newline="\n",
        )
        script = f'''#!/bin/sh
{redact_function}
{validate_function}
{append_function}
boji_log() {{ :; }}
BOJI_CORE_FILTER_FILE="{filter_file.as_posix()}"
BOJI_CORE_FILTER_QUERY='{expected_query}'
boji_config='config=ruleconfig%2FACL4SSR_Online_Mini_MultiCountry.ini'

raw_link='http://127.0.0.1:25500/sub?target=clash&url=https%3A%2F%2Fexample.test%2Fsecret&config=x&token=password'
safe_link=$(redact_subconverter_link "$raw_link")
expected_safe='http://127.0.0.1:25500/sub?target=clash&url=[redacted]&config=x&token=[redacted]'
[ "$safe_link" = "$expected_safe" ] || exit 10

subscription_type=4
_name=BoJi_
links="http://127.0.0.1/sub?$boji_config"
append_boji_core_filter
[ "$links" = "http://127.0.0.1/sub?$boji_config&{expected_query}" ] || exit 11

subscription_type=4
_name=ACL4SSR_
links='http://127.0.0.1/sub?config=ruleconfig%2FACL4SSR_Online.ini'
before=$links
append_boji_core_filter
[ "$links" = "$before" ] || exit 12

subscription_type=6
_name=CUS_
links="http://127.0.0.1/sub?$boji_config"
before=$links
append_boji_core_filter
[ "$links" = "$before" ] || exit 13

subscription_type=7
_name=MY_
links="http://remote.example/?next=$boji_config"
before=$links
append_boji_core_filter
[ "$links" = "$before" ] || exit 14

subscription_type=4
_name=BoJi_
links='http://127.0.0.1/sub?config=ruleconfig%2FOther.ini'
before=$links
append_boji_core_filter
[ "$links" = "$before" ] || exit 15
echo 'filter scope cases: PASS'
'''
        harness = temp_dir / "filter-scope-test.sh"
        harness.write_text(script, encoding="utf-8", newline="\n")
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def test_subconverter_stops_before_core_preflight() -> None:
    online = (SRC / "scripts" / "clash_online_yaml4.sh").read_text(encoding="utf-8")
    function = extract_shell_function(
        online, "stop_subconverter_before_core_preflight"
    )
    with tempfile.TemporaryDirectory(
        prefix="mc-boji-v2-memory-release-"
    ) as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        harness = temp_dir / "memory-release-test.sh"
        harness.write_text(
            "#!/bin/sh\n"
            "boji_log() { printf '%s\\n' \"$*\"; }\n"
            + function
            + "\n"
            + "sleep 30 &\n"
            + "SUBCONVERTER_PID=$!\n"
            + "original_pid=$SUBCONVERTER_PID\n"
            + "stop_subconverter_before_core_preflight || exit 31\n"
            + "[ -z \"$SUBCONVERTER_PID\" ] || exit 32\n"
            + "if kill -0 \"$original_pid\" >/dev/null 2>&1; then exit 33; fi\n"
            + "if stop_subconverter_before_core_preflight; then exit 34; fi\n"
            + "echo 'SubConverter memory release: PASS'\n",
            encoding="utf-8",
            newline="\n",
        )
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def test_direct_yaml_compatibility_path() -> None:
    direct_path = SRC / "scripts" / "clash_online_yaml.sh"
    direct = direct_path.read_text(encoding="utf-8")
    assert "DIRECT_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d" in direct
    assert direct.count('prepare_direct_yaml_for_import "/tmp/upload/$upname"') == 2
    assert '--data-urlencode "url=$merlinc_link"' in direct
    assert '--data-urlencode "filter_script=path:$DIRECT_FILTER_FILE"' in direct
    assert '--data-urlencode "token=password"' in direct
    assert 'exec 9>&-' in direct
    assert direct.index("set_lock || exit 1") < direct.index("rm -f /tmp/upload/*.yaml")
    assert 'rm -rf "$LOCK_FILE"' not in direct
    assert direct.count("if ! sh /jffs/softcenter/scripts/clash_yaml_sub.sh; then") == 2
    assert "clash_yaml_sub.sh #>/dev/null 2>&1 &" not in direct
    assert '订阅地址是：$LINK_FORMAT' not in direct
    assert "Clash-Yaml检测到Hysteria2" in direct
    assert "VLESS将保留" in direct
    assert "/jffs/softcenter/bin/clash -t" in direct
    assert "mv -f \"$DIRECT_COMPAT_CANDIDATE\" \"$raw_yaml\"" in direct
    prepare = extract_shell_function(direct, "prepare_direct_yaml_for_import")
    converted_section = prepare[prepare.index("start_direct_subconverter") :]
    assert converted_section.index("stop_direct_subconverter") < (
        converted_section.index('validate_direct_core "$DIRECT_COMPAT_CANDIDATE"')
    )

    direct_log = extract_shell_function(direct, "direct_log")
    scanner = extract_shell_function(direct, "count_direct_incompatible_proxies")
    coverage = extract_shell_function(direct, "validate_direct_group_coverage")
    with tempfile.TemporaryDirectory(prefix="mc-v7-direct-") as temp_dir_text:
        temp_dir = Path(temp_dir_text)
        compatible = temp_dir / "compatible.yaml"
        compatible.write_text(
            "proxies:\n"
            "  - name: VLESS-1\n    type: vless\n"
            "  - name: VMess-1\n    type: vmess\n"
            "proxy-groups:\n"
            "  - name: 🚀节点选择\n    type: select\n    proxies:\n"
            "      - ♻️自动选择\n      - VLESS-1\n      - VMess-1\n"
            "  - name: ♻️自动选择\n    type: url-test\n    proxies:\n"
            "      - VLESS-1\n      - VMess-1\n"
            "  - name: 🔯故障转移\n    type: fallback\n    proxies:\n"
            "      - VLESS-1\n      - VMess-1\n",
            encoding="utf-8",
            newline="\n",
        )
        incompatible = temp_dir / "incompatible.yaml"
        incompatible.write_text(
            "proxies:\n"
            "  - {name: H2, type: hysteria2, server: a}\n"
            "  - name: T\n    type: 'TUIC'\n"
            "  - name: V\n    type: vless\n"
            "proxy-groups: []\n",
            encoding="utf-8",
            newline="\n",
        )
        log_file = temp_dir / "test.log"
        harness = temp_dir / "direct-compat-test.sh"
        harness.write_text(
            "#!/bin/sh\n"
            "echo_date() { printf '%s\\n' \"$*\"; }\n"
            f'LOG_FILE="{log_file.as_posix()}"\n'
            f'Regularlog="{log_file.as_posix()}"\n'
            "updateflag=\n"
            + direct_log
            + "\n"
            + scanner
            + "\n"
            + coverage
            + "\n"
            + f'[ "$(count_direct_incompatible_proxies "{compatible.as_posix()}")" = "0:0" ] || exit 21\n'
            + f'[ "$(count_direct_incompatible_proxies "{incompatible.as_posix()}")" = "1:1" ] || exit 22\n'
            + f'validate_direct_group_coverage "{compatible.as_posix()}" || exit 23\n'
            + "printf '%s\\n' 'direct YAML compatibility cases: PASS'\n",
            encoding="utf-8",
            newline="\n",
        )
        result = run([str(SH), str(harness)])
        assert "PASS" in result.stdout


def main() -> None:
    assert (ROOT / ".git").is_dir(), "BoJi branch checkout is not a Git worktree"
    test_shell_syntax_and_encoding()
    test_filter_javascript()
    test_compact_boji_rule_semantics()
    test_exact_residual_guard()
    test_exact_error_sanitizer()
    test_install_package_preflight()
    test_static_scope_and_immutable_binaries()
    test_exact_filter_scope()
    test_subconverter_stops_before_core_preflight()
    test_direct_yaml_compatibility_path()
    print("MerlinClash_BoJi_V2 local tests: PASS")


if __name__ == "__main__":
    main()
