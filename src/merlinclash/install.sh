#! /bin/sh

source /jffs/softcenter/scripts/base.sh
eval $(dbus export merlinclash)
INSTALL_LOG=/tmp/merlinclash_install.log
: > "$INSTALL_LOG"
echo_date(){
	local line="【$(date +%Y年%m月%d日\ %X)】: $*"
	echo "$line"
	printf '%s\n' "$line" >> "$INSTALL_LOG"
}
MODEL=
DIR=$(cd $(dirname $0); pwd)
module=${DIR##*/}
BOJI_FILTER_SOURCE=${DIR}/subconverter/snippets/core_v1145_compat_filter.js
BOJI_PREF_SOURCE=${DIR}/subconverter/pref.example.toml
BOJI_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d
BOJI_COMPACT_RULE_SOURCE_DIR=${DIR}/subconverter/snippets/boji_rules
DIRECT_YAML_SOURCE=${DIR}/scripts/clash_online_yaml.sh
DIRECT_YAML_EXPECTED_MD5=9a14b8b0e78a5eb2ff8541b325a31b9d
LINUX_VER=$(uname -r|awk -F"." '{print $1$2}')
mcinstall=$(dbus get softcenter_module_merlinclash_install)
me=$(dbus get merlinclash_enable)

get_model(){
	local ODMPID=$(nvram get odmpid)
	local PRODUCTID=$(nvram get productid)
	if [ -n "${ODMPID}" ];then
		MODEL="${ODMPID}"
	else
		MODEL="${PRODUCTID}"
	fi
}

platform_test(){
	local firmware_version=`dbus get softcenter_firmware_version`
	if [ ! -d "/jffs/softcenter" ];then
		echo_date "机型：${MODEL} $(nvram get firmver)_$(nvram get buildno)_$(nvram get extendno) 不符合安装要求，无法安装插件！"
		exit_install 1
	fi
	if [ "$(/jffs/softcenter/bin/versioncmp $firmware_version 5.1.2)" == "1" ];then
		echo_date "1.5代api最低固件版本为5.1.2,固件版本过低，无法安装"
		exit_install 0
	fi
	# 继续判断各个固件的内核和架构
	local PKG_ARCH=$(cat ${DIR}/.arch)
	local ROT_ARCH=$(dbus get softcenter_arch)
	local KEL_VERS=$(uname -r)
	if [ "$ROT_ARCH" == "" ]; then
		/jffs/softcenter/bin/sc_auth arch
		ROT_ARCH=$(dbus get softcenter_arch)
	fi
	if [ "$ROT_ARCH" == "armv7l" ]; then
		ROT_ARCH="arm"
	elif [ "$ROT_ARCH" == "aarch64" ]; then
		ROT_ARCH="arm64"
	fi
	if [ "${PKG_ARCH}" == "${ROT_ARCH}" ];then
		echo_date "内核：${KEL_VERS}，架构：${ROT_ARCH}，安装Merlin Clash！"
	else
		echo_date "内核：${KEL_VERS}，架构：${ROT_ARCH}，Merlin Clash不适用于该内核版本！"
		echo_date "下载地址：https://github.com/zusterben/plan_c/tree/master/bin/${ROT_ARCH}"
		exit_install 1
	fi
}

set_skin(){
	local UI_TYPE=ASUSWRT
	local SC_SKIN=$(nvram get sc_skin)
	if grep -q "680516" /www/form_style.css 2>/dev/null; then
		UI_TYPE="ROG"
	fi
	if grep -q "D0982C" /www/form_style.css 2>/dev/null; then
		UI_TYPE="TUF"
	fi
	if grep -q "2ED9C3" /www/css/difference.css 2>/dev/null; then
		UI_TYPE="TS"
	fi

	if [ -z "${SC_SKIN}" -o "${SC_SKIN}" != "${UI_TYPE}" ];then
		echo_date "安装${UI_TYPE}皮肤！"
		nvram set sc_skin="${UI_TYPE}"
		nvram commit
	fi
}

read_enable_filter_value(){
	sed -n 's/^[[:space:]]*enable_filter[[:space:]]*=[[:space:]]*\([^[:space:]#]*\).*/\1/p' "$1" | head -n 1
}

read_ruleset_limit_value(){
	sed -n 's/^[[:space:]]*max_allowed_rulesets[[:space:]]*=[[:space:]]*\([^[:space:]#]*\).*/\1/p' "$1" | head -n 1
}

validate_boji_compact_rule_dir(){
	rule_dir=$1
	for rule_spec in \
		"ChinaAI.list:fb3751a3bb90f949b19f3597a61c3172" \
		"GlobalAIPrimary.list:eef8f0c76c92d4cd92924345f19a7df0" \
		"GlobalAIRegional.list:a5eaff9693fc8b87c2114e56de811a0f" \
		"GlobalMedia.list:8812f36334914c8ceb532e6ca9820a40"; do
		rule_name=${rule_spec%%:*}
		rule_expected_md5=${rule_spec#*:}
		rule_file=${rule_dir}/${rule_name}
		[ -s "$rule_file" ] || return 1
		rule_md5_line=$(md5sum "$rule_file" 2>/dev/null)
		rule_md5=${rule_md5_line%% *}
		[ "$rule_md5" = "$rule_expected_md5" ] || return 1
	done
	return 0
}

validate_boji_v2_package_inputs(){
	if [ ! -s "$DIRECT_YAML_SOURCE" ]; then
		echo_date "BoJi V2安装前校验失败：安装包内缺少Clash-Yaml兼容下载脚本。"
		return 1
	fi
	DIRECT_YAML_SOURCE_MD5_LINE=$(md5sum "$DIRECT_YAML_SOURCE" 2>/dev/null)
	DIRECT_YAML_SOURCE_MD5=${DIRECT_YAML_SOURCE_MD5_LINE%% *}
	if [ "$DIRECT_YAML_SOURCE_MD5" != "$DIRECT_YAML_EXPECTED_MD5" ]; then
		echo_date "BoJi V2安装前校验失败：Clash-Yaml兼容脚本校验值异常，期望${DIRECT_YAML_EXPECTED_MD5}，实际${DIRECT_YAML_SOURCE_MD5:-无法读取}。"
		return 1
	fi
	if [ ! -s "$BOJI_FILTER_SOURCE" ]; then
		echo_date "BoJi V2安装前校验失败：安装包内缺少内核兼容过滤脚本。"
		return 1
	fi
	BOJI_FILTER_SOURCE_MD5_LINE=$(md5sum "$BOJI_FILTER_SOURCE" 2>/dev/null)
	BOJI_FILTER_SOURCE_MD5=${BOJI_FILTER_SOURCE_MD5_LINE%% *}
	if [ "$BOJI_FILTER_SOURCE_MD5" != "$BOJI_FILTER_EXPECTED_MD5" ]; then
		echo_date "BoJi V2安装前校验失败：过滤脚本校验值异常，期望${BOJI_FILTER_EXPECTED_MD5}，实际${BOJI_FILTER_SOURCE_MD5:-无法读取}。"
		return 1
	fi
	BOJI_SOURCE_TOKEN=$(sed -n 's/^[[:space:]]*api_access_token[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$BOJI_PREF_SOURCE" | head -n 1)
	BOJI_SOURCE_GLOBAL_FILTER=$(read_enable_filter_value "$BOJI_PREF_SOURCE")
	if [ "$BOJI_SOURCE_TOKEN" != "password" ]; then
		echo_date "BoJi V2安装前校验失败：安装包内SubConverter访问令牌不是预期值。"
		return 1
	fi
	if [ "$BOJI_SOURCE_GLOBAL_FILTER" != "false" ]; then
		echo_date "BoJi V2安装前校验失败：安装包内SubConverter全局过滤状态为${BOJI_SOURCE_GLOBAL_FILTER:-未读取}，应为false。"
		return 1
	fi
	if ! validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_SOURCE_DIR"; then
		echo_date "BoJi V2安装前校验失败：安装包内波吉压缩规则文件缺失或校验值异常。"
		return 1
	fi
	echo_date "BoJi V2安装前校验通过：Clash-Yaml兼容脚本、过滤脚本、165项压缩模板及SubConverter配置完整。"
	return 0
}

exit_install(){
	local state=$1
	case $state in
		1)
			echo_date "merlinclash项目地址：https://github.com/zusterben/plan_c"
			echo_date "你的固件平台不能安装！！!"
			echo_date "退出安装！"
			rm -rf /tmp/merlinclash* >/dev/null 2>&1
			exit 1
			;;
		0|*)
			rm -rf /tmp/merlinclash* >/dev/null 2>&1
			exit 0
			;;
	esac
}

install_now(){
	mkdir -p /jffs/softcenter/merlinclash
	sleep 2s
	# 先关闭clash
	if [ "$me" == "1" ];then
		echo_date ""
		echo_date "======================  ！！异常退出！！ ==========================="
		echo_date ""
		echo_date "         +++++++++++++++++++++++++++++++++++++++++++++++++"
		echo_date "         +    请先关闭Merlin Clash插件，保证文件更新成功!     +" 
		echo_date "         +++++++++++++++++++++++++++++++++++++++++++++++++"
		echo_date "退出安装！"
		sleep 5
		echo "XU6J03M6"
		#[ -f "/jffs/softcenter/merlinclash/clashconfig.sh" ] && sh /jffs/softcenter/merlinclash/clashconfig.sh stop
		exit_install 0
	fi
	if ! validate_boji_v2_package_inputs; then
		echo_date "安装包内容未通过预检，未清理现有Merlin Clash文件。"
		echo "XU6J03M6"
		exit 1
	fi
  
	echo_date "清理旧文件"
	# 本版本彻底关闭策略组状态记忆，并清理旧版本遗留任务与进程。
	sed -i '/autosermark/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	dbus set merlinclash_recordbycron="0"
	for node_mark_pid in $(ps | grep clash_node_mark.sh | grep -v grep | awk '{print $1}'); do
		kill -9 "$node_mark_pid" >/dev/null 2>&1
	done
	rm -rf /tmp/clash/mark >/dev/null 2>&1
	rm -rf /jffs/softcenter/merlinclash/Country.mmdb
	SPACE_GEO=$(df | grep -w "/jffs$" | awk '{print $4}')
	if [ "$SPACE_GEO" -gt "30000" ];then
		echo_date "当前jffs分区剩余空间足够，保留GeoSite文件！"
	else
		echo_date "当前jffs分区剩余空间紧张，为保证升级顺利"
		echo_date "删除GeoSite文件，有需要的请升级成功后重新下载！"
		rm -rf /jffs/softcenter/merlinclash/GeoSite.dat
	fi
	rm -rf /jffs/softcenter/merlinclash/clashconfig.sh
	rm -rf /jffs/softcenter/merlinclash/version
	rm -rf /jffs/softcenter/merlinclash/core
	rm -rf /tmp/merlinclash-core-v1.14.5
	rm -f /tmp/merlinclash_core_active
	#rm -rf /jffs/softcenter/merlinclash/yaml_basic/
	#rm -rf /jffs/softcenter/merlinclash/yaml_dns/
	rm -rf /jffs/softcenter/merlinclash/dashboard/
	rm -rf /jffs/softcenter/bin/clash
	rm -rf /jffs/softcenter/bin/yq
	rm -rf /jffs/softcenter/bin/yq
	rm -rf /jffs/softcenter/bin/mc_dns2socks
	rm -rf /jffs/softcenter/res/icon-merlinclash.png
	rm -rf /jffs/softcenter/res/clash-dingyue.png
	rm -rf /jffs/softcenter/res/clash-kcp.jpg
	rm -rf /jffs/softcenter/res/clash*
	rm -rf /jffs/softcenter/res/merlinclash.css
	rm -rf /jffs/softcenter/res/mc-tablednd.js
	rm -rf /jffs/softcenter/res/mc-menu.js
	rm -rf /jffs/softcenter/res/china_ip_route.ipset
	rm -rf /jffs/softcenter/res/china_ip_route6.ipset
	rm -rf /tmp/upload/dns_redirhost.txt
	rm -rf /tmp/upload/dns_fakeip.txt
	find /jffs/softcenter/init.d/ -name "*merlinclash*" | xargs rm -rf
	#------subconverter--------
	rm -rf /jffs/softcenter/bin/subconverter
	rm -rf /jffs/softcenter/merlinclash/subconverter/subconverter
	rm -rf /jffs/softcenter/merlinclash/subconverter/rules/ACL4SSR/
	# 内置转换模板必须整体替换，避免升级安装残留旧版多分组模板。
	# 用户上传的模板位于 customconfig，不在此清理范围内。
	rm -rf /jffs/softcenter/merlinclash/subconverter/ruleconfig
	#------subconverter--------
	rm -rf /jffs/softcenter/merlinclash/conf
	#------koolproxy--------
	rm -rf /jffs/softcenter/bin/koolproxy
	rm -rf /jffs/softcenter/merlinclash/koolproxy
	#------koolproxy--------
	#rm -rf /tmp/upload/*.yaml
	rm -rf /jffs/softcenter/webs/Module_merlinclash*
	rm -rf /jffs/softcenter/res/icon-merlinclash.png
	rm -rf /jffs/softcenter/res/clash-kcp.jpg
	rm -rf /jffs/softcenter/res/clash*
	rm -rf /jffs/softcenter/res/china_ip_route.ipset
	rm -rf /jffs/softcenter/res/china_ip_route6.ipset
	#
	rm -rf /jffs/softcenter/scripts/clash*

	# 检测储存空间是否足够
	echo_date "检测jffs分区剩余空间..."
	SPACE_AVAL=$(df | grep -w "/jffs$" | awk '{print $4}')
	SPACE_NEED=$(du -s /tmp/merlinclash | awk '{print $1}')
	# client_linux is shipped upstream but is not copied by this installer.
	UNUSED_CLIENT_SIZE=$(du -s /tmp/merlinclash/bin/client_linux 2>/dev/null | awk '{print $1}')
	[ -n "$UNUSED_CLIENT_SIZE" ] || UNUSED_CLIENT_SIZE=0
	SPACE_NEED=$((SPACE_NEED - UNUSED_CLIENT_SIZE))
	if [ "$SPACE_AVAL" -gt "$SPACE_NEED" ];then
		echo_date "当前jffs分区剩余${SPACE_AVAL}KB, 插件安装大概需要${SPACE_NEED}KB，空间满足，继续安装！"
	elif [ "$(nvram get sc_mount)" == "1" ];then
		echo_date "U盘已挂载, 插件安装大概需要${SPACE_NEED}KB，空间满足，继续安装！"
	else
		if [ "${mcinstall}" == "1" ]; then
			echo_date ""
			echo_date "======================  ！！异常退出！！ ==========================="
			echo_date ""
			echo_date "当前jffs分区剩余${SPACE_AVAL}KB, 插件安装大概需要${SPACE_NEED}KB，空间不足！"
			echo_date "         ++++++++++++++++++++++++++++++++++++++++++++++++++++++"
			echo_date "         +           注意：安装脚本已删除插件部分重要文件           +" 
			echo_date "         +   请清理JFFS空间重新安装，或者卸载Merlin Clash全新安装   +" 
			echo_date "         +        ！！！否则无法正常启动Merlin Clash！！！         +" 
			echo_date "         ++++++++++++++++++++++++++++++++++++++++++++++++++++++"
			echo_date "退出安装！"
			sleep 5
			echo "XU6J03M6"
			exit_install 0
	    else
	    	echo_date "当前jffs分区剩余${SPACE_AVAL}KB, 插件安装大概需要${SPACE_NEED}KB，空间不足！"
			echo_date "退出安装！"
			exit 1
	    fi
	fi

	# 开始安装
	cd /jffs/softcenter/merlinclash && mkdir -p dashboard && cd
	cd /jffs/softcenter/merlinclash && mkdir -p yaml_basic && cd
	cd /jffs/softcenter/merlinclash/yaml_basic && mkdir -p host && cd
	cd /jffs/softcenter/merlinclash && mkdir -p yaml_dns && cd
	cd /jffs/softcenter/merlinclash && mkdir -p yaml_bak && cd
	cd /jffs/softcenter/merlinclash && mkdir -p yaml_use && cd
	cd /jffs/softcenter/merlinclash && mkdir -p rule_bak && cd
	cd /jffs/softcenter/merlinclash && mkdir -p rule_custom && cd
	cd /jffs/softcenter/merlinclash && mkdir -p subconverter && cd
	cd /jffs/softcenter/merlinclash && mkdir -p conf && cd
	cd /jffs/softcenter/merlinclash && mkdir -p core && cd
	cd /jffs/softcenter/merlinclash && mkdir -p logs && cd
	cd /jffs/softcenter/merlinclash && mkdir -p koolproxy && cd

	echo_date "开始复制文件..."	
	cd /tmp
	TEST_CORE_ARCHIVE=/tmp/merlinclash/bin/core/clash.meta-linux-armv5-v1.14.5.gz
	TEST_CORE_MD5_LINE=$(md5sum "$TEST_CORE_ARCHIVE" 2>/dev/null)
	TEST_CORE_MD5=${TEST_CORE_MD5_LINE%% *}
	if [ "$TEST_CORE_MD5" != "361f7695838b1ea311e1584457da9924" ] || \
		! gzip -t "$TEST_CORE_ARCHIVE" >/dev/null 2>&1; then
		echo_date "Mihomo Meta v1.14.5 ARMv5内核文件校验失败，安装已终止！"
		exit_install 1
	fi
	echo_date "Mihomo Meta v1.14.5 ARMv5内核文件校验通过！"
	cp -rf /tmp/merlinclash/bin/clash /jffs/softcenter/bin/
	cp -f "$TEST_CORE_ARCHIVE" /jffs/softcenter/merlinclash/core/
	#subconverter
	cp -rf /tmp/merlinclash/bin/subconverter /jffs/softcenter/merlinclash/subconverter/
	cp -rf /tmp/merlinclash/subconverter/* /jffs/softcenter/merlinclash/subconverter/
	BOJI_RULE_SOURCE=/tmp/merlinclash/subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini
	BOJI_RULE_TARGET=/jffs/softcenter/merlinclash/subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini
	BOJI_RULE_BACKUP=/jffs/softcenter/merlinclash/conf/ACL4SSR_Online_Mini_MultiCountry_BoJi.ini
	BOJI_PREF_TARGET=/jffs/softcenter/merlinclash/subconverter/pref.example.toml
	BOJI_FILTER_TARGET=/jffs/softcenter/merlinclash/subconverter/snippets/core_v1145_compat_filter.js
	BOJI_COMPACT_RULE_TARGET_DIR=/jffs/softcenter/merlinclash/subconverter/snippets/boji_rules
	BOJI_COMPACT_RULE_BACKUP_DIR=/jffs/softcenter/merlinclash/conf/BoJi_rules
	if ! mkdir -p /jffs/softcenter/merlinclash/subconverter/ruleconfig \
		/jffs/softcenter/merlinclash/subconverter/snippets \
		"$BOJI_COMPACT_RULE_TARGET_DIR" "$BOJI_COMPACT_RULE_BACKUP_DIR"; then
		echo_date "波吉专用目录创建失败，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	cp -f "$BOJI_RULE_SOURCE" "$BOJI_RULE_TARGET"
	if ! cp -f "$BOJI_FILTER_SOURCE" "$BOJI_FILTER_TARGET"; then
		echo_date "波吉专用兼容过滤脚本复制失败，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	if ! cp -f "$BOJI_COMPACT_RULE_SOURCE_DIR"/*.list "$BOJI_COMPACT_RULE_TARGET_DIR"/; then
		echo_date "波吉压缩规则文件复制失败，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	BOJI_FIRST_HEX=$(od -An -tx1 -N3 "$BOJI_RULE_TARGET" 2>/dev/null | tr -d ' \n')
	BOJI_FIRST_LINE=$(sed -n '1p' "$BOJI_RULE_TARGET" | tr -d '\r')
	BOJI_CR=$(printf '\r')
	BOJI_GROUP_COUNT=$(grep -c '^custom_proxy_group=' "$BOJI_RULE_TARGET")
	BOJI_RULE_COUNT=$(grep -c '^ruleset=' "$BOJI_RULE_TARGET")
	BOJI_RULESET_LIMIT=$(read_ruleset_limit_value "$BOJI_PREF_TARGET")
	BOJI_SUBSCRIPTION_PROXY=$(sed -n 's/^[[:space:]]*proxy_subscription[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$BOJI_PREF_TARGET" | head -n 1)
	BOJI_API_ACCESS_TOKEN=$(sed -n 's/^[[:space:]]*api_access_token[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$BOJI_PREF_TARGET" | head -n 1)
	BOJI_GLOBAL_FILTER=$(read_enable_filter_value "$BOJI_PREF_TARGET")
	if [ "$BOJI_FIRST_HEX" = "efbbbf" ] || [ "$BOJI_FIRST_LINE" != "[custom]" ] || grep -q "$BOJI_CR" "$BOJI_RULE_TARGET" || [ "$BOJI_GROUP_COUNT" != "3" ] || [ "$BOJI_RULE_COUNT" != "165" ] || ! grep -q 'https://www.apple.com/library/test/success.html' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.1\.1\.1/32,no-resolve$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.0\.0\.1/32,no-resolve$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=♻️自动选择,snippets/boji_rules/GlobalMedia\.list$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIPrimary\.list$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=DIRECT,snippets/boji_rules/ChinaAI\.list$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIRegional\.list$' "$BOJI_RULE_TARGET" || ! grep -q '^ruleset=🚀节点选择,\[\]FINAL$' "$BOJI_RULE_TARGET" || grep -q '^ruleset=GLOBAL,\[\]FINAL$' "$BOJI_RULE_TARGET"; then
		echo_date "波吉专用模板安装校验失败：自定义分组${BOJI_GROUP_COUNT}/3，模板入口${BOJI_RULE_COUNT}/165、压缩规则引用、可信DNS或代理兜底规则缺失"
		echo_date "模板编码要求：无UTF-8 BOM、首行为[custom]、仅LF换行；检测首字节${BOJI_FIRST_HEX}。"
		echo_date "为防止继续生成旧版多分组配置，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	if ! validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"; then
		echo_date "波吉压缩规则安装校验失败：目标文件缺失或校验值异常。"
		echo "XU6J03M6"
		exit 1
	fi
	if ! echo "$BOJI_RULESET_LIMIT" | grep -q '^[0-9][0-9]*$' || { [ "$BOJI_RULESET_LIMIT" -ne 0 ] && [ "$BOJI_RULESET_LIMIT" -lt "$BOJI_RULE_COUNT" ]; }; then
		echo_date "波吉专用模板安装校验失败：SubConverter规则集上限${BOJI_RULESET_LIMIT:-未设置}，低于模板规则数${BOJI_RULE_COUNT}"
		echo_date "为防止定制模板被拒绝后回退到旧版13分组，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	if [ "$BOJI_SUBSCRIPTION_PROXY" != "SYSTEM" ]; then
		echo_date "SubConverter subscription proxy validation failed: expected SYSTEM, got ${BOJI_SUBSCRIPTION_PROXY:-unset}"
		echo_date "Installation stopped because direct-first proxy fallback would not work"
		echo "XU6J03M6"
		exit 1
	fi
	if [ "$BOJI_API_ACCESS_TOKEN" != "password" ]; then
		echo_date "波吉专用内核兼容过滤安装校验失败：SubConverter访问令牌不是预期值。"
		echo "XU6J03M6"
		exit 1
	fi
	if [ "$BOJI_GLOBAL_FILTER" != "false" ]; then
		echo_date "波吉专用内核兼容过滤安装校验失败：全局过滤状态为${BOJI_GLOBAL_FILTER:-未读取}，应为false。"
		echo "XU6J03M6"
		exit 1
	fi
	if [ ! -s "$BOJI_FILTER_TARGET" ]; then
		echo_date "波吉专用内核兼容过滤安装校验失败：目标过滤脚本不存在或为空。"
		echo "XU6J03M6"
		exit 1
	fi
	BOJI_FILTER_TARGET_MD5_LINE=$(md5sum "$BOJI_FILTER_TARGET" 2>/dev/null)
	BOJI_FILTER_TARGET_MD5=${BOJI_FILTER_TARGET_MD5_LINE%% *}
	if [ "$BOJI_FILTER_TARGET_MD5" != "$BOJI_FILTER_EXPECTED_MD5" ]; then
		echo_date "波吉专用内核兼容过滤安装校验失败：目标脚本校验值${BOJI_FILTER_TARGET_MD5:-无法读取}，期望${BOJI_FILTER_EXPECTED_MD5}。"
		echo "XU6J03M6"
		exit 1
	fi
	if ! cp -f "$BOJI_RULE_TARGET" "$BOJI_RULE_BACKUP" || \
		! cp -f "$BOJI_COMPACT_RULE_TARGET_DIR"/*.list "$BOJI_COMPACT_RULE_BACKUP_DIR"/ || \
		! cmp -s "$BOJI_RULE_TARGET" "$BOJI_RULE_BACKUP" || \
		! validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"; then
		echo_date "波吉专用模板或压缩规则保护副本写入校验失败，安装已终止！"
		echo "XU6J03M6"
		exit 1
	fi
	chmod 644 "$BOJI_RULE_BACKUP"
	chmod 644 "$BOJI_COMPACT_RULE_BACKUP_DIR"/*.list
	echo_date "波吉专用模板安装校验通过：3个自定义分组 + 内置GLOBAL，165个模板入口承载原387条规则，可信DNS及FINAL强制代理，SubConverter规则集上限${BOJI_RULESET_LIMIT}，已安装v1.14.5协议兼容过滤"
	[ ! -L "/jffs/softcenter/bin/subconverter" ] && ln -sf /jffs/softcenter/merlinclash/subconverter/subconverter /jffs/softcenter/bin/subconverter	

	#koolproxy
	#cp -rf /tmp/merlinclash/bin/koolproxy /jffs/softcenter/merlinclash/koolproxy/
	#cp -rf /tmp/merlinclash/koolproxy/* /jffs/softcenter/merlinclash/koolproxy/
		
	cp -rf /tmp/merlinclash/conf/* /jffs/softcenter/merlinclash/conf/
	cp -rf /tmp/merlinclash/clash/Country.mmdb /jffs/softcenter/merlinclash/
	cp -rf /tmp/merlinclash/clash/clashconfig.sh /jffs/softcenter/merlinclash/
	cp -rf /tmp/merlinclash/version /jffs/softcenter/merlinclash/
	cp -rf /tmp/merlinclash/SBRAC3200P_R1.txt /jffs/softcenter/merlinclash/

	if [ "${mcinstall}" == "1" ]; then
	  rm -rf /tmp/merlinclash/yaml_basic/host
	  echo_date "----------------------------------------------------------------"
	  echo_date "检测到早期版本的Merlin Clash，开始进行升级安装..."
	  echo_date "若升级后使用异常，请完全卸载插件，重新进行全新安装！！！"
	  echo_date "----------------------------------------------------------------"
  fi
  cp -rf /tmp/merlinclash/yaml_basic/* /jffs/softcenter/merlinclash/yaml_basic/
	
  if [ "${mcinstall}" != "1" ]; then
	  cp -rf /tmp/merlinclash/yaml_dns/* /jffs/softcenter/merlinclash/yaml_dns/
  else
	  # This repair must update the two Redir-Host templates on an existing
	  # install. Preserve the pre-patch copies once so local edits are recoverable.
	  DNS_PATCH_BACKUP=/jffs/softcenter/merlinclash/yaml_dns_backup_20260727
	  mkdir -p "$DNS_PATCH_BACKUP"
	  for dns_template in redirhost.yaml rhbypass.yaml; do
		  if [ -f "/jffs/softcenter/merlinclash/yaml_dns/$dns_template" ] && [ ! -f "$DNS_PATCH_BACKUP/$dns_template" ]; then
			  cp -p "/jffs/softcenter/merlinclash/yaml_dns/$dns_template" "$DNS_PATCH_BACKUP/$dns_template"
		  fi
		  cp -f "/tmp/merlinclash/yaml_dns/$dns_template" "/jffs/softcenter/merlinclash/yaml_dns/$dns_template"
	  done
	  echo_date "Redir-Host DNS修复模板已更新，旧模板备份于：$DNS_PATCH_BACKUP"
  fi
	cp -rf /tmp/merlinclash/dashboard/* /jffs/softcenter/merlinclash/dashboard/

	echo_date "复制相关脚本文件..."	
	cp -rf /tmp/merlinclash/scripts/* /jffs/softcenter/scripts/
	DIRECT_YAML_TARGET=/jffs/softcenter/scripts/clash_online_yaml.sh
	if [ ! -s "$DIRECT_YAML_TARGET" ]; then
		echo_date "Clash-Yaml兼容脚本安装失败：目标文件不存在或为空。"
		echo "XU6J03M6"
		exit 1
	fi
	DIRECT_YAML_TARGET_MD5_LINE=$(md5sum "$DIRECT_YAML_TARGET" 2>/dev/null)
	DIRECT_YAML_TARGET_MD5=${DIRECT_YAML_TARGET_MD5_LINE%% *}
	if [ "$DIRECT_YAML_TARGET_MD5" != "$DIRECT_YAML_EXPECTED_MD5" ]; then
		echo_date "Clash-Yaml兼容脚本安装校验失败：目标校验值${DIRECT_YAML_TARGET_MD5:-无法读取}，期望${DIRECT_YAML_EXPECTED_MD5}。"
		echo "XU6J03M6"
		exit 1
	fi
	echo_date "Clash-Yaml兼容下载脚本安装校验通过。"
	cp -rf /tmp/merlinclash/install.sh /jffs/softcenter/scripts/merlinclash_install.sh
	cp -rf /tmp/merlinclash/uninstall.sh /jffs/softcenter/scripts/uninstall_merlinclash.sh

	echo_date "复制相关网页文件..."	
	cp -rf /tmp/merlinclash/webs/* /jffs/softcenter/webs/
	cp -rf /tmp/merlinclash/res/* /jffs/softcenter/res/
		
	echo_date "为新文件赋权..."
	chmod 755 /jffs/softcenter/bin/clash
	chmod 644 /jffs/softcenter/merlinclash/core/clash.meta-linux-armv5-v1.14.5.gz
	[ -f /jffs/softcenter/merlinclash/core/clash.meta-linux-arm-v1.10.0.gz ] && chmod 644 /jffs/softcenter/merlinclash/core/clash.meta-linux-arm-v1.10.0.gz
	chmod 755 /jffs/softcenter/merlinclash/Country.mmdb
	chmod 755 /jffs/softcenter/merlinclash/yaml_basic/*
	chmod 755 /jffs/softcenter/merlinclash/yaml_dns/*
	chmod 755 /jffs/softcenter/merlinclash/subconverter/*
	chmod 755 /jffs/softcenter/merlinclash/conf/*
	#chmod 755 /jffs/softcenter/merlinclash/koolproxy/*
	chmod 755 /jffs/softcenter/merlinclash/*
	chmod 755 /jffs/softcenter/scripts/clash*


	echo_date "创建自启脚本软链接！"
	[ ! -L "/jffs/softcenter/init.d/S150merlinclash.sh" ]  && ln -sf /jffs/softcenter/scripts/clash_config.sh /jffs/softcenter/init.d/S150merlinclash.sh
	[ ! -L "/jffs/softcenter/init.d/N150merlinclash.sh" ]  && ln -sf /jffs/softcenter/scripts/clash_config.sh /jffs/softcenter/init.d/N150merlinclash.sh

	echo_date "创建dns文件软链接！"
	mkdir -p /tmp/upload
	ln -sf /jffs/softcenter/merlinclash/yaml_dns/redirhost.yaml /tmp/upload/dns_redirhost.txt
	ln -sf /jffs/softcenter/merlinclash/yaml_dns/fakeip.yaml /tmp/upload/dns_fakeip.txt
		
	echo_date "数据初始化"
	dbus set merlinclash_dc_name=" "
	dbus set merlinclash_dc_passwd=" "
	dbus set merlinclash_scrule_version="2024071201"
	dbus set merlinclash_iptablessel="fangan1"
	dbus set merlinclash_flag="HND"
	dbus set merlinclash_linuxver="$LINUX_VER"
	dbus set merlinclash_check_delay_time="40"
	dbus set merlinclash_d2s="0"
	dbus set merlinclash_check_kp=0		#护网大师
	# TXNoMemory_CQ defaults: update all subscriptions at 06:00, then restart at 06:10.
	dbus set merlinclash_subscribeplan="all"
	dbus set merlinclash_select_regular_subscribe="2"
	dbus set merlinclash_select_regular_hour="6"
	dbus set merlinclash_select_regular_minute="0"
	dbus set merlinclash_select_regular_day="1"
	dbus set merlinclash_select_regular_week="1"
	dbus set merlinclash_select_regular_minute_2="6"
	dbus set merlinclash_select_clash_restart="2"
	dbus set merlinclash_select_clash_restart_hour="6"
	dbus set merlinclash_select_clash_restart_minute="10"
	dbus set merlinclash_select_clash_restart_day="1"
	dbus set merlinclash_select_clash_restart_week="1"
	dbus set merlinclash_select_clash_restart_minute_2="6"
	sed -i '/regular_subscribe/d;/clash_restart/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	cru a regular_subscribe "0 6 * * * /bin/sh /jffs/softcenter/scripts/clash_regular_update.sh"
	cru a clash_restart "10 6 * * * /bin/sh /jffs/softcenter/scripts/clash_restart_update.sh"
	if cru l | grep -q '^0 6 \* \* \* /bin/sh /jffs/softcenter/scripts/clash_regular_update.sh #regular_subscribe#$' && cru l | grep -q '^10 6 \* \* \* /bin/sh /jffs/softcenter/scripts/clash_restart_update.sh #clash_restart#$'; then
		echo_date "定时任务安装校验通过：每天06:00更新全部配置，每天06:10重启Merlin Clash"
	else
		echo_date "警告：定时任务写入后校验失败，请安装后执行 cru l 检查"
	fi
	if [ "${mcinstall}" != "1" ]; then
		dbus set merlinclash_enable="0"
		dbus set merlinclash_dnsedit_tag="redirhost"
		dbus set merlinclash_bypassmode="1"
		dbus set merlinclash_kpacl_default_mode="1"
		dbus set merlinclash_mark_MD51=""
		dbus set merlinclash_check_clashimport=1 #导入CLASH
		dbus set merlinclash_check_sclocal=1	#SUBC/ACL转换
		dbus set merlinclash_check_ssimport=0	#导入科学节点
		dbus set merlinclash_check_upcusrule=0	#上传自定订阅
		dbus set merlinclash_check_xiaobai=1	#小白一键订阅
		dbus set merlinclash_check_yamldown=1 #YAML下载
		dbus set merlinclash_check_kcp=0	#KCP加速
  	
		dbus set merlinclash_check_noipt=0 	#透明代理
		dbus set merlinclash_check_aclrule=0 	#自定规则
		dbus set merlinclash_check_cdns=0 	#DNS编辑区
		dbus set merlinclash_check_cdns=0 	#HOST编辑区
		dbus set merlinclash_check_scriptedit=0 	#script编辑区
		dbus set merlinclash_check_ipsetproxy=0 	#转发clash
		dbus set merlinclash_check_ipsetproxyarround=0 	#绕过clash
		dbus set merlinclash_check_controllist=0 	#黑白郎君
		dbus set merlinclash_check_cusport=0 	#自定义端口
		dbus set merlinclash_check_dlercloud=0 	#DC用户
		dbus set merlinclash_check_tproxy=0 	#TPROXY
		dbus set merlinclash_check_unblock=0 	#云村解锁
		dbus set merlinclash_cirswitch=1 #大陆绕行IP 强制打开
		dbus set merlinclash_check_notice_show=1 #通知广告区		
		dbus set merlinclash_links=" "
		dbus set merlinclash_links2=" "
		dbus set merlinclash_links3=" "
		dbus set merlinclash_dnsclear="1"
		dbus set merlinclash_tproxymode="closed"
		dbus set merlinclash_ipv6switch="0"
		dbus set merlinclash_hostsel="default"
		#提取配置认证码
		secret=$(cat /jffs/softcenter/merlinclash/yaml_basic/head.yaml | awk '/secret:/{print $2}' | sed 's/"//g')
		dbus set merlinclash_dashboard_secret="$secret"
	fi

	CUR_VERSION=$(cat /jffs/softcenter/merlinclash/version)
	#[ ! -L "/jffs/softcenter/bin/koolproxy" ] && ln -sf /jffs/softcenter/merlinclash/koolproxy/koolproxy /jffs/softcenter/bin/koolproxy	
	#kpversion="$(/jffs/softcenter/merlinclash/koolproxy/koolproxy -v)"
	#if [ -n "$kpversion" ]; then
	#	kpv="$kpversion"		
	#else
	#	kpv="null"
	#fi
	dbus set merlinclash_koolproxy_version="3.8.5"
	dbus set merlinclash_version_local="$CUR_VERSION"
	dbus set merlinclash_patch_version="000"
	dbus set merlinclash_sbrac_patch="SBRAC3200P-R1"
	dbus set softcenter_module_merlinclash_install="1"
	dbus set softcenter_module_merlinclash_version="$CUR_VERSION"
	dbus set softcenter_module_merlinclash_name="merlinclash"
	dbus set softcenter_module_merlinclash_title="Merlin Clash"
	dbus set softcenter_module_merlinclash_description="Merlin Clash:一个基于规则的代理程序，支持多种协议~" 
	# The fixed archive checksum above identifies the bundled ARMv5 v1.14.5 core.
	# Avoid launching the full wrapper while the old offline installer is under
	# process pressure; a transient fork failure must never overwrite this with null.
	dbus set merlinclash_clash_version="Meta v1.14.5 ARMv5"

	echo_date "一点点清理工作..."
	rm -rf /tmp/clash* >/dev/null 2>&1

	echo_date "Merlin Clash插件安装成功！"
	# Keep this phase shell-only. Older firmware can reject the previous
	# ls/find/sed/awk pipelines with "can't fork" during an offline install.
	dir=/jffs/softcenter/merlinclash/yaml_bak
	yaml_count=0
	for yaml_file in "$dir"/*.yaml; do
		[ -f "$yaml_file" ] || continue
		yaml_count=$((yaml_count + 1))
	done
	if [ "$yaml_count" -gt 0 ]; then
		cp -rf "$dir"/*.yaml /jffs/softcenter/merlinclash/yaml_use/
	fi

	# Generate the two UI lists without child-process pipelines.
	echo_date "初始化yaml文件列表"
	: > "$dir/yamls.txt"
	for yaml_file in "$dir"/*.yaml; do
		[ -f "$yaml_file" ] || continue
		yaml_name=${yaml_file##*/}
		printf '%s\n' "${yaml_name%%.*}" >> "$dir/yamls.txt"
	done
	#创建软链接
	ln -sf /jffs/softcenter/merlinclash/yaml_bak/yamls.txt /tmp/upload/yamls.txt

	echo_date "初始化host文件列表"
	host_dir=/jffs/softcenter/merlinclash/yaml_basic/host
	: > "$host_dir/hosts.txt"
	for host_file in "$host_dir"/*.yaml; do
		[ -f "$host_file" ] || continue
		host_name=${host_file##*/}
		printf '%s\n' "${host_name%%.*}" >> "$host_dir/hosts.txt"
	done
	#创建软链接
	ln -sf /jffs/softcenter/merlinclash/yaml_basic/host/hosts.txt /tmp/upload/hosts.txt
	ln -sf /jffs/softcenter/merlinclash/yaml_basic/sniffer.yaml /tmp/upload/clash_sniffercontent.txt
	
	echo_date "初始化配置文件处理完成"

	# intall different UI
	set_skin
	cp -f "$INSTALL_LOG" /jffs/softcenter/merlinclash/logs/install.log
	ln -sf /jffs/softcenter/merlinclash/logs/install.log /tmp/upload/merlinclash_install.log

	# ks_tar_install.sh writes fallback title/version values after this script
	# exits. Repair those display fields once the outer installer has finished.
	/bin/sh /jffs/softcenter/scripts/clash_postinstall_metadata.sh >/dev/null 2>&1 &

}
install(){
	get_model
	platform_test
	install_now
}

install
