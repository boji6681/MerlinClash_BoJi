#!/bin/sh

source /jffs/softcenter/scripts/base.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOG_FILE=/tmp/upload/merlinclash_log.txt

LOCK_FILE=/var/lock/yaml_online_update.lock
LOCK_HELD=0
flag=0
upname=""
upname_tmp=""
#subscription_type：1:Clash-Yaml配置下载 2:HND_小白订阅 3：384_小白订阅 4：HND_SC订阅 5:384_ACL订阅 
#subscription_type：6：HND_自定订阅 7：HND_远程订阅 8:384_远程订阅
subscription_type="1"
dictionary=/jffs/softcenter/merlinclash/yaml_bak/subscription.txt
updateflag=""
Regularlog=/tmp/upload/merlinclash_regular.log
CLASH_SUBSCRIPTION_USER_AGENT="Clash Verge"
DIRECT_SUBCONVERTER_DIR=/jffs/softcenter/merlinclash/subconverter
DIRECT_FILTER_FILE=${DIRECT_SUBCONVERTER_DIR}/snippets/core_v1145_compat_filter.js
DIRECT_FILTER_EXPECTED_MD5=a1f51a8a42377a0aeff98b08d9a7326d
DIRECT_TEMPLATE_FILE=${DIRECT_SUBCONVERTER_DIR}/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini
DIRECT_TEMPLATE_BACKUP=/jffs/softcenter/merlinclash/conf/ACL4SSR_Online_Mini_MultiCountry_BoJi.ini
DIRECT_COMPACT_RULE_DIR=${DIRECT_SUBCONVERTER_DIR}/snippets/boji_rules
DIRECT_COMPACT_RULE_BACKUP_DIR=/jffs/softcenter/merlinclash/conf/BoJi_rules
DIRECT_SUBCONVERTER_LOG=/tmp/upload/subconverter_runtime.log
DIRECT_COMPAT_CANDIDATE=""
SUBCONVERTER_PID=""

direct_log(){
	echo_date "$1" >> "$LOG_FILE"
	if [ "$updateflag" = "start_regular_update" ]; then
		echo_date "$1" >> "$Regularlog"
	fi
}

count_direct_incompatible_proxies(){
	awk '
		BEGIN { squote=sprintf("%c",39) }
		/^proxies:[[:space:]]*$/ { seen_proxies=1; in_proxies=1; next }
		in_proxies && /^[^[:space:]]/ { in_proxies=0 }
		in_proxies {
			line=tolower($0)
			gsub(/"/, "", line)
			gsub(squote, "", line)
			if (line ~ /^[[:space:]]+type:[[:space:]]*hysteria2([[:space:]#]|$)/ || line ~ /[{,][[:space:]]*type:[[:space:]]*hysteria2([,}[:space:]#]|$)/) hysteria2++
			if (line ~ /^[[:space:]]+type:[[:space:]]*tuic([[:space:]#]|$)/ || line ~ /[{,][[:space:]]*type:[[:space:]]*tuic([,}[:space:]#]|$)/) tuic++
		}
		END {
			if (!seen_proxies) exit 2
			printf "%d:%d", hysteria2+0, tuic+0
		}
	' "$1"
}

validate_direct_filter_file(){
	[ -s "$DIRECT_FILTER_FILE" ] || return 1
	filter_md5_line=$(md5sum "$DIRECT_FILTER_FILE" 2>/dev/null)
	filter_md5=${filter_md5_line%% *}
	[ "$filter_md5" = "$DIRECT_FILTER_EXPECTED_MD5" ]
}

validate_direct_template_file(){
	template_file=$1
	[ -s "$template_file" ] || return 1
	first_hex=$(od -An -tx1 -N3 "$template_file" 2>/dev/null | tr -d ' \n')
	[ "$first_hex" != "efbbbf" ] || return 1
	first_line=$(sed -n '1p' "$template_file" | tr -d '\r')
	[ "$first_line" = "[custom]" ] || return 1
	cr_char=$(printf '\r')
	if grep -q "$cr_char" "$template_file"; then
		return 1
	fi
	template_groups=$(grep -c '^custom_proxy_group=' "$template_file")
	template_rules=$(grep -c '^ruleset=' "$template_file")
	[ "$template_groups" = "3" ] && [ "$template_rules" = "165" ] && \
		grep -q 'https://www.apple.com/library/test/success.html' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.1\.1\.1/32,no-resolve$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.0\.0\.1/32,no-resolve$' "$template_file" && \
		grep -q '^ruleset=♻️自动选择,snippets/boji_rules/GlobalMedia\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIPrimary\.list$' "$template_file" && \
		grep -q '^ruleset=DIRECT,snippets/boji_rules/ChinaAI\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIRegional\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]FINAL$' "$template_file" && \
		! grep -q '^ruleset=GLOBAL,\[\]FINAL$' "$template_file"
}

validate_direct_compact_rule_dir(){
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

ensure_direct_template(){
	if validate_direct_template_file "$DIRECT_TEMPLATE_FILE" && validate_direct_compact_rule_dir "$DIRECT_COMPACT_RULE_DIR"; then
		return 0
	fi
	direct_log "Clash-Yaml兼容转换模板或压缩规则异常，正在从本地保护副本恢复。"
	if ! validate_direct_template_file "$DIRECT_TEMPLATE_BACKUP" || ! validate_direct_compact_rule_dir "$DIRECT_COMPACT_RULE_BACKUP_DIR"; then
		direct_log "Clash-Yaml兼容转换模板及保护副本均无效，已拒绝导入并保留原配置。"
		return 1
	fi
	mkdir -p "$DIRECT_COMPACT_RULE_DIR" || return 1
	cp -f "$DIRECT_TEMPLATE_BACKUP" "$DIRECT_TEMPLATE_FILE" || return 1
	cp -f "$DIRECT_COMPACT_RULE_BACKUP_DIR"/*.list "$DIRECT_COMPACT_RULE_DIR"/ || return 1
	validate_direct_template_file "$DIRECT_TEMPLATE_FILE" && validate_direct_compact_rule_dir "$DIRECT_COMPACT_RULE_DIR"
}

stop_direct_subconverter(){
	if [ -n "$SUBCONVERTER_PID" ]; then
		kill "$SUBCONVERTER_PID" >/dev/null 2>&1
		wait "$SUBCONVERTER_PID" >/dev/null 2>&1
		SUBCONVERTER_PID=""
	fi
}

start_direct_subconverter(){
	ensure_direct_template || return 1
	: > "$DIRECT_SUBCONVERTER_LOG"
	chmod 600 "$DIRECT_SUBCONVERTER_LOG" 2>/dev/null
	old_sc_process=$(pidof subconverter)
	if [ -n "$old_sc_process" ]; then
		direct_log "关闭残留SubConverter进程：$old_sc_process"
		killall subconverter >/dev/null 2>&1
		sleep 1
	fi
	(
		exec 9>&-
		cd "$DIRECT_SUBCONVERTER_DIR" || exit 1
		exec ./subconverter
	) >"$DIRECT_SUBCONVERTER_LOG" 2>&1 &
	SUBCONVERTER_PID=$!
	sleep 1
	if ! kill -0 "$SUBCONVERTER_PID" >/dev/null 2>&1; then
		wait "$SUBCONVERTER_PID" >/dev/null 2>&1
		SUBCONVERTER_PID=""
		direct_log "Clash-Yaml兼容转换所需SubConverter启动失败。"
		return 1
	fi
	direct_log "Clash-Yaml兼容转换已启动本地SubConverter，进程：$SUBCONVERTER_PID。"
	return 0
}

validate_direct_group_coverage(){
	candidate=$1
	group_count=$(awk '
		/^proxy-groups:/ { in_groups=1; next }
		in_groups && /^[^[:space:]]/ { in_groups=0 }
		in_groups && /^  - name:/ { count++ }
		END { print count+0 }
	' "$candidate")
	[ "$group_count" = "3" ] || {
		direct_log "Clash-Yaml兼容转换结果分组异常：检测到${group_count}个自定义分组，应为3个。"
		return 1
	}
	for required_group in "🚀节点选择" "♻️自动选择" "🔯故障转移"; do
		grep -Fq "name: ${required_group}" "$candidate" || {
			direct_log "Clash-Yaml兼容转换结果缺少分组：${required_group}。"
			return 1
		}
	done
	proxy_count=$(awk '
		/^proxies:/ { in_proxies=1; next }
		in_proxies && /^[^[:space:]]/ { in_proxies=0 }
		in_proxies && /^  - / { count++ }
		END { print count+0 }
	' "$candidate")
	count_direct_group_members(){
		awk -v wanted="$1" '
			/^proxy-groups:/ { in_groups=1; next }
			in_groups && /^[^[:space:]]/ { in_groups=0; in_members=0 }
			in_groups && /^  - name:/ {
				current=$0
				sub(/^  - name:[[:space:]]*/, "", current)
				gsub(/^[\047"]|[\047"]$/, "", current)
				in_members=0
				next
			}
			in_groups && current==wanted && /^    proxies:/ { in_members=1; next }
			in_members && /^      - / { count++; next }
			in_members && !/^      - / && !/^[[:space:]]*$/ { in_members=0 }
			END { print count+0 }
		' "$candidate"
	}
	auto_members=$(count_direct_group_members "♻️自动选择")
	select_members=$(count_direct_group_members "🚀节点选择")
	fallback_members=$(count_direct_group_members "🔯故障转移")
	expected_select_members=$((proxy_count + 1))
	if [ "$proxy_count" -le 0 ] || [ "$auto_members" != "$proxy_count" ] || [ "$select_members" != "$expected_select_members" ] || [ "$fallback_members" != "$proxy_count" ]; then
		direct_log "Clash-Yaml兼容转换节点覆盖校验失败：节点${proxy_count}，自动选择${auto_members}，节点选择${select_members}，故障转移${fallback_members}。"
		return 1
	fi
	direct_log "Clash-Yaml兼容转换分组校验通过：${proxy_count}个节点已完整进入3个策略组。"
	return 0
}

validate_direct_core(){
	candidate=$1
	core_import_log="/tmp/upload/merlinclash_direct_core_test_$$.log"
	: > "$core_import_log"
	chmod 600 "$core_import_log" 2>/dev/null
	if /jffs/softcenter/bin/clash -t -d /jffs/softcenter/merlinclash -f "$candidate" >"$core_import_log" 2>&1; then
		rm -f "$core_import_log"
		direct_log "Clash-Yaml配置已通过Mihomo v1.14.5导入前校验。"
		return 0
	fi
	core_import_error=$(sed -n 's/^MERLINCLASH_CORE_ERROR=//p' "$core_import_log" | head -n 1)
	core_diagnostic=$(sed -n 's/^MERLINCLASH_CORE_DIAGNOSTIC=//p' "$core_import_log" | head -n 1)
	[ -n "$core_import_error" ] || core_import_error="当前配置未通过Mihomo v1.14.5测试"
	direct_log "Clash-Yaml导入前校验失败：${core_import_error}。"
	case "$core_diagnostic" in
	/tmp/upload/merlinclash_core_test_failed_[0-9]*.log)
		direct_log "内核原始诊断保留在：${core_diagnostic}"
		;;
	esac
	direct_log "已拒绝导入并保留原配置；包装器诊断：${core_import_log}"
	return 1
}

prepare_direct_yaml_for_import(){
	raw_yaml=$1
	if ! protocol_counts=$(count_direct_incompatible_proxies "$raw_yaml"); then
		direct_log "Clash-Yaml协议扫描失败，已拒绝导入并保留原配置。"
		return 1
	fi
	if ! printf '%s\n' "$protocol_counts" | grep -q '^[0-9][0-9]*:[0-9][0-9]*$'; then
		direct_log "Clash-Yaml协议扫描结果异常，已拒绝导入并保留原配置。"
		return 1
	fi
	hysteria2_count=${protocol_counts%%:*}
	tuic_count=${protocol_counts#*:}
	if [ "$hysteria2_count" -eq 0 ] && [ "$tuic_count" -eq 0 ]; then
		direct_log "Clash-Yaml未检测到Hysteria2/TUIC，保留原始配置并执行核心预检。"
		validate_direct_core "$raw_yaml"
		return $?
	fi
	direct_log "Clash-Yaml检测到Hysteria2 ${hysteria2_count}个、TUIC ${tuic_count}个，开始兼容转换；VLESS将保留。"
	if ! validate_direct_filter_file; then
		direct_log "Clash-Yaml兼容过滤脚本缺失或校验失败，已拒绝导入并保留原配置。"
		return 1
	fi
	start_direct_subconverter || return 1
	DIRECT_COMPAT_CANDIDATE="/tmp/upload/merlinclash_direct_compat_$$.candidate"
	rm -f "$DIRECT_COMPAT_CANDIDATE"
	http_code=$(curl -4ksS --max-time 90 -G \
		--user-agent "$CLASH_SUBSCRIPTION_USER_AGENT" \
		--data-urlencode "target=clash" \
		--data-urlencode "new_name=true" \
		--data-urlencode "url=$merlinc_link" \
		--data-urlencode "insert=false" \
		--data-urlencode "config=ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini" \
		--data-urlencode "include=" \
		--data-urlencode "exclude=" \
		--data-urlencode "append_type=false" \
		--data-urlencode "emoji=true" \
		--data-urlencode "udp=true" \
		--data-urlencode "fdn=true" \
		--data-urlencode "sort=true" \
		--data-urlencode "scv=true" \
		--data-urlencode "tfo=true" \
		--data-urlencode "xudp=true" \
		--data-urlencode "filter_script=path:$DIRECT_FILTER_FILE" \
		--data-urlencode "token=password" \
		-o "$DIRECT_COMPAT_CANDIDATE" -w '%{http_code}' \
		"http://127.0.0.1:25500/sub" 2>>"$DIRECT_SUBCONVERTER_LOG")
	curl_status=$?
	stop_direct_subconverter
	if [ "$curl_status" != "0" ] || [ "$http_code" != "200" ] || [ ! -s "$DIRECT_COMPAT_CANDIDATE" ]; then
		direct_log "Clash-Yaml兼容转换失败：curl状态${curl_status}，HTTP ${http_code:-000}；已保留原配置。"
		return 1
	fi
	/bin/sh /jffs/softcenter/scripts/clash_checkyaml.sh "$DIRECT_COMPAT_CANDIDATE"
	candidate_check=$?
	if [ "$candidate_check" != "1" ]; then
		direct_log "Clash-Yaml兼容转换结果结构不合法，已拒绝导入并保留原配置。"
		return 1
	fi
	if ! remaining_counts=$(count_direct_incompatible_proxies "$DIRECT_COMPAT_CANDIDATE"); then
		direct_log "Clash-Yaml兼容转换结果协议扫描失败，已拒绝导入并保留原配置。"
		return 1
	fi
	if [ "$remaining_counts" != "0:0" ]; then
		direct_log "Clash-Yaml兼容过滤未生效：结果仍含Hysteria2/TUIC ${remaining_counts}，已拒绝导入并保留原配置。"
		return 1
	fi
	validate_direct_group_coverage "$DIRECT_COMPAT_CANDIDATE" || return 1
	validate_direct_core "$DIRECT_COMPAT_CANDIDATE" || return 1
	mv -f "$DIRECT_COMPAT_CANDIDATE" "$raw_yaml" || {
		direct_log "Clash-Yaml兼容结果替换临时下载文件失败，已保留原配置。"
		return 1
	}
	DIRECT_COMPAT_CANDIDATE=""
	direct_log "Clash-Yaml兼容转换完成：Hysteria2/TUIC已排除，VLESS及其余兼容节点已保留。"
	return 0
}

cleanup_direct_runtime(){
	stop_direct_subconverter
	[ -n "$DIRECT_COMPAT_CANDIDATE" ] && rm -f "$DIRECT_COMPAT_CANDIDATE"
}

get(){
	a=$(echo $(dbus get $1))
	a=$(echo $(dbus get $1))
	echo $a
}
b(){
	if [ -f "/jffs/softcenter/bin/base64_decode" ]; then #HND有这个
		base=base64_decode
		echo $base
	elif [ -f "/bin/base64" ]; then #HND是这个
		base=base64
		echo "$base -d"
	elif [ -f "/sbin/base64" ]; then
		base=base64
		echo "$base -d"
	else
		echo_date "【错误】固件缺少base64decode文件，无法正常订阅，直接退出" >> $LOG_FILE
		echo_date "解决办法请查看MerlinClash Wiki" >> $LOG_FILE
		echo BBABBBBC >> $LOG_FILE
		exit 1
	fi
}
decode_url_link(){
	local link=$1
	local len=$(echo $link | wc -L)
	local mod4=$(($len%4))
	b64=$(b)
	echo_date "b64=$b64" >> LOG_FILE
	if [ "$mod4" -gt "0" ]; then
		local var="===="
		local newlink=${link}${var:$mod4}
		echo -n "$newlink" | sed 's/-/+/g; s/_/\//g' | $b64 2>/dev/null
	else
		echo -n "$link" | sed 's/-/+/g; s/_/\//g' | $b64 2>/dev/null
	fi
}

download_clash_yaml(){
	local download_url=$1
	local download_file=$2
	local download_log=$3
	local curl_status
	local wget_status

	rm -f "$download_file"
	curl -L --user-agent "$CLASH_SUBSCRIPTION_USER_AGENT" -4sSk \
		--connect-timeout 20 "$download_url" -o "$download_file"
	curl_status=$?
	if [ "$curl_status" = "0" ] && [ -s "$download_file" ]; then
		return 0
	fi

	if [ "$curl_status" = "0" ]; then
		echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..." >> "$download_log"
	else
		echo_date "使用curl下载订阅失败，尝试更换wget进行下载..." >> "$download_log"
	fi
	rm -f "$download_file"
	case "$download_url" in
		https://*)
			wget --user-agent="$CLASH_SUBSCRIPTION_USER_AGENT" --no-check-certificate \
				-t3 -T30 -4 -O "$download_file" "$download_url"
			;;
		*)
			wget --user-agent="$CLASH_SUBSCRIPTION_USER_AGENT" \
				-t3 -T30 -4 -O "$download_file" "$download_url"
			;;
	esac
	wget_status=$?
	if [ "$wget_status" != "0" ] || [ ! -s "$download_file" ]; then
		echo_date "wget下载订阅失败或下载内容为空..." >> "$download_log"
		return 1
	fi
	return 0
}


start_online_update(){
	updateflag="start_online_update"
	link1=$(get merlinclash_links)
	links=$(decode_url_link $link1)
	merlinc_link=$links
	LINK_FORMAT=$(echo "$merlinc_link" | grep -E "^http://|^https://")
	echo_date "订阅地址已载入（日志已隐藏）"
	if [ -z "$LINK_FORMAT" ]; then
		echo_date "订阅地址错误！检测到你输入的订阅地址并不是标准网址格式！"
		sleep 2
		echo_date "退出订阅程序" >> $LOG_FILE
	else
		upname_tmp=$(get merlinclash_uploadrename)
		
		time=$(date "+%Y%m%d-%H%M%S")
		newname=$(echo $time | awk -F'-' '{print $2}')
		if [ -n "$upname_tmp" ]; then
			upname=$upname_tmp.yaml
		else
			upname=$newname.yaml
		fi
		echo_date "上传文件重命名为：$upname" >> $LOG_FILE
		#echo_date merlinclash_link=$merlinc_link >> $LOG_FILE
		echo_date "使用常规网络下载..." >> $LOG_FILE
		download_clash_yaml "$merlinc_link" "/tmp/upload/$upname" "$LOG_FILE" || failed_warning_clash
		echo_date "配置文件下载完成" >>$LOG_FILE
		echo_date "已获取Clash配置文件" >> $LOG_FILE
		echo_date "yaml文件合法性检查" >> $LOG_FILE
		check_yamlfile
		yaml_check_status=$?
		if [ "$yaml_check_status" = "1" ] && prepare_direct_yaml_for_import "/tmp/upload/$upname"; then
		#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
			echo_date "执行yaml文件预处理工作" >> $LOG_FILE
			if ! sh /jffs/softcenter/scripts/clash_yaml_sub.sh; then
				echo_date "yaml文件预处理失败，已停止本次导入。" >> $LOG_FILE
				return 1
			fi
			#20200803写入字典
			echo_date "开始创建字典" >> $LOG_FILE
			write_dictionary
			echo_date "字典创建完成" >> $LOG_FILE	
			echo_date "订阅完成" >> $LOG_FILE				
		else
			echo_date "yaml文件不兼容或格式不合法，已拒绝导入并保留原配置。" >> $LOG_FILE
			rm -f "/tmp/upload/$upname"
			return 1
		fi		
	fi
}

start_regular_update(){
	updateflag="start_regular_update"
	merlinc_link=""
	upname=""
	subscription_type=""
	
	merlinc_link=$2
	upname=$1
	echo_date "【配置名是：$upname" >> $Regularlog
	upname=$upname.yaml
	subscription_type="1"
	echo_date "使用常规网络下载..." >> $Regularlog
	download_clash_yaml "$merlinc_link" "/tmp/upload/$upname" "$Regularlog" || return 1
	echo_date "订阅下载完成" >> $Regularlog
	echo_date "已获取Clash配置文件" >> $Regularlog
	echo_date "yaml文件合法性检查" >> $Regularlog
	check_yamlfile
	yaml_check_status=$?
	if [ "$yaml_check_status" = "1" ] && prepare_direct_yaml_for_import "/tmp/upload/$upname"; then
	#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
		echo_date "执行yaml文件处理工作" >> $Regularlog
		if ! sh /jffs/softcenter/scripts/clash_yaml_sub.sh; then
			echo_date "yaml文件预处理失败，本次更新未完成。" >> $Regularlog
			return 1
		fi
		#20200803写入字典
		#write_dictionary	
		echo_date "订阅完成" >> $Regularlog				
	else
		echo_date "yaml文件不兼容或格式不合法，已拒绝导入并保留原配置。" >> $Regularlog
		rm -f "/tmp/upload/$upname"
		return 1
	fi
}

write_dictionary(){
	/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" 
}

failed_warning_clash(){
	cleanup_direct_runtime
	rm -f "/tmp/upload/$upname"
	echo_date "获取文件失败！！请检查网络！" >> $LOG_FILE
	echo_date "===================================================================" >> $LOG_FILE
	echo BBABBBBC
	exit 1
}

check_yamlfile(){
	/bin/sh /jffs/softcenter/scripts/clash_checkyaml.sh "/tmp/upload/$upname"
}
set_lock(){
	exec 9>"$LOCK_FILE" || {
		echo_date "无法创建订阅进程锁，已停止本次下载。" >> "$LOG_FILE"
		return 1
	}
	if ! flock -n 9; then
		echo_date "订阅脚本已经在运行，请稍候再试！" >> "$LOG_FILE"
		return 1
	fi
	LOCK_HELD=1
	trap 'cleanup_direct_runtime; unset_lock' 0
	trap 'cleanup_direct_runtime; unset_lock; exit 1' 1 2 15
	return 0
}

unset_lock(){
	if [ "$LOCK_HELD" = "1" ]; then
		flock -u 9 2>/dev/null
		LOCK_HELD=0
	fi
}

set_lock || exit 1
rm -f "$LOG_FILE"
rm -f /tmp/upload/*.yaml
rm -f /tmp/upload/merlinclash_direct_core_test_*.log

case $2 in
2)
	echo "" > $LOG_FILE
	http_response "$1"
	echo_date "在线clash订阅" >> $LOG_FILE
	echo_date "clash订阅链接处理" >> $LOG_FILE
	start_online_update >> $LOG_FILE
	echo BBABBBBC >> $LOG_FILE
	;;
1)
	echo_date "clash订阅定时更新" >> $LOG_FILE
	echo_date "clash订阅定时更新" >> $Regularlog
	start_regular_update "$1" "$3" >> $LOG_FILE
	update_status=$?
	echo_date "" >> $Regularlog
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
esac
