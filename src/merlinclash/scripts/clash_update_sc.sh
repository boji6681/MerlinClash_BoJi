#!/bin/sh

source /jffs/softcenter/scripts/base.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOG_FILE=/tmp/upload/merlinclash_log.txt
get(){
	a=$(echo $(dbus get $1))
	a=$(echo $(dbus get $1))
	echo $a
}

validate_boji_update_template_file(){
	template_file=$1
	[ -s "$template_file" ] || return 1
	first_hex=$(od -An -tx1 -N3 "$template_file" 2>/dev/null | tr -d ' \n')
	[ "$first_hex" != "efbbbf" ] || return 1
	first_line=$(sed -n '1p' "$template_file" | tr -d '\r')
	[ "$first_line" = "[custom]" ] || return 1
	cr_char=$(printf '\r')
	grep -q "$cr_char" "$template_file" && return 1
	template_groups=$(grep -c '^custom_proxy_group=' "$template_file")
	template_rules=$(grep -c '^ruleset=' "$template_file")
	[ "$template_groups" = "3" ] && [ "$template_rules" = "165" ] && \
		grep -q '^ruleset=♻️自动选择,snippets/boji_rules/GlobalMedia\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIPrimary\.list$' "$template_file" && \
		grep -q '^ruleset=DIRECT,snippets/boji_rules/ChinaAI\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIRegional\.list$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.1\.1\.1/32,no-resolve$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.0\.0\.1/32,no-resolve$' "$template_file" && \
		grep -q '^ruleset=🚀节点选择,\[\]FINAL$' "$template_file" && \
		! grep -q '^ruleset=GLOBAL,\[\]FINAL$' "$template_file"
}

validate_boji_update_compact_rule_dir(){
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

url_main="https://raw.githubusercontent.com/flyhigherpi/merlinclash_clash_related/master/subconverter_rules"
url_cdn="https://raw.iqiq.io/flyhigherpi/merlinclash_clash_related/master/subconverter_rules"
yamlname=$(get merlinclash_yamlsel)
yamlpath=/jffs/softcenter/merlinclash/yaml_use/$yamlname.yaml
mcsv=$(get merlinclash_scrule_version)
scver=""
cdn_flag=""

get_latest_version_cdn(){
	cdn_flag="1"
	rm -rf /tmp/upload/subconverterrule_latest_info.txt
	if [ -z "$mcsv" ]; then
		echo_date "为SC规则文件版本赋初始值0" >> $LOG_FILE		
		mcsv=0
		dbus set merlinclash_scrule_version=$mcsv
		
	fi
	echo_date "SC规则文件版本为$mcsv" >> $LOG_FILE
	echo_date "检测SC规则文件最新版本..." >> $LOG_FILE

	curl -4sk --connect-timeout 5 $url_cdn/lastest.txt > /tmp/upload/subconverterrule_latest_info.txt
	if [ "$?" == "0" ];then
		if [ -z "`cat /tmp/upload/subconverterrule_latest_info.txt`" ];then 
			echo_date "获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		if [ -n "`cat /tmp/upload/subconverterrule_latest_info.txt|grep "404"`" ];then
			echo_date "error:404 | 获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		if [ -n "$(cat /tmp/upload/subconverterrule_latest_info.txt|grep "500")" ];then
			echo_date "error:500 | 获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		scVERSION=$(cat /tmp/upload/subconverterrule_latest_info.txt | sed 's/s//g') || 0
	
		echo_date "检测到sc规则文件最新版本：s$scVERSION" >> $LOG_FILE
		if [ ! -f "/jffs/softcenter/merlinclash/subconverter/rules/ACL4SSR/Clash/LocalAreaNetwork.list" ];then
			echo_date "规则文件丢失！重新下载！" >> $LOG_FILE
			CUR_VER="0"
		else
			CUR_VER=$mcsv
			echo_date "当前已内置规则文件版本：s$CUR_VER" >> $LOG_FILE
		fi
		COMP=$(versioncmp $CUR_VER $scVERSION)
		if [ "$COMP" == "1" ];then
			[ "$CUR_VER" != "0" ] && echo_date "内置规则文件低于最新版本，开始更新..." >> $LOG_FILE
			scver=$scVERSION
			update_now s$scVERSION
		else				
			echo_date "内置规则文件已经是最新，退出更新程序!" >> $LOG_FILE
		fi
	else
		echo_date "获取规则文件最新版本信息失败！" >> $LOG_FILE
		failed_warning_clash
	fi
}

get_latest_version(){
	rm -rf /tmp/upload/subconverterrule_latest_info.txt
	if [ -z "$mcsv" ]; then
		echo_date "为SC规则文件版本赋初始值0" >> $LOG_FILE		
		mcsv=0
		dbus set merlinclash_scrule_version=$mcsv
		
	fi
	echo_date "SC规则文件版本为$mcsv" >> $LOG_FILE
	echo_date "检测SC规则文件最新版本..." >> $LOG_FILE

	curl -4sk --connect-timeout 5 $url_main/lastest.txt > /tmp/upload/subconverterrule_latest_info.txt
	if [ "$?" == "0" ];then
		if [ -z "`cat /tmp/upload/subconverterrule_latest_info.txt`" ];then 
			echo_date "获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		if [ -n "`cat /tmp/upload/subconverterrule_latest_info.txt|grep "404"`" ];then
			echo_date "error:404 | 获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		if [ -n "$(cat /tmp/upload/subconverterrule_latest_info.txt|grep "500")" ];then
			echo_date "error:500 | 获取规则文件最新版本失败！" >> $LOG_FILE
			failed_warning_clash
		fi
		scVERSION=$(cat /tmp/upload/subconverterrule_latest_info.txt | sed 's/s//g') || 0
	
		echo_date "检测到sc规则文件最新版本：s$scVERSION" >> $LOG_FILE
		if [ ! -f "/jffs/softcenter/merlinclash/subconverter/rules/ACL4SSR/Clash/LocalAreaNetwork.list" ];then
			echo_date "规则文件丢失！重新下载！" >> $LOG_FILE
			CUR_VER="0"
		else
			CUR_VER=$mcsv
			echo_date "当前已内置规则文件版本：s$CUR_VER" >> $LOG_FILE
		fi
		COMP=$(versioncmp $CUR_VER $scVERSION)
		if [ "$COMP" == "1" ];then
			[ "$CUR_VER" != "0" ] && echo_date "内置规则文件低于最新版本，开始更新..." >> $LOG_FILE
			scver=$scVERSION
			update_now s$scVERSION
		else				
			echo_date "内置规则文件已经是最新，退出更新程序!" >> $LOG_FILE
		fi
	else
		echo_date "获取规则文件最新版本信息失败！尝试从CDN地址下载" >> $LOG_FILE
		get_latest_version_cdn
	fi
}

failed_warning_clash(){
	echo_date "获取文件失败！！请检查网络！应该是raw.githubusercontent.com解析污染" >> $LOG_FILE
	echo_date "请尝试打开【高级模式】--【代理路由自身访问】！" >> $LOG_FILE
	echo_date "===================================================================" >> $LOG_FILE
	echo BBABBBBC
	exit 1
}

update_now(){
	rm -rf /tmp/scrule
	mkdir -p /tmp/scrule && cd /tmp/scrule
	if [ $cdn_flag == "1" ]; then
		url=$url_cdn
	else
		url=$url_main
	fi
	echo_date "开始下载校验文件：md5sum.txt" >> $LOG_FILE
	wget --no-check-certificate --timeout=20 -qO - $url/$1/md5sum.txt > /tmp/scrule/md5sum.txt
	if [ "$?" != "0" ];then
		echo_date "md5sum.txt下载失败！" >> $LOG_FILE
		md5sum_ok=0
	else
		md5sum_ok=1
		echo_date "md5sum.txt下载成功..." >> $LOG_FILE
	fi
	
	echo_date "开始下载规则文件" >> $LOG_FILE
	#wget --no-check-certificate --timeout=20 --tries=1 $url_main/$1/Clash.tar.gz
	wget --no-check-certificate --timeout=20 --tries=1 $url/$1/rules.tar.gz
	if [ "$?" != "0" ];then
		echo_date "规则文件下载失败！" >> $LOG_FILE
		clash_ok=0
	else
		clash_ok=1
		echo_date "规则文件下载成功..." >> $LOG_FILE
	fi	

	if [ "$md5sum_ok" == "1" ] && [ "$clash_ok" == "1" ]; then
		check_md5sum
	else
		echo_date "下载失败，请检查你的网络！" >> $LOG_FILE
		echo_date "请打开【高级模式】--【代理路由自身访问】再试！" >> $LOG_FILE
		echo_date "===================================================================" >> $LOG_FILE
		echo BBABBBBC
		exit 1
	fi
}

check_md5sum(){
	cd /tmp/scrule
	echo_date "校验下载的文件!" >> $LOG_FILE
	#sc_LOCAL_MD5=$(md5sum Clash.tar.gz|awk '{print $1}')
	sc_LOCAL_MD5=$(md5sum rules.tar.gz|awk '{print $1}')
	echo_date "已下载常规规则文件md5值是：$sc_LOCAL_MD5" >> $LOG_FILE

	
	sc_ONLINE_MD5=$(cat md5sum.txt|awk '{print $1}')
	echo_date "服务器文件记录的md5值是：$sc_ONLINE_MD5" >> $LOG_FILE
	if [ "$sc_LOCAL_MD5"x = "$sc_ONLINE_MD5"x ]; then
		echo_date "文件校验通过!" >> $LOG_FILE
		install_scrule
	else
		echo_date "校验未通过，下载文件不完整，请检查你的网络！" >> $LOG_FILE
		echo_date "请打开【高级模式】--【代理路由自身访问】再试！" >> $LOG_FILE
		echo_date "===================================================================" >> $LOG_FILE
		echo BBABBBBC
		exit 1
	fi
}

install_scrule(){
	echo_date "开始覆盖最新规则!" >> $LOG_FILE
	move_scrule
}

move_scrule(){
	echo_date "开始替换规则文件... " >> $LOG_FILE
	#解压缩
	cd /tmp/scrule
	#tar -zxvf Clash.tar.gz >/dev/null 2>&1
	tar -zxvf rules.tar.gz >/dev/null 2>&1
	if [ "$?" == "0" ];then
		echo_date 解压完成！>> $LOG_FILE
		#cp -rf /tmp/scrule/Clash/* /jffs/softcenter/merlinclash/subconverter/rules/ACL4SSR/Clash/
		#chmod +x /jffs/softcenter/merlinclash/subconverter/rules/ACL4SSR/Clash/*
		cp -rf /tmp/scrule/rules/rules/* /jffs/softcenter/merlinclash/subconverter/rules/  #20210116
		cp -rf /tmp/scrule/rules/ruleconfig/* /jffs/softcenter/merlinclash/subconverter/ruleconfig/  #20210116
		# 在线规则包可能包含不同分组结构，更新后必须恢复本机波吉专用模板。
		BOJI_RULE_BACKUP=/jffs/softcenter/merlinclash/conf/ACL4SSR_Online_Mini_MultiCountry_BoJi.ini
		BOJI_RULE_TARGET=/jffs/softcenter/merlinclash/subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini
		BOJI_COMPACT_RULE_BACKUP_DIR=/jffs/softcenter/merlinclash/conf/BoJi_rules
		BOJI_COMPACT_RULE_TARGET_DIR=/jffs/softcenter/merlinclash/subconverter/snippets/boji_rules
		if validate_boji_update_template_file "$BOJI_RULE_BACKUP" && validate_boji_update_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"; then
			if ! mkdir -p "$BOJI_COMPACT_RULE_TARGET_DIR" || \
				! cp -f "$BOJI_RULE_BACKUP" "$BOJI_RULE_TARGET" || \
				! cp -f "$BOJI_COMPACT_RULE_BACKUP_DIR"/*.list "$BOJI_COMPACT_RULE_TARGET_DIR"/; then
				echo_date "波吉专用模板或压缩规则恢复失败，停止规则更新！" >> $LOG_FILE
				exit 1
			fi
			if ! validate_boji_update_template_file "$BOJI_RULE_TARGET" || ! validate_boji_update_compact_rule_dir "$BOJI_COMPACT_RULE_TARGET_DIR"; then
				echo_date "波吉专用模板或压缩规则恢复后校验失败，停止规则更新！" >> $LOG_FILE
				exit 1
			fi
			echo_date "已恢复波吉专用本地模板及4个压缩规则文件，阻止在线规则包覆盖。" >> $LOG_FILE
		else
			echo_date "波吉专用本地模板或压缩规则备份无效，停止规则更新以避免恢复旧13组模板！" >> $LOG_FILE
			exit 1
		fi
		chmod +x /jffs/softcenter/merlinclash/subconverter/rules/*
		chmod +x /jffs/softcenter/merlinclash/subconverter/ruleconfig/*
		dbus set merlinclash_scrule_version="$scver"

		echo_date "规则文件文件替换成功... " >> $LOG_FILE
		echo_date "使用subconverter转换订阅时将使用新的规则文件... " >> $LOG_FILE
		cd
		rm -rf /tmp/scrule
	else
		echo_date 解压错误，错误代码："$?"！ >> $LOG_FILE
		echo_date 估计是错误或者不完整的更新包！>> $LOG_FILE
		echo_date 删除相关文件并退出... >> $LOG_FILE
		cd
		rm -rf /tmp/scrule
		echo BBABBBBC >> $LOG_FILE
		exit 
	fi

}

case $2 in
18)
	echo "更新SC规则文件" > $LOG_FILE
	http_response "$1"
	echo_date "===================================================================" >> $LOG_FILE
	echo_date "                规则文件更新(基于sadog v2ray程序更新修改)" >> $LOG_FILE
	echo_date "===================================================================" >> $LOG_FILE
	get_latest_version >> $LOG_FILE 2>&1
	echo_date "===================================================================" >> $LOG_FILE
	echo BBABBBBC >> $LOG_FILE
	;;
esac
