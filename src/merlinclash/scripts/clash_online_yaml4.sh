#!/bin/sh

source /jffs/softcenter/scripts/base.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOG_FILE=/tmp/upload/merlinclash_log.txt

LOCK_FILE=/var/lock/yaml_online_update.lock
flag=0
upname=""
upname_tmp=""
#subscription_type：1:Clash-Yaml配置下载 2:HND_小白订阅 3：384_小白订阅 4：HND_SC订阅 5:384_ACL订阅 
#subscription_type：6：HND_自定订阅 7：HND_远程订阅 8:384_远程订阅
subscription_type=""
dictionary=/jffs/softcenter/merlinclash/yaml_bak/subscription.txt
updateflag=""

Regularlog=/tmp/upload/merlinclash_regular.log
#rm -rf $Regularlog
local_domain=$(nvram get local_domain)
subconverter_local_addr="127.0.0.1"
BOJI_CORE_FILTER_FILE=/jffs/softcenter/merlinclash/subconverter/snippets/core_v1145_compat_filter.js
BOJI_CORE_FILTER_QUERY='filter_script=path%3A%2Fjffs%2Fsoftcenter%2Fmerlinclash%2Fsubconverter%2Fsnippets%2Fcore_v1145_compat_filter.js&token=password'
BOJI_COMPACT_RULE_DIR=/jffs/softcenter/merlinclash/subconverter/snippets/boji_rules
BOJI_COMPACT_RULE_BACKUP_DIR=/jffs/softcenter/merlinclash/conf/BoJi_rules

boji_log(){
	echo_date "$1" >> "$LOG_FILE"
	if [ "$updateflag" = "start_regular_update" ]; then
		echo_date "$1" >> "$Regularlog"
	fi
}

redact_subconverter_link(){
	printf '%s\n' "$1" | sed \
		-e 's/\([?&]url=\)[^&]*/\1[redacted]/g' \
		-e 's/\([?&]token=\)[^&]*/\1[redacted]/g'
}

validate_boji_filter_file(){
	[ -s "$BOJI_CORE_FILTER_FILE" ] && \
		grep -Fq 'function filter(node)' "$BOJI_CORE_FILTER_FILE" && \
		grep -Fq 'type === "HYSTERIA2"' "$BOJI_CORE_FILTER_FILE" && \
		grep -Fq 'type === "TUIC"' "$BOJI_CORE_FILTER_FILE"
}

append_boji_core_filter(){
	[ "$subscription_type" = "4" ] || return 0
	[ "$_name" = "BoJi_" ] || return 0
	case "$links" in
	*'config=ruleconfig%2FACL4SSR_Online_Mini_MultiCountry.ini'*)
		if ! validate_boji_filter_file; then
			boji_log "波吉专用兼容过滤脚本缺失或损坏，已停止转换并保留原配置。"
			return 1
		fi
		links="${links}&${BOJI_CORE_FILTER_QUERY}"
		boji_log "已启用Mihomo v1.14.5兼容过滤：排除Hysteria2和TUIC，保留VLESS。"
		;;
	esac
	return 0
}

count_boji_incompatible_proxies(){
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
mcflag=$(get merlinclash_flag)
URLflag=$(get merlinclash_customurl_cbox)
get_subcsel_name(){
	case "$1" in
		tshl)
			echo "天枢互联"
		;;
		id9)
			echo "品云"
		;;
		maoxiong)
			echo "猫熊"
		;;
		heroku)
			echo "HEROKU"
		;;
		custom)
			echo "自定义"
		;;
	esac
}	
get_acl4ssrsel_name() {
	case "$1" in
		ZHANG)
			echo "Merlin Clash_常规规则"
		;;
		ZHANG_NoAuto)
			echo "Merlin Clash_常规无测速"
		;;
		ZHANG_Media)
			echo "Merlin Clash_多媒体全量"
		;;
		ZHANG_Media_NoAuto)
			echo "Merlin Clash_多媒体全量无测速"
		;;
		ZHANG_Media_Area_UrlTest)
			echo "Merlin Clash_多媒体全量分地区测速"
		;;
		ZHANG_Media_Area_FallBack)
			echo "Merlin Clash_多媒体全量分地区故障转移"
		;;
		ACL4SSR_Online)
			echo "Online默认版_分组比较全"
		;;
		ACL4SSR_Online_AdblockPlus)
			echo "AdblockPlus_更多去广告"
		;;
		ACL4SSR_Online_NoAuto)
			echo "NoAuto_无自动测速"
		;;
		ACL4SSR_Online_NoReject)
			echo "NoReject_无广告拦截规则"
		;;
		ACL4SSR_Online_Mini)
			echo "Mini_精简版"
		;;
		ACL4SSR_Online_Mini_AdblockPlus)
			echo "Mini_AdblockPlus_精简版更多去广告"
		;;
		ACL4SSR_Online_Mini_NoAuto)
			echo "Mini_NoAuto_精简版无自动测速"
		;;
		ACL4SSR_Online_Mini_Fallback)
			echo "Mini_Fallback_精简版带故障转移"
		;;
		ACL4SSR_Online_Mini_MultiMode)
			echo "Mini_MultiMode_精简版自动测速故障转移负载均衡"
		;;
		ACL4SSR_Online_Full)
			echo "Full全分组_重度用户使用"
		;;
		ACL4SSR_Online_Full_NoAuto)
			echo "Full全分组_无自动测速"
		;;
		ACL4SSR_Online_Full_AdblockPlus)
			echo "Full全分组_更多去广告"
		;;
		ACL4SSR_Online_Full_Netflix)
			echo "Full全分组_奈飞全量"
		;;
		ACL4SSR_Online_Full_Google)
			echo "Full全分组_谷歌细分"
		;;
		ACL4SSR_Online_Full_MultiMode)
			echo "Full全分组_多模式"
		;;
		ACL4SSR_Online_Mini_MultiCountry)
			echo "波吉专用"
		;;
	esac
}

start_online_update_hnd(){
	clashtarget=$(get merlinclash_clashtarget)
	acl4ssrsel=$(get merlinclash_acl4ssrsel)
	emoji=$(get merlinclash_subconverter_emoji)
	udp=$(get merlinclash_subconverter_udp)
	xudp=$(get merlinclash_subconverter_xudp)
	appendtype=$(get merlinclash_subconverter_append_type)
	sort=$(get merlinclash_subconverter_sort)
	fdn=$(get merlinclash_subconverter_fdn)
	scv=$(get merlinclash_subconverter_scv)
	tfo=$(get merlinclash_subconverter_tfo)
	include=$(get merlinclash_subconverter_include)
	exclude=$(get merlinclash_subconverter_exclude)
	updateflag="start_online_update"
	customrule=$(get merlinclash_customrule_cbox)
	subscription_type="4"
	if [ "$emoji" == "1" ]; then
		emoji="true"
	else
		emoji="false"
	fi
	if [ "$udp" == "1" ]; then
		udp="true"
	else
		udp="false"
	fi
	if [ "$xudp" == "1" ]; then
		xudp="true"
	else
		xudp="false"
	fi
	if [ "$appendtype" == "1" ]; then
		appendtype="true"
	else
		appendtype="false"
	fi
	if [ "$sort" == "1" ]; then
		sort="true"
	else
		sort="false"
	fi
	if [ "$fdn" == "1" ]; then
		fdn="true"
	else
		fdn="false"
	fi
	if [ "$scv" == "1" ]; then
		scv="true"
	else
		scv="false"
	fi
	if [ "$tfo" == "1" ]; then
		tfo="true"
	else
		tfo="false"
	fi
	#20200807处理%0A替换成%7C，换行替换成|
	links3=$(get merlinclash_links3)
	links=$(decode_url_link $links3)
	merlinc_link=$(echo $links | sed 's/%0A/%7C/g')
	echo_date "订阅地址已载入（日志已隐藏）" >> $LOG_FILE
	upname_tmp=$(get merlinclash_uploadrename4)
	#echo_date "订阅文件重命名为：$upname_tmp" >> $LOG_FILE
	time=$(date "+%Y%m%d-%H%M%S")
	newname=$(echo $time | awk -F'-' '{print $2}')
	echo_date "配置名是：$upname_tmp" >> $LOG_FILE
	if [ "$customrule" == "0" ]; then
		case $acl4ssrsel in
		ZHANG)
			_name="MCC_"
			;;
		ZHANG_NoAuto)
			_name="MNA_"
			;;
		ZHANG_Media)
			_name="MM_"
			;;	
		ZHANG_Media_NoAuto)
			_name="MMN_"
			;;	
		ZHANG_Media_Area_UrlTest)
			_name="MAU_"
			;;	
		ZHANG_Media_Area_FallBack)
			_name="MAF_"
			;;
		ACL4SSR_Online)
			_name="OL_"
			;;
		ACL4SSR_Online_AdblockPlus)
			_name="AP_"
			;;
		ACL4SSR_Online_NoAuto)
			_name="NA_"
			;;
		ACL4SSR_Online_NoReject)
			_name="NR_"
			;;
		ACL4SSR_Online_Mini)
			_name="Mini_"
			;;
		ACL4SSR_Online_Mini_AdblockPlus)
			_name="MAP_"
			;;
		ACL4SSR_Online_Mini_NoAuto)
			_name="MNA_"
			;;
		ACL4SSR_Online_Mini_Fallback)
			_name="MF_"
			;;
		ACL4SSR_Online_Mini_MultiMode)
			_name="MMM_"
			;;
		ACL4SSR_Online_Full)
			_name="Full_"
			;;
		ACL4SSR_Online_Full_NoAuto)
			_name="FNA_"
			;;
		ACL4SSR_Online_Full_AdblockPlus)
			_name="FAP_"
			;;
		ACL4SSR_Online_Full_Netflix)
			_name="FNX_"
			;;
		ACL4SSR_Online_Full_Google)
			_name="FGG_"
			;;
		ACL4SSR_Online_Full_MultiMode)
			_name="FMM_"
			;;
		ACL4SSR_Online_Mini_MultiCountry)
			_name="BoJi_"
			;;
		esac
		subscription_type="4"
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=ruleconfig%2F${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	else
		acl4ssrsel=$(get merlinclash_acl4ssrsel_cus)
		_name="CUS_"
		subscription_type="6"
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=customconfig%2F${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	fi
	if [ "$URLflag" == "1" ]; then
		_name="MY_"
		urlinilink=$(dbus get merlinclash_uploadiniurl)
		urlinilink=$(decode_url_link $urlinilink)
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=${urlinilink}&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
		dbus set merlinclash_customrule_cbox="0"
		subscription_type="7"
		customrule=$(dbus get merlinclash_customrule_cbox)
	fi
	if [ "$customrule" == "0" ] && [ "$URLflag" == "0" ]; then
		echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acl4ssrsel)" >> $LOG_FILE
	elif [ "$URLflag" == "1" ]; then
		echo_date "订阅规则是：远程订阅" >> $LOG_FILE
	else
		echo_date "订阅规则是：$acl4ssrsel" >> $LOG_FILE
	fi
	echo_date "subconverter进程：$SUBCONVERTER_PID" >> $LOG_FILE
	echo_date "即将开始转换，需要一定时间，请等候处理" >> $LOG_FILE
	sleep 3s
	append_boji_core_filter || failed_warning_clash
	echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $LOG_FILE
	if [ -n "$upname_tmp" ]; then
		upname="$_name$upname_tmp.yaml"
	else
		upname="$_name$newname.yaml"
	fi
	#wget下载文件
	#wget --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
	UA='Mozilla/5.0 (Windows NT 6.2; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/32.0.1667.0 Safari/537.36'
	echo_date "使用常规网络下载..." >> $LOG_FILE
	curl -4sSk --user-agent "$UA" --connect-timeout 30 "$links" > /tmp/upload/$upname
	curl_status=$?
	if [ "$curl_status" != "0" ]; then
		echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $LOG_FILE
		rm -f /tmp/upload/$upname
		wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		curl_status=$?
	fi
	echo_date "配置文件下载完成" >>$LOG_FILE
	#虽然为0但是还是要检测下是否下载到正确的内容
	if [ "$curl_status" == "0" ];then
		#下载为空...
		if [ -z "$(cat /tmp/upload/$upname)" ]; then
			echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $LOG_FILE
			rm /tmp/upload/$upname
			wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36"--no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		fi	
		echo_date "检查文件完整性" >> $LOG_FILE
		if [ -z "$(cat /tmp/upload/$upname)" ];then 
			echo_date "获取clash配置文件失败！" >> $LOG_FILE
			failed_warning_clash
		else
			echo_date "检查下载是否正确" >> $LOG_FILE
			local blank=$(grep -E '^(HTTP/[0-9.]+ 30[1278]|Redirecting|<.*Redirecting)' /tmp/upload/$upname)
			local blank2=$(grep -F "The following link doesn't contain any valid node info" /tmp/upload/$upname)
			local blakflg="0"				
			if [ "$blakflg" == "0" ] && [ -n "$blank" ]; then
				echo_date "订阅链接可能有跳转，尝试更换wget进行下载..." >> $LOG_FILE
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			if [ "$blakflg" == "0" ] && [ -n "$blank2" ]; then
				echo_date "curl下载出错，尝试更换wget进行下载..." >> $LOG_FILE
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			#下载为空...
			if [ -z "$(cat /tmp/upload/$upname)" ]; then
				echo_date "下载内容为空..."
				failed_warning_clash
			fi
			echo_date "已获取clash配置文件" >> $LOG_FILE
			echo_date "yaml文件合法性检查" >> $LOG_FILE	
			check_yamlfile
			if [ $? == "1" ]; then
			#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
				echo_date "执行yaml文件处理工作" >> $LOG_FILE
				sh /jffs/softcenter/scripts/clash_yaml_sub.sh #>/dev/null 2>&1 &
				#20200803写入字典
				write_dictionary
				echo_date "订阅完成" >> $LOG_FILE
			else
				echo_date "yaml文件格式不合法" >> $LOG_FILE
				failed_warning_clash
			fi
		fi
	else
		echo_date "下载超时" >> $LOG_FILE
		failed_warning_clash
	fi
}

start_dc_online_update_hnd(){
	clashtarget=$(get merlinclash_dc_clashtarget)
	acl4ssrsel=$(get merlinclash_dc_acl4ssrsel)
	emoji=$(get merlinclash_dc_subconverter_emoji)
	udp=$(get merlinclash_dc_subconverter_udp)
	appendtype=$(get merlinclash_dc_subconverter_append_type)
	sort=$(get merlinclash_dc_subconverter_sort)
	fdn=$(get merlinclash_dc_subconverter_fdn)
	scv=$(get merlinclash_dc_subconverter_scv)
	tfo=$(get merlinclash_dc_subconverter_tfo)
	include=$(get merlinclash_dc_subconverter_include)
	exclude=$(get merlinclash_dc_subconverter_exclude)
	DCURLflag=$(dbus get merlinclash_dc_customurl_cbox)
	customrule="0"
	updateflag="start_online_update"
	subscription_type="4"
	if [ "$emoji" == "1" ]; then
		emoji="true"
	else
		emoji="false"
	fi
	if [ "$udp" == "1" ]; then
		udp="true"
	else
		udp="false"
	fi
	if [ "$appendtype" == "1" ]; then
		appendtype="true"
	else
		appendtype="false"
	fi
	if [ "$sort" == "1" ]; then
		sort="true"
	else
		sort="false"
	fi
	if [ "$fdn" == "1" ]; then
		fdn="true"
	else
		fdn="false"
	fi
	if [ "$scv" == "1" ]; then
		scv="true"
	else
		scv="false"
	fi
	if [ "$tfo" == "1" ]; then
		tfo="true"
	else
		tfo="false"
	fi
	#20200807处理%0A替换成%7C，换行替换成|
	#links=$(decode_url_link $merlinclash_dc_links3)
	dclink3=$(get merlinclash_dc_links3)
	links=$(decode_url_link $dclink3)
	merlinc_link=$(echo $links | sed 's/%0A/%7C/g')
	echo_date "订阅地址已载入（日志已隐藏）" >> $LOG_FILE
		upname_tmp=$(get merlinclash_dc_uploadrename4)
		#echo_date "订阅文件重命名为：$upname_tmp" >> $LOG_FILE
		time=$(date "+%Y%m%d-%H%M%S")
		newname=$(echo $time | awk -F'-' '{print $2}')
		if [ "$DCURLflag" == "0" ]; then
			echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acl4ssrsel)"
			echo_date "subconverter进程：$SUBCONVERTER_PID" >> $LOG_FILE
			echo_date "即将开始转换，需要一定时间，请等候处理" >> $LOG_FILE
			sleep 3s
			case $acl4ssrsel in
			ZHANG)
				_name="MCC_"
				;;
			ZHANG_NoAuto)
				_name="MNA_"
				;;
			ZHANG_Media)
				_name="MM_"
				;;	
			ZHANG_Media_NoAuto)
				_name="MMN_"
				;;	
			ZHANG_Media_Area_UrlTest)
				_name="MAU_"
				;;	
			ZHANG_Media_Area_FallBack)
				_name="MAF_"
				;;
			ACL4SSR_Online)
				_name="OL_"
				;;
			ACL4SSR_Online_AdblockPlus)
				_name="AP_"
				;;
			ACL4SSR_Online_NoAuto)
				_name="NA_"
				;;
			ACL4SSR_Online_NoReject)
				_name="NR_"
				;;
			ACL4SSR_Online_Mini)
				_name="Mini_"
				;;
			ACL4SSR_Online_Mini_AdblockPlus)
				_name="MAP_"
				;;
			ACL4SSR_Online_Mini_NoAuto)
				_name="MNA_"
				;;
			ACL4SSR_Online_Mini_Fallback)
				_name="MF_"
				;;
			ACL4SSR_Online_Mini_MultiMode)
				_name="MMM_"
				;;
			ACL4SSR_Online_Full)
				_name="Full_"
				;;
			ACL4SSR_Online_Full_NoAuto)
				_name="FNA_"
				;;
			ACL4SSR_Online_Full_AdblockPlus)
				_name="FAP_"
				;;
			ACL4SSR_Online_Full_Netflix)
				_name="FNX_"
				;;
			ACL4SSR_Online_Full_Google)
				_name="FGG_"
				;;
			ACL4SSR_Online_Full_MultiMode)
				_name="FMM_"
				;;
			ACL4SSR_Online_Mini_MultiCountry)
				_name="BoJi_"
				;;
			esac
			links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=ruleconfig%2F${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo"
		else
			echo_date "订阅规则类型是：远程订阅"
			echo_date "subconverter进程：$SUBCONVERTER_PID" >> $LOG_FILE
			echo_date "即将开始转换，需要一定时间，请等候处理" >> $LOG_FILE
			sleep 3s
			_name="MY_"
			urlinilink=$(dbus get merlinclash_dc_uploadiniurl)
			urlinilink=$(decode_url_link $urlinilink)
			echo_date "远程配置的地址是：$urlinilink" >> $LOG_FILE
			links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=${urlinilink}&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo"
			dbus set merlinclash_customrule_cbox="0"
			subscription_type="7"
			customrule="0"
		fi
		append_boji_core_filter || failed_warning_clash
		echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $LOG_FILE
		if [ -n "$upname_tmp" ]; then
			upname="$_name$upname_tmp.yaml"
		else
			upname="$_name$newname.yaml"
		fi
			#wget下载文件
			#wget --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
			UA='Mozilla/5.0 (Windows NT 6.2; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/32.0.1667.0 Safari/537.36'
			echo_date "使用常规网络下载..." >> $LOG_FILE
			curl -4k --tlsv1 --user-agent "$UA" --connect-timeout 30 "$links" > /tmp/upload/$upname
			curl_status=$?
			if [ "$curl_status" != "0" ]; then
				echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $LOG_FILE
				rm -f /tmp/upload/$upname
				wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
				curl_status=$?
			fi
			echo_date "配置文件下载完成" >>$LOG_FILE
			if [ "$curl_status" == "0" ];then
				#下载为空...
				if [ -z "$(cat /tmp/upload/$upname)" ]; then
					echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $LOG_FILE
					rm /tmp/upload/$upname
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
				fi
				echo_date "检查文件完整性" >> $LOG_FILE
				if [ -z "$(cat /tmp/upload/$upname)" ];then 
					echo_date "获取clash配置文件失败！" >> $LOG_FILE
					failed_warning_clash
				else
					echo_date "检查下载是否正确" >> $LOG_FILE
					local blank=$(grep -E '^(HTTP/[0-9.]+ 30[1278]|Redirecting|<.*Redirecting)' /tmp/upload/$upname)
					local blank2=$(grep -F "The following link doesn't contain any valid node info" /tmp/upload/$upname)
					local blakflg="0"				
					if [ "$blakflg" == "0" ] && [ -n "$blank" ]; then
						echo_date "订阅链接可能有跳转，尝试更换wget进行下载..." >> $LOG_FILE
						rm /tmp/upload/$upname
						if [ -n $(echo $links | grep -E "^https") ]; then
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
						else
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
						fi
						blakflg="1"
					fi
					if [ "$blakflg" == "0" ] && [ -n "$blank2" ]; then
						echo_date "curl下载出错，尝试更换wget进行下载..." >> $LOG_FILE
						rm /tmp/upload/$upname
						if [ -n $(echo $links | grep -E "^https") ]; then
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
						else
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
						fi
						blakflg="1"
					fi
					#下载为空...
					if [ -z "$(cat /tmp/upload/$upname)" ]; then
						echo_date "下载内容为空..." >> $LOG_FILE
						failed_warning_clash
					fi
					echo_date "已获取clash配置文件" >> $LOG_FILE
					echo_date "yaml文件合法性检查" >> $LOG_FILE	
					check_yamlfile
					if [ $? == "1" ]; then
					#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
						echo_date "执行yaml文件处理工作" >> $LOG_FILE
						sh /jffs/softcenter/scripts/clash_yaml_sub.sh #>/dev/null 2>&1 &
						#20200803写入字典
						write_dictionary
						echo_date "订阅完成" >> $LOG_FILE
					else
						echo_date "yaml文件格式不合法" >> $LOG_FILE
						failed_warning_clash
					fi
				fi
			else
				echo_date "下载超时" >> $LOG_FILE
				failed_warning_clash
			fi
	#fi
}

start_regular_update_hnd(){
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo      $xudp
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13} ${14}    ${16}
	emoji=$6
	echo_date "emoji:$emoji" >> $Regularlog

	udp=$7
	echo_date "udp:$udp" >> $Regularlog

    xudp=${16}
	echo_date "xudp:$xudp" >> $Regularlog

	appendtype=$8
	echo_date "节点显示类型:$appendtype" >> $Regularlog

	sort=$9
	echo_date "节点排序:$sort" >> $Regularlog

	fdn=${10}
	echo_date "过滤非法节点:$fdn" >> $Regularlog
	
	scv=${13}
	echo_date "跳过证书验证:$scv" >> $Regularlog

	tfo=${14}
	echo_date "TCP FAST OPEN:$tfo" >> $Regularlog

	include=${11}
	echo_date "包含节点:$include" >> $Regularlog

	exclude=${12}
	echo_date "排除节点:$exclude" >> $Regularlog

	customrule=${15}
	echo_date "自定订阅标记:$customrule" >> $Regularlog

	updateflag="start_regular_update"
	merlinc_link=""
	upname=""
	urlinilink=""
	subscription_type=$2 #值可能为4、6、7
	if [ "$subscription_type" == "7" ]; then
		urlinilink="${17}"
	fi
	merlinc_link=$3	
	upname_tmp=$1
	acltype_tmp=$5
	clashtarget=$4
	dbus set merlinclash_clashtarget=$clashtarget
	echo_date "clashtarget: $clashtarget" >> $Regularlog
	echo_date "订阅地址已载入（日志已隐藏）" >> $Regularlog
	echo_date "订阅地址已载入（日志已隐藏）" >> $LOG_FILE
	echo_date "【配置名是：$upname_tmp】" >> $Regularlog
	if [ "$subscription_type" == "4" ]; then
		case $acltype_tmp in
		ZHANG)
			_name="MCC_"
			;;
		ZHANG_NoAuto)
			_name="MNA_"
			;;
		ZHANG_Media)
			_name="MM_"
			;;	
		ZHANG_Media_NoAuto)
			_name="MMN_"
			;;	
		ZHANG_Media_Area_UrlTest)
			_name="MAU_"
			;;	
		ZHANG_Media_Area_FallBack)
			_name="MAF_"
			;;
		ACL4SSR_Online)
			_name="OL_"
			;;
		ACL4SSR_Online_AdblockPlus)
			_name="AP_"
			;;
		ACL4SSR_Online_NoAuto)
			_name="NA_"
			;;
		ACL4SSR_Online_NoReject)
			_name="NR_"
			;;
		ACL4SSR_Online_Mini)
			_name="Mini_"
			;;
		ACL4SSR_Online_Mini_AdblockPlus)
			_name="MAP_"
			;;
		ACL4SSR_Online_Mini_NoAuto)
			_name="MNA_"
			;;
		ACL4SSR_Online_Mini_Fallback)
			_name="MF_"
			;;
		ACL4SSR_Online_Mini_MultiMode)
			_name="MMM_"
			;;
		ACL4SSR_Online_Full)
			_name="Full_"
			;;
		ACL4SSR_Online_Full_NoAuto)
			_name="FNA_"
			;;
		ACL4SSR_Online_Full_AdblockPlus)
			_name="FAP_"
			;;
		ACL4SSR_Online_Full_Netflix)
			_name="FNX_"
			;;
		ACL4SSR_Online_Full_Google)
			_name="FGG_"
			;;
		ACL4SSR_Online_Full_MultiMode)
			_name="FMM_"
			;;
		ACL4SSR_Online_Mini_MultiCountry)
			_name="BoJi_"
			;;
		esac
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=ruleconfig%2F${acltype_tmp}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	elif [ "$subscription_type" == "6" ]; then
		_name="CUS_"
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=customconfig%2F${acltype_tmp}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	else
		_name="MY_"
		links="http://${subconverter_local_addr}:25500/sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=${urlinilink}&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
		dbus set merlinclash_customrule_cbox="0"
		subscription_type="7"
		customrule=$(dbus get merlinclash_customrule_cbox)
	fi
	if [ "$subscription_type" == "4" ]; then
		echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acltype_tmp)" >> $Regularlog
		echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acltype_tmp)" >> $LOG_FILE
	elif [ "$subscription_type" == "6" ]; then
		echo_date "订阅规则是：$acltype_tmp" >> $Regularlog
		echo_date "订阅规则是：$acltype_tmp" >> $LOG_FILE
	else
		echo_date "订阅规则是：远程订阅" >> $Regularlog
		echo_date "订阅规则是：远程订阅" >> $LOG_FILE
	fi
	echo_date "subconverter进程：$SUBCONVERTER_PID" >> $Regularlog
	echo_date "即将开始转换，需要一定时间，请等候处理" >> $Regularlog
	sleep 3s	
	append_boji_core_filter || failed_warning_clash
	echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $Regularlog
	echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $LOG_FILE
	upname="${_name}${upname_tmp}.yaml"
		
	#wget下载文件
	#wget --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
	UA='Mozilla/5.0 (Windows NT 6.2; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/32.0.1667.0 Safari/537.36'
	echo_date "使用常规网络下载..." >> $Regularlog
	curl -4k --tlsv1 --user-agent "$UA" --connect-timeout 30 "$links" > /tmp/upload/$upname
	curl_status=$?
	if [ "$curl_status" != "0" ]; then
		echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $Regularlog
		rm -f /tmp/upload/$upname
		wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		curl_status=$?
	fi
	echo_date "配置文件下载完成" >>$Regularlog
	if [ "$curl_status" == "0" ];then
		#下载为空...
		if [ -z "$(cat /tmp/upload/$upname)" ]; then
			echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $Regularlog
			echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $LOG_FILE
			rm /tmp/upload/$upname
			wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		fi
		echo_date "检查文件完整性" >> $Regularlog
		if [ -z "$(cat /tmp/upload/$upname)" ];then 
			echo_date "获取clash配置文件失败！" >> $Regularlog
			failed_warning_clash
		else
			echo_date "检查下载是否正确" >> $Regularlog
			local blank=$(grep -E '^(HTTP/[0-9.]+ 30[1278]|Redirecting|<.*Redirecting)' /tmp/upload/$upname)
			local blank2=$(grep -F "The following link doesn't contain any valid node info" /tmp/upload/$upname)
			local blakflg="0"				
			if [ "$blakflg" == "0" ] && [ -n "$blank" ]; then
				echo_date "订阅链接可能有跳转，尝试更换wget进行下载..." >> $Regularlog
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			if [ "$blakflg" == "0" ] && [ -n "$blank2" ]; then
				echo_date "curl下载出错，尝试更换wget进行下载..." >> $Regularlog
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			#下载为空...
			if [ -z "$(cat /tmp/upload/$upname)" ]; then
				echo_date "下载内容为空..." >> $Regularlog
				failed_warning_clash
			fi
			echo_date "已获取clash配置文件" >> $Regularlog
			echo_date "已获取clash配置文件" >> $LOG_FILE
			echo_date "yaml文件合法性检查" >> $Regularlog
			check_yamlfile
			if [ $? == "1" ]; then
			#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
				echo_date "执行yaml文件处理工作" >> $Regularlog
				sh /jffs/softcenter/scripts/clash_yaml_sub.sh #>/dev/null 2>&1 &
				#20200803写入字典
				#write_dictionary
				echo_date "订阅完成" >> $Regularlog
				echo_date "订阅完成" >> $LOG_FILE
			else
				echo_date "yaml文件格式不合法" >> $Regularlog
				echo_date "yaml文件格式不合法" >> $LOG_FILE
				failed_warning_clash
			fi
		fi
	else
		echo_date "下载超时" >> $Regularlog
		echo_date "下载超时" >> $LOG_FILE
		failed_warning_clash
	fi
}
start_online_update_384(){
	clashtarget=$(get merlinclash_clashtarget)
	acl4ssrsel=$(get merlinclash_acl4ssrsel)
	emoji=$(get merlinclash_subconverter_emoji)
	udp=$(get merlinclash_subconverter_udp)
	xudp=$(get merlinclash_subconverter_xudp)
	appendtype=$(get merlinclash_subconverter_append_type)
	sort=$(get merlinclash_subconverter_sort)
	fdn=$(get merlinclash_subconverter_fdn)
	scv=$(get merlinclash_subconverter_scv)
	tfo=$(get merlinclash_subconverter_tfo)
	include=$(get merlinclash_subconverter_include)
	exclude=$(get merlinclash_subconverter_exclude)
	subcsel=$(get merlinclash_subconverter_addr_sel)
	if [ "$subcsel" == "custom" ]; then
		addr=$(get merlinclash_subconverter_addr_cus)
	else
		addr=$(get merlinclash_subconverter_addr)
	fi
	updateflag="start_online_update"
	subscription_type="5"
	if [ "$emoji" == "1" ]; then
		emoji="true"
	else
		emoji="false"
	fi
	if [ "$udp" == "1" ]; then
		udp="true"
	else
		udp="false"
	fi
	if [ "$xudp" == "1" ]; then
		xudp="true"
	else
		xudp="false"
	fi
	if [ "$appendtype" == "1" ]; then
		appendtype="true"
	else
		appendtype="false"
	fi
	if [ "$sort" == "1" ]; then
		sort="true"
	else
		sort="false"
	fi
	if [ "$fdn" == "1" ]; then
		fdn="true"
	else
		fdn="false"
	fi
	if [ "$scv" == "1" ]; then
		scv="true"
	else
		scv="false"
	fi
	if [ "$tfo" == "1" ]; then
		tfo="true"
	else
		tfo="false"
	fi
	#20200807处理%0A替换成%7C，换行替换成|
	links3=$(get merlinclash_links3)
	links=$(decode_url_link $links3)
	merlinc_link=$(echo $links | sed 's/%0A/%7C/g')
	echo_date "订阅地址已载入（日志已隐藏）" >> $LOG_FILE
		upname_tmp=$(get merlinclash_uploadrename4)
		time=$(date "+%Y%m%d-%H%M%S")
		newname=$(echo $time | awk -F'-' '{print $2}')
		echo_date "配置名是：$upname_tmp" >> $LOG_FILE
		if [ "$URLflag" == "0" ]; then
			echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acl4ssrsel)" >> $LOG_FILE
			echo_date "订阅后端是：$(get_subcsel_name $subcsel)" >> $LOG_FILE
			echo_date "订阅后端地址是：$addr" >> $LOG_FILE
			echo_date "即将开始转换，需要一定时间，请等候处理" >> $LOG_FILE
			sleep 3s
			acl_flag="ACL4SSR"
			case $acl4ssrsel in
			ZHANG)
				_name="MCC_"
				acl_flag="ZHANG"
				;;
			ZHANG_NoAuto)
				_name="MNA_"
				acl_flag="ZHANG"
				;;
			ZHANG_Media)
				_name="MM_"
				acl_flag="ZHANG"
				;;	
			ZHANG_Media_NoAuto)
				_name="MMN_"
				acl_flag="ZHANG"
				;;	
			ZHANG_Media_Area_UrlTest)
				_name="MAU_"
				acl_flag="ZHANG"
				;;	
			ZHANG_Media_Area_FallBack)
				_name="MAF_"
				acl_flag="ZHANG"
				;;
			ACL4SSR_Online)
				_name="OL_"
				;;
			ACL4SSR_Online_AdblockPlus)
				_name="AP_"
				;;
			ACL4SSR_Online_NoAuto)
				_name="NA_"
				;;
			ACL4SSR_Online_NoReject)
				_name="NR_"
				;;
			ACL4SSR_Online_Mini)
				_name="Mini_"
				;;
			ACL4SSR_Online_Mini_AdblockPlus)
				_name="MAP_"
				;;
			ACL4SSR_Online_Mini_NoAuto)
				_name="MNA_"
				;;
			ACL4SSR_Online_Mini_Fallback)
				_name="MF_"
				;;
			ACL4SSR_Online_Mini_MultiMode)
				_name="MMM_"
				;;
			ACL4SSR_Online_Full)
				_name="Full_"
				;;
			ACL4SSR_Online_Full_NoAuto)
				_name="FNA_"
				;;
			ACL4SSR_Online_Full_AdblockPlus)
				_name="FAP_"
				;;
			ACL4SSR_Online_Full_Netflix)
				_name="FNX_"
				;;
			ACL4SSR_Online_Full_Google)
				_name="FGG_"
				;;
			ACL4SSR_Online_Full_MultiMode)
				_name="FMM_"
				;;
			ACL4SSR_Online_Mini_MultiCountry)
				_name="BoJi_"
				;;
			esac
			mcc=$(get merlinclash_cdn_cbox)
			if [ "$acl_flag" == "ACL4SSR" ] && [ "$mcc" == "0" ]; then
				links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontent.com%2FACL4SSR%2FACL4SSR%2Fmaster%2FClash%2Fconfig%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
			elif [ "$acl_flag" == "ZHANG" ] && [ "$mcc" == "0" ]; then
				links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontent.com%2Fflyhigherpi%2Fmerlinclash_clash_related%2Fmaster%2FRule_config%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
			elif [ "$acl_flag" == "ACL4SSR" ] && [ "$mcc" == "1" ]; then
				links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontents.com%2FACL4SSR%2FACL4SSR%2Fmaster%2FClash%2Fconfig%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
			elif [ "$acl_flag" == "ZHANG" ] && [ "$mcc" == "1" ]; then
				links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontents.com%2Fflyhigherpi%2Fmerlinclash_clash_related%2Fmaster%2FRule_config%2FZHANG_CDN%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
			fi
		else
			_name="MY_"
			urlinilink=$(dbus get merlinclash_uploadiniurl)
			urlinilink=$(decode_url_link $urlinilink)
			links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=${urlinilink}&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
			subscription_type="8"
		fi	
		if [ -n "$upname_tmp" ]; then
			upname="$_name$upname_tmp.yaml"
		else
			upname="$_name$newname.yaml"
		fi
			#wget下载文件
			#wget --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
			echo_date "订阅地址：$(redact_subconverter_link "$links")" >> $LOG_FILE
			UA='Mozilla/5.0 (Windows NT 6.2; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/32.0.1667.0 Safari/537.36'
			echo_date "使用常规网络下载..." >> $LOG_FILE
			curl -4k --tlsv1 --user-agent "$UA" --connect-timeout 30 "$links" > /tmp/upload/$upname
			curl_status=$?
			if [ "$curl_status" != "0" ]; then
				echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $LOG_FILE
				rm -f /tmp/upload/$upname
				wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
				curl_status=$?
			fi
			echo_date "配置文件下载完成" >>$LOG_FILE
			if [ "$curl_status" == "0" ];then
				#下载为空...
				if [ -z "$(cat /tmp/upload/$upname)" ]; then
					echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $LOG_FILE
					rm /tmp/upload/$upname
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
				fi
				echo_date "检查文件完整性" >> $LOG_FILE
				if [ -z "$(cat /tmp/upload/$upname)" ];then 
					echo_date "获取clash配置文件失败！" >> $LOG_FILE
					failed_warning_clash
				else
					#虽然为0但是还是要检测下是否下载到正确的内容
					echo_date "检查下载是否正确" >> $LOG_FILE
					#订阅地址有跳转
					local blank=$(grep -E '^(HTTP/[0-9.]+ 30[1278]|Redirecting|<.*Redirecting)' /tmp/upload/$upname)
					local blank2=$(grep -F "The following link doesn't contain any valid node info" /tmp/upload/$upname)
					local blakflg="0"				
					if [ "$blakflg" == "0" ] && [ -n "$blank" ]; then
						echo_date "订阅链接可能有跳转，尝试更换wget进行下载..." >> $LOG_FILE
						rm /tmp/upload/$upname
						if [ -n $(echo $links | grep -E "^https") ]; then
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
						else
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
						fi
						blakflg="1"
					fi
					if [ "$blakflg" == "0" ] && [ -n "$blank2" ]; then
						echo_date "curl下载出错，尝试更换wget进行下载..." >> $LOG_FILE
						rm /tmp/upload/$upname
						if [ -n $(echo $links | grep -E "^https") ]; then
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
						else
							wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
						fi
						blakflg="1"
					fi
					#下载为空...
					if [ -z "$(cat /tmp/upload/$upname)" ]; then
						echo_date "下载内容为空..."  >> $LOG_FILE
						failed_warning_clash
					fi
					echo_date "已获取clash配置文件" >> $LOG_FILE
					echo_date "yaml文件合法性检查" >> $LOG_FILE	
					check_yamlfile
					if [ $? == "1" ]; then
					#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
						echo_date "执行yaml文件处理工作" >> $LOG_FILE
						sh /jffs/softcenter/scripts/clash_yaml_sub.sh #>/dev/null 2>&1 &
						#20200803写入字典
						write_dictionary
						echo_date "订阅完成" >> $LOG_FILE
					else
						echo_date "yaml文件格式不合法" >> $LOG_FILE
						failed_warning_clash
					fi
				fi
			else
				echo_date "下载超时" >> $LOG_FILE
				failed_warning_clash
			fi
	#fi
}

start_regular_update_384(){
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $addr $xudp
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13} ${14} ${15} ${16}
	emoji=$6
	echo_date "emoji:$emoji" >> $Regularlog

	udp=$7
	echo_date "udp:$udp" >> $Regularlog

	xudp=${16}
	echo_date "xudp:$xudp" >> $Regularlog

	appendtype=$8
	echo_date "节点显示类型:$appendtype" >> $Regularlog

	sort=$9
	echo_date "节点排序:$sort" >> $Regularlog

	fdn=${10}
	echo_date "过滤非法节点:$fdn" >> $Regularlog
	
	scv=${13}
	echo_date "跳过证书验证:$scv" >> $Regularlog

	tfo=${14}
	echo_date "TCP FAST OPEN:$tfo" >> $Regularlog

	include=${11}
	echo_date "包含节点:$include" >> $Regularlog

	exclude=${12}
	echo_date "排除节点:$exclude" >> $Regularlog

	addr=${15}
	echo_date "后端地址:$addr" >> $Regularlog
	
	updateflag="start_regular_update"
	merlinc_link=""
	upname=""
	urlinilink=""
	subscription_type=$2 #值可能为5、8
	if [ "$subscription_type" == "8" ]; then
		urlinilink="${17}"
	fi
	merlinc_link=$3	
	upname_tmp=$1
	acltype_tmp=$5
	clashtarget=$4
	dbus set merlinclash_clashtarget=$clashtarget
	echo_date "clashtarget: $clashtarget" >> $Regularlog
	echo_date "订阅地址已载入（日志已隐藏）" >> $Regularlog
	echo_date "订阅地址已载入（日志已隐藏）" >> $LOG_FILE
	echo_date "【配置名是：$upname_tmp】" >> $Regularlog
	echo_date "后端地址是：$addr" >> $Regularlog
	
	echo_date "即将开始转换，需要一定时间，请等候处理" >> $Regularlog
	sleep 3s
	acl_flag="ACL4SSR"
	if [ "$subscription_type" == "5" ]; then
		echo_date "订阅规则类型是：$(get_acl4ssrsel_name $acltype_tmp)" >> $Regularlog
		case $acltype_tmp in
		ZHANG)
			_name="MCC_"
			acl_flag="ZHANG"
			;;
		ZHANG_NoAuto)
			_name="MNA_"
			acl_flag="ZHANG"
			;;
		ZHANG_Media)
			_name="MM_"
			acl_flag="ZHANG"
			;;	
		ZHANG_Media_NoAuto)
			_name="MMN_"
			acl_flag="ZHANG"
			;;	
		ZHANG_Media_Area_UrlTest)
			_name="MAU_"
			acl_flag="ZHANG"
			;;	
		ZHANG_Media_Area_FallBack)
			_name="MAF_"
			acl_flag="ZHANG"
			;;
		ACL4SSR_Online)
			_name="OL_"
			;;
		ACL4SSR_Online_AdblockPlus)
			_name="AP_"
			;;
		ACL4SSR_Online_NoAuto)
			_name="NA_"
			;;
		ACL4SSR_Online_NoReject)
			_name="NR_"
			;;
		ACL4SSR_Online_Mini)
			_name="Mini_"
			;;
		ACL4SSR_Online_Mini_AdblockPlus)
			_name="MAP_"
			;;
		ACL4SSR_Online_Mini_NoAuto)
			_name="MNA_"
			;;
		ACL4SSR_Online_Mini_Fallback)
			_name="MF_"
			;;
		ACL4SSR_Online_Mini_MultiMode)
			_name="MMM_"
			;;
		ACL4SSR_Online_Full)
			_name="Full_"
			;;
		ACL4SSR_Online_Full_NoAuto)
			_name="FNA_"
			;;
		ACL4SSR_Online_Full_AdblockPlus)
			_name="FAP_"
			;;
		ACL4SSR_Online_Full_Netflix)
			_name="FNX_"
			;;
		ACL4SSR_Online_Full_Google)
			_name="FGG_"
			;;
		ACL4SSR_Online_Full_MultiMode)
			_name="FMM_"
			;;
		ACL4SSR_Online_Mini_MultiCountry)
			_name="BoJi_"
			;;
		esac
	fi
	mcc=$(get merlinclash_cdn_cbox)
	if [ "$acl_flag" == "ACL4SSR" ] && [ "$mcc" == "0" ]; then
		links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontent.com%2fACL4SSR%2fACL4SSR%2fmaster%2fClash%2Fconfig%2f${acltype_tmp}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	elif [ "$acl_flag" == "ZHANG" ] && [ "$mcc" == "0" ]; then
		links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontent.com%2fflyhigherpi%2fmerlinclash_clash_related%2fmaster%2fRule_config%2f${acltype_tmp}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	elif [ "$acl_flag" == "ACL4SSR" ] && [ "$mcc" == "1" ]; then
		links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontents.com%2FACL4SSR%2FACL4SSR%2Fmaster%2FClash%2Fconfig%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	elif [ "$acl_flag" == "ZHANG" ] && [ "$mcc" == "1" ]; then
		links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=https%3a%2f%2fraw.githubusercontents.com%2Fflyhigherpi%2Fmerlinclash_clash_related%2Fmaster%2FRule_config%2FZHANG_CDN%2f${acl4ssrsel}.ini&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	fi	
	if [ "$subscription_type" == "8" ]; then
		_name="MY_"
		links="${addr}sub?target=$clashtarget&new_name=true&url=$merlinc_link&insert=false&config=${urlinilink}&include=$include&exclude=$exclude&append_type=$appendtype&emoji=$emoji&udp=$udp&fdn=$fdn&sort=$sort&scv=$scv&tfo=$tfo&xudp=$xudp"
	fi
	upname="${_name}${upname_tmp}.yaml"
	echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $Regularlog
	echo_date "生成订阅链接：$(redact_subconverter_link "$links")" >> $LOG_FILE	
	#wget下载文件
	#wget --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
	UA='Mozilla/5.0 (Windows NT 6.2; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/32.0.1667.0 Safari/537.36'
	echo_date "使用常规网络下载..." >> $Regularlog
	curl -4k --tlsv1 --user-agent "$UA" --connect-timeout 30 "$links" > /tmp/upload/$upname
	curl_status=$?
	if [ "$curl_status" != "0" ]; then
		echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $Regularlog
		echo_date "curl下载失败（状态码：$curl_status），尝试更换wget进行下载..." >> $LOG_FILE
		rm -f /tmp/upload/$upname
		wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		curl_status=$?
	fi
	echo_date "配置文件下载完成" >>$Regularlog
	if [ "$curl_status" == "0" ];then
		#下载为空...
		if [ -z "$(cat /tmp/upload/$upname)" ]; then
			echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $Regularlog
			echo_date "使用curl下载成功，但是内容为空，尝试更换wget进行下载..."	>> $LOG_FILE
			rm /tmp/upload/$upname
			wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"
		fi
		echo_date "检查文件完整性" >> $Regularlog
		if [ -z "$(cat /tmp/upload/$upname)" ];then 
			echo_date "获取clash配置文件失败！" >> $Regularlog
			failed_warning_clash
		else
			#虽然为0但是还是要检测下是否下载到正确的内容
			echo_date "检查下载是否正确" >> $Regularlog
			#订阅地址有跳转
			local blank=$(grep -E '^(HTTP/[0-9.]+ 30[1278]|Redirecting|<.*Redirecting)' /tmp/upload/$upname)
			local blank2=$(grep -F "The following link doesn't contain any valid node info" /tmp/upload/$upname)
			local blakflg="0"				
			if [ "$blakflg" == "0" ] && [ -n "$blank" ]; then
				echo_date "订阅链接可能有跳转，尝试更换wget进行下载..." >> $Regularlog
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			if [ "$blakflg" == "0" ] && [ -n "$blank2" ]; then
				echo_date "curl下载出错，尝试更换wget进行下载..." >> $Regularlog
				rm /tmp/upload/$upname
				if [ -n $(echo $links | grep -E "^https") ]; then
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" --no-check-certificate -t3 -T30 -4 -O /tmp/upload/$upname "$links"						
				else
					wget --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/77.0.3865.90 Safari/537.36" -t3 -T30 -4 -O /tmp/upload/$upname "$links"	
				fi
				blakflg="1"
			fi
			#下载为空...
			if [ -z "$(cat /tmp/upload/$upname)" ]; then
				echo_date "下载内容为空..."  >> $Regularlog
				failed_warning_clash
			fi
			echo_date "已获取clash配置文件" >> $Regularlog
			echo_date "已获取clash配置文件" >> $LOG_FILE
			echo_date "yaml文件合法性检查" >> $Regularlog	
			check_yamlfile
			if [ $? == "1" ]; then
			#执行上传文件名.yaml处理工作，包括去注释，去空白行，去除dns以上头部，将标准头部文件复制一份到/tmp/ 跟tmp的标准头部文件合并，生成新的head.yaml，再将head.yaml复制到/jffs/softcenter/merlinclash/并命名为upload.yaml
				echo_date "执行yaml文件处理工作" >> $Regularlog
				sh /jffs/softcenter/scripts/clash_yaml_sub.sh #>/dev/null 2>&1 &
				#20200803写入字典
				#write_dictionary
				echo_date "订阅完成" >> $Regularlog
				echo_date "订阅完成" >> $LOG_FILE
			else
				echo_date "yaml文件格式不合法" >> $Regularlog
				echo_date "yaml文件格式不合法" >> $LOG_FILE
				failed_warning_clash
			fi
		fi
	else
		echo_date "下载超时" >> $Regularlog
		echo_date "下载超时" >> $LOG_FILE
		failed_warning_clash
	fi
}
write_dictionary(){
	if [ "$subscription_type" == "4" ]; then #HND_SC订阅 
		/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" "$clashtarget" "$acl4ssrsel" "$emoji" "$udp" "$appendtype" "$sort" "$fdn" "$include" "$exclude" "$scv" "$tfo" "none" "$xudp"
	elif [ "$subscription_type" == "5" ]; then #384_ACL订阅 
		/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" "$clashtarget" "$acl4ssrsel" "$emoji" "$udp" "$appendtype" "$sort" "$fdn" "$include" "$exclude" "$scv" "$tfo" "$addr" "$xudp"
	elif [ "$subscription_type" == "6" ]; then #HND_自定订阅 
		/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" "$clashtarget" "$acl4ssrsel" "$emoji" "$udp" "$appendtype" "$sort" "$fdn" "$include" "$exclude" "$scv" "$tfo" "none" "$xudp"
	elif [ "$subscription_type" == "7" ]; then #HND_远程订阅 
		echo_date "远程配置地址是：$urlinilink" >> $LOG_FILE
		/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" "$clashtarget" "none" "$emoji" "$udp" "$appendtype" "$sort" "$fdn" "$include" "$exclude" "$scv" "$tfo" "none" "$xudp" "$urlinilink"
	else # "8"=384_远程订阅 
		/bin/sh /jffs/softcenter/scripts/clash_dictionary.sh "$upname" "$subscription_type" "$merlinc_link" "$clashtarget" "none" "$emoji" "$udp" "$appendtype" "$sort" "$fdn" "$include" "$exclude" "$scv" "$tfo" "$addr" "$xudp" "$urlinilink"
	fi
}


check_yamlfile(){
	validate_boji_yaml || return 2
	/bin/sh /jffs/softcenter/scripts/clash_checkyaml.sh "/tmp/upload/$upname"
	yaml_check_status=$?
	[ "$yaml_check_status" = "1" ] || return "$yaml_check_status"
	validate_boji_core_compatibility || return 2
	return 1
}

validate_boji_core_compatibility(){
	case "$upname" in
	BoJi_*.yaml)
		boji_yaml="/tmp/upload/$upname"
		if ! protocol_counts=$(count_boji_incompatible_proxies "$boji_yaml"); then
			boji_log "波吉专用兼容性检查失败：协议扫描执行失败，已保留原配置。"
			return 1
		fi
		if ! printf '%s\n' "$protocol_counts" | grep -q '^[0-9][0-9]*:[0-9][0-9]*$'; then
			boji_log "波吉专用兼容性检查失败：协议扫描结果异常，已保留原配置。"
			return 1
		fi
		hysteria2_count=${protocol_counts%%:*}
		tuic_count=${protocol_counts#*:}
		if [ "$hysteria2_count" -ne 0 ] || [ "$tuic_count" -ne 0 ]; then
			boji_log "波吉专用兼容过滤校验失败：结果仍含Hysteria2 ${hysteria2_count}个、TUIC ${tuic_count}个。"
			boji_log "兼容过滤未按预期生效，已拒绝导入并保留原配置。"
			return 1
		fi
		stop_subconverter_before_core_preflight || return 1

		core_import_log="/tmp/upload/merlinclash_core_import_test_$$.log"
		: > "$core_import_log"
		chmod 600 "$core_import_log" 2>/dev/null
		if /jffs/softcenter/bin/clash -t \
			-d /jffs/softcenter/merlinclash \
			-f "$boji_yaml" >"$core_import_log" 2>&1; then
			rm -f "$core_import_log"
			boji_log "Mihomo v1.14.5导入前兼容性校验通过。"
		else
			core_import_error=$(sed -n 's/^MERLINCLASH_CORE_ERROR=//p' "$core_import_log" | head -n 1)
			core_diagnostic=$(sed -n 's/^MERLINCLASH_CORE_DIAGNOSTIC=//p' "$core_import_log" | head -n 1)
			[ -n "$core_import_error" ] || core_import_error="当前配置未通过Mihomo v1.14.5测试"
			boji_log "Mihomo v1.14.5导入前兼容性校验失败：${core_import_error}"
			case "$core_diagnostic" in
			/tmp/upload/merlinclash_core_test_failed_[0-9]*.log)
				boji_log "内核原始诊断保留在：${core_diagnostic}"
				;;
			esac
			boji_log "已拒绝导入并保留原配置；包装器诊断：${core_import_log}"
			return 1
		fi
		;;
	esac
	return 0
}

validate_boji_yaml(){
	case "$upname" in
	BoJi_*.yaml)
		boji_yaml="/tmp/upload/$upname"
		group_count=$(awk '
			/^proxy-groups:/ { in_groups=1; next }
			in_groups && /^[^[:space:]]/ { in_groups=0 }
			in_groups && /^  - name:/ { count++ }
			END { print count+0 }
		' "$boji_yaml")
		if [ "$group_count" != "3" ]; then
			group_names=$(awk '
				/^proxy-groups:/ { in_groups=1; next }
				in_groups && /^[^[:space:]]/ { in_groups=0 }
				in_groups && /^  - name:/ {
					line=$0
					sub(/^  - name:[[:space:]]*/, "", line)
					gsub(/^['\''"]|['\''"]$/, "", line)
					printf "%s%s", separator, line
					separator=" | "
				}
			' "$boji_yaml")
			echo_date "波吉专用转换结果校验失败：检测到${group_count}个自定义分组，应为3个自定义分组加Clash内置GLOBAL。" >> $LOG_FILE
			echo_date "实际自定义分组：${group_names}" >> $LOG_FILE
			echo_date "SubConverter运行诊断保留在：/tmp/upload/subconverter_runtime.log" >> $LOG_FILE
			echo_date "已拒绝导入该配置，避免旧版13分组配置覆盖当前配置。" >> $LOG_FILE
			return 1
		fi
		for required_group in "🚀节点选择" "♻️自动选择" "🔯故障转移"; do
			if ! grep -Fq "name: ${required_group}" "$boji_yaml"; then
				echo_date "波吉专用转换结果缺少分组：${required_group}" >> $LOG_FILE
				return 1
			fi
		done
		if grep -qE 'name: (🎥 NETFLIX|⛔️ 广告拦截|🌍 国外媒体|🍎 苹果服务)' "$boji_yaml"; then
			echo_date "波吉专用转换结果仍含旧版多分组，已拒绝导入。" >> $LOG_FILE
			return 1
		fi
		proxy_count=$(awk '
			/^proxies:/ { in_proxies=1; next }
			in_proxies && /^[^[:space:]]/ { in_proxies=0 }
			in_proxies && /^  - / { count++ }
			END { print count+0 }
		' "$boji_yaml")
		count_group_members(){
			awk -v wanted="$1" '
				/^proxy-groups:/ { in_groups=1; next }
				in_groups && /^[^[:space:]]/ { in_groups=0; in_members=0 }
				in_groups && /^  - name:/ {
					current=$0
					sub(/^  - name:[[:space:]]*/, "", current)
					gsub(/^['\''"]|['\''"]$/, "", current)
					in_members=0
					next
				}
				in_groups && current==wanted && /^    proxies:/ { in_members=1; next }
				in_members && /^      - / { count++; next }
				in_members && !/^      - / && !/^[[:space:]]*$/ { in_members=0 }
				END { print count+0 }
			' "$boji_yaml"
		}
		auto_members=$(count_group_members "♻️自动选择")
		select_members=$(count_group_members "🚀节点选择")
		fallback_members=$(count_group_members "🔯故障转移")
		expected_select_members=$((proxy_count + 1))
		if [ "$proxy_count" -le 0 ] || [ "$auto_members" != "$proxy_count" ] || [ "$select_members" != "$expected_select_members" ] || [ "$fallback_members" != "$proxy_count" ]; then
			echo_date "波吉专用节点覆盖校验失败：节点${proxy_count}，自动选择${auto_members}，节点选择${select_members}，故障转移${fallback_members}。" >> $LOG_FILE
			return 1
		fi
		if [ "$(grep -Fc 'url: https://www.apple.com/library/test/success.html' "$boji_yaml")" -lt 2 ]; then
			echo_date "波吉专用测速地址校验失败：自动选择和故障转移未完整使用Apple HTTPS测速地址。" >> $LOG_FILE
			return 1
		fi
		echo_date "波吉专用转换结果校验通过：3个自定义分组 + Clash内置GLOBAL；${proxy_count}个节点已完整进入自动选择、节点选择和故障转移。" >> $LOG_FILE
		;;
	esac
	return 0
}

validate_boji_template_file(){
	template_file=$1
	[ -f "$template_file" ] || return 1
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
	[ "$template_groups" = "3" ] && [ "$template_rules" = "165" ] && grep -q 'https://www.apple.com/library/test/success.html' "$template_file" && grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.1\.1\.1/32,no-resolve$' "$template_file" && grep -q '^ruleset=🚀节点选择,\[\]IP-CIDR,1\.0\.0\.1/32,no-resolve$' "$template_file" && grep -q '^ruleset=♻️自动选择,snippets/boji_rules/GlobalMedia\.list$' "$template_file" && grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIPrimary\.list$' "$template_file" && grep -q '^ruleset=DIRECT,snippets/boji_rules/ChinaAI\.list$' "$template_file" && grep -q '^ruleset=🚀节点选择,snippets/boji_rules/GlobalAIRegional\.list$' "$template_file" && grep -q '^ruleset=🚀节点选择,\[\]FINAL$' "$template_file" && ! grep -q '^ruleset=GLOBAL,\[\]FINAL$' "$template_file"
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

ensure_boji_template(){
	BOJI_RULE_TARGET=/jffs/softcenter/merlinclash/subconverter/ruleconfig/ACL4SSR_Online_Mini_MultiCountry.ini
	BOJI_RULE_BACKUP=/jffs/softcenter/merlinclash/conf/ACL4SSR_Online_Mini_MultiCountry_BoJi.ini
	if validate_boji_template_file "$BOJI_RULE_TARGET" && validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_DIR"; then
		return 0
	fi
	echo_date "检测到波吉专用模板或压缩规则被覆盖，正在从本地保护副本恢复。" >> $LOG_FILE
	if ! validate_boji_template_file "$BOJI_RULE_BACKUP" || ! validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_BACKUP_DIR"; then
		echo_date "波吉专用保护副本无效，拒绝启动SubConverter。" >> $LOG_FILE
		return 1
	fi
	mkdir -p "$BOJI_COMPACT_RULE_DIR" || return 1
	cp -f "$BOJI_RULE_BACKUP" "$BOJI_RULE_TARGET" || return 1
	cp -f "$BOJI_COMPACT_RULE_BACKUP_DIR"/*.list "$BOJI_COMPACT_RULE_DIR"/ || return 1
	if ! validate_boji_template_file "$BOJI_RULE_TARGET" || ! validate_boji_compact_rule_dir "$BOJI_COMPACT_RULE_DIR"; then
		echo_date "波吉专用模板自愈失败，拒绝启动SubConverter。" >> $LOG_FILE
		return 1
	fi
	echo_date "波吉专用模板已从本地保护副本恢复。" >> $LOG_FILE
	return 0
}

start_subconverter(){
	ensure_boji_template || return 1
	SUBCONVERTER_LOG=/tmp/upload/subconverter_runtime.log
	: > "$SUBCONVERTER_LOG"
	chmod 600 "$SUBCONVERTER_LOG" 2>/dev/null
	old_sc_process=$(pidof subconverter)
	if [ -n "$old_sc_process" ]; then
		echo_date "关闭残留subconverter进程：$old_sc_process" >> $LOG_FILE
		killall subconverter >/dev/null 2>&1
		sleep 1s
	fi
	(
		exec 9>&-
		cd /jffs/softcenter/merlinclash/subconverter || exit 1
		exec ./subconverter
	) >"$SUBCONVERTER_LOG" 2>&1 &
	SUBCONVERTER_PID=$!
	sleep 1s
	if ! kill -0 "$SUBCONVERTER_PID" >/dev/null 2>&1; then
		wait "$SUBCONVERTER_PID" >/dev/null 2>&1
		echo_date "SubConverter启动失败，未检测到新进程。" >> $LOG_FILE
		return 1
	fi
	echo_date "SubConverter已从固定目录启动，进程：$SUBCONVERTER_PID；诊断日志：$SUBCONVERTER_LOG" >> $LOG_FILE
	return 0
}

stop_subconverter_before_core_preflight(){
	if [ -z "$SUBCONVERTER_PID" ]; then
		boji_log "SubConverter进程标识缺失，为避免与Mihomo预检形成内存峰值，已拒绝导入并保留原配置。"
		return 1
	fi

	if kill -0 "$SUBCONVERTER_PID" >/dev/null 2>&1; then
		boji_log "配置生成完成，正在关闭SubConverter并释放内存。"
		kill "$SUBCONVERTER_PID" >/dev/null 2>&1
		sleep 1
	fi
	if kill -0 "$SUBCONVERTER_PID" >/dev/null 2>&1; then
		kill -9 "$SUBCONVERTER_PID" >/dev/null 2>&1
		sleep 1
	fi
	wait "$SUBCONVERTER_PID" >/dev/null 2>&1
	if kill -0 "$SUBCONVERTER_PID" >/dev/null 2>&1; then
		boji_log "SubConverter未能退出，为避免内存峰值，已拒绝导入并保留原配置。"
		return 1
	fi
	SUBCONVERTER_PID=""
	boji_log "SubConverter已退出并释放内存，开始Mihomo v1.14.5导入前兼容性校验。"
	return 0
}

failed_warning_clash(){
	echo_date "本地获取文件失败！！！" >> $LOG_FILE
	sc_process=$(pidof subconverter)
	if [ -n "$sc_process" ]; then
		echo_date 关闭subconverter进程... >> $LOG_FILE
		killall subconverter >/dev/null 2>&1
	fi
	echo_date "===================================================================" >> $LOG_FILE
	echo BBABBBBC >> $LOG_FILE
	exit 1
}

set_lock(){
	exec 9>"$LOCK_FILE" || {
		echo_date "无法创建订阅进程锁，已停止本次转换。" >> "$LOG_FILE"
		return 1
	}
	if ! flock -n 9; then
		echo_date "订阅脚本已经在运行，请稍候再试！" >> $LOG_FILE	
		return 1
	fi
	LOCK_HELD=1
	trap 'unset_lock' 0
	trap 'unset_lock; exit 1' 1 2 15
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
rm -f /tmp/upload/merlinclash_core_import_test_*.log
rm -f /tmp/upload/merlinclash_core_test_failed_*.log

case $2 in
16)
	if [ "$mcflag" == "HND" ]; then
		echo "" > $LOG_FILE
		http_response "$1"
		echo_date "subconverter转换处理" >> $LOG_FILE
		#20200802启动subconverter进程
		start_subconverter || failed_warning_clash
		start_online_update_hnd >> $LOG_FILE
		sc_process=$(pidof subconverter)
		if [ -n "$sc_process" ]; then
			echo_date 关闭subconverter进程... >> $LOG_FILE
			killall subconverter >/dev/null 2>&1
		fi
		echo BBABBBBC >> $LOG_FILE
	else
		echo "" > $LOG_FILE
		http_response "$1"
		echo_date "ACL4SSR转换处理" >> $LOG_FILE
		start_online_update_384 >> $LOG_FILE
		echo BBABBBBC >> $LOG_FILE
	fi
	;;
21)
	echo "" > $LOG_FILE
	http_response "$1"
	echo_date "dler三合一转换" >> $LOG_FILE
	#20200802启动subconverter进程
	start_subconverter || failed_warning_clash
	start_dc_online_update_hnd >> $LOG_FILE
	sc_process=$(pidof subconverter)
	if [ -n "$sc_process" ]; then
		echo_date 关闭subconverter进程... >> $LOG_FILE
		killall subconverter >/dev/null 2>&1
	fi
	echo BBABBBBC >> $LOG_FILE
	;;
4)
	echo_date "SubConverter本地转换定时更新" >> $LOG_FILE
	echo_date "SubConverter本地转换定时更新" >> $Regularlog
	#20200802启动subconverter进程
	start_subconverter || failed_warning_clash
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $customrule $xudp
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13} ${14} ${15}      ${16}
	start_regular_update_hnd "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}" "${13}" "${14}" "${15}" "${16}" >> $LOG_FILE
	update_status=$?
	sc_process=$(pidof subconverter)
	if [ -n "$sc_process" ]; then
		echo_date 关闭subconverter进程... >> $Regularlog
		echo_date "" >> $Regularlog
		killall subconverter >/dev/null 2>&1
	fi
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
5)
	echo_date "ACL4SSR转换定时更新" >> $LOG_FILE
	echo_date "ACL4SSR转换定时更新" >> $Regularlog
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $addr $xudp
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}  ${13} ${14} ${15} ${16}
	start_regular_update_384 "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}" "${13}" "${14}" "${15}" "${16}" >> $LOG_FILE
	update_status=$?
	echo_date "" >> $Regularlog
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
6)
	echo_date "本地SC自定订阅定时更新" >> $LOG_FILE
	echo_date "本地SC自定订阅定时更新" >> $Regularlog
	#20200802启动subconverter进程
	start_subconverter || failed_warning_clash
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $customrule $xudp
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13} ${14} ${15}     ${16}
	start_regular_update_hnd "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}" "${13}" "${14}" "${15}" "${16}" >> $LOG_FILE
	update_status=$?
	sc_process=$(pidof subconverter)
	if [ -n "$sc_process" ]; then
		echo_date 关闭subconverter进程... >> $Regularlog
		echo_date "" >> $Regularlog
		killall subconverter >/dev/null 2>&1
	fi
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
7)
	echo_date "本地SC远程订阅定时更新" >> $LOG_FILE
	echo_date "本地SC远程订阅定时更新" >> $Regularlog
	#20200802启动subconverter进程
	start_subconverter || failed_warning_clash
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $customrule $xudp $urlinilink
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13} ${14} ${15}     ${16}   ${17}
	start_regular_update_hnd "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}" "${13}" "${14}" "${15}" "${16}" "${17}" >> $LOG_FILE
	update_status=$?
	sc_process=$(pidof subconverter)
	if [ -n "$sc_process" ]; then
		echo_date 关闭subconverter进程... >> $Regularlog
		echo_date "" >> $Regularlog
		killall subconverter >/dev/null 2>&1
	fi
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
8)
	echo_date "ACL4SSR远程订阅定时更新" >> $LOG_FILE
	echo_date "ACL4SSR远程订阅定时更新" >> $Regularlog
	#$name $type $link $clashtarget $acltype $emoji $udp $appendtype $sort $fdn $include $exclude $scv $tfo $addr $xudp $urlinilink
	#$1    $2    $3    $4           $5       $6      $7    $8         $9   ${10} ${11}    ${12}   ${13}${14}${15} ${16}   ${17}
	start_regular_update_384 "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}" "${13}" "${14}" "${15}" "${16}" "${17}" >> $LOG_FILE
	update_status=$?
	echo_date "" >> $Regularlog
	#echo BBABBBBC >> $LOG_FILE
	exit "$update_status"
	;;
esac
