#!/bin/sh

# Compatibility stub: strategy-group state memory is intentionally disabled.
# Keep this script path so legacy callers do not fail, but perform no API query,
# state-file write, or previous-selection restore.
NODE_MARK_DISABLED=1
exit 0

source /jffs/softcenter/scripts/base.sh
LOG_FILE=/tmp/upload/merlinclash_node_mark.log
eval `dbus export merlinclash_`
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOGFILE=/tmp/upload/merlinclash_log.txt
get(){
	a=$(echo $(dbus get $1))
	a=$(echo $(dbus get $1))
	echo $a
}
yamlname=$(get merlinclash_yamlsel)
#配置文件路径
yamlpath=/jffs/softcenter/merlinclash/yaml_use/$yamlname.yaml
#提取配置认证码
secret=$(awk '/^[[:space:]]*secret:/{print $2; exit}' "$yamlpath" | sed 's/"//g' | tr -d '\r')
#提取配置监听端口
ecport=$(awk -F: '/^[[:space:]]*external-controller:/{print $NF; exit}' "$yamlpath" | tr -d ' \r')

lan_ipaddr=$(nvram get lan_ipaddr)

name=clash

#闪存配置文件夹
dirconf=/jffs/softcenter/merlinclash/mark
#内存目录文件夹
dirtmp=/tmp/clash
mcenable=$(get merlinclash_enable)

#在内存里对比并保存节点记忆文件到闪存，放进程守护里定时运行
setmark () {
	if [ "$mcenable" == "1" ]; then
		if [ ! -z "$(pidof clash)" -a ! -z "$(netstat -anp | grep clash)" -a ! -n "$(grep "Parse config error" /tmp/clash_run.log)" ] ; then
			echo_date "Clash运行正常，开始记录节点设置" >> $LOG_FILE
			[ ! -d $dirtmp/mark ] && mkdir -p $dirtmp/mark
			[ ! -d $dirconf ] && mkdir -p $dirconf
			echo_date "创建/tmp/clash/mark文件夹,存放策略组节点记录" >> $LOG_FILE
			echo_date "获取面板节点设置" >> $LOG_FILE
			api_response=$dirtmp/mark/clash_api_${yamlname}.json
			api_url=http://$lan_ipaddr:$ecport/proxies
			if curl --version > /dev/null 2>&1;then
				http_code=$(curl -sS -o "$api_response" -w '%{http_code}' -H "Authorization: Bearer ${secret}" -H "Content-Type:application/json" "$api_url" 2>/dev/null)
			elif [ -n "$(wget --help 2>&1|grep '\-\-method')" ];then
				wget -q --header="Authorization: Bearer ${secret}" --header="Content-Type:application/json" -O "$api_response" "$api_url"
				[ "$?" = "0" ] && http_code="200" || http_code="000"
			else
				http_code="000"
			fi
			if [ "$http_code" != "200" ]; then
				echo_date "获取Clash API失败：HTTP ${http_code}，控制端口${ecport}" >> $LOG_FILE
				rm -f "$api_response"
				return 1
			fi
			jq '{ "mark": (.proxies | map_values(select(.now != null) | { now })) }' "$api_response" 2>/dev/null >$dirtmp/mark/clash_web_save_${yamlname}.txt
			rm -f "$api_response"
			if [ -s "$dirtmp/mark/clash_web_save_${yamlname}.txt" ]; then
				mark_count=$(jq -r 'if (.mark | type) == "object" then (.mark | length) else 0 end' "$dirtmp/mark/clash_web_save_${yamlname}.txt" 2>/dev/null)
				[ -z "$mark_count" ] && mark_count=0
				if [ "$mark_count" -gt 0 ]; then
					diff $dirtmp/mark/clash_web_save_${yamlname}.txt $dirconf/${yamlname}.txt
					[ "$?" = 0 ] && (rm -rf $dirtmp/mark/clash_web_save_${yamlname}.txt && echo_date "策略组未发生变化，清除临时文件" >> $LOG_FILE)  || (mv -f $dirtmp/mark/clash_web_save_${yamlname}.txt $dirconf/${yamlname}.txt && echo_date "策略组发生变化，重新创建记忆文件" >> $LOG_FILE)
				else
					echo_date "Clash API返回成功，但未解析到可保存的策略组节点：$dirtmp/mark/clash_web_save_${yamlname}.txt" >> $LOG_FILE
					rm -rf $dirtmp/mark/clash_web_save_${yamlname}.txt
				fi
			else
				echo_date "获取策略组节点发生异常" >> $LOG_FILE
			fi
		else
			echo_date "Clash进程出现问题，删除保存节点定时任务" >> $LOGFILE
			if [ -n "$(cru l | grep autosermark)" ]; then
				echo_date 删除自动获取节点信息任务... >> $LOGFILE
				sed -i '/autosermark/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
			fi
			if [ -n "$(cru l | grep autologdel)" ]; then
				echo_date 删除日志监测任务... >> $LOGFILE
				sed -i '/autologdel/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
			fi
			exit 1
		fi
	fi
}

#还原节点记忆
remark(){
	if [ -s $dirconf/${yamlname}.txt ] ; then
		echo_date "▶还原节点位置记录..."
		put_save(){
			#if curl --version > /dev/null 2>&1;then
			if [ "$1" == "curl" ]; then
				curl -sS -X PUT -H "Authorization: Bearer ${secret}" -H "Content-Type:application/json" "$2" -d "$3" -w '%{http_code}'
			else
				wget -q --method=PUT --header="Authorization: Bearer ${secret}" --header="Content-Type:application/json" --body-data="$3" "$2" >/dev/null
			fi
		}
		#设置循环检测clash面板端口
		i=1
		while [ $i -lt 10 ];do
			sleep 1
			if curl --version > /dev/null 2>&1;then
				test=$(curl -s http://$lan_ipaddr:${ecport})
			else
				test=$(wget -q -O - http://$lan_ipaddr:${ecport})
			fi
			[ -n "$test" ] && i=10
		done
		#发送数据
		filename=$dirconf/${yamlname}.txt
		jq -c '.mark | to_entries[]' ${filename} | while IFS= read -r line;
		do
			disp_group=$(echo "$line" | jq -r '.key' | sed 's/\\u0026/\&/g')
			group_name=$(echo $disp_group | sed -e 's/ /%20/g' -e 's/\&/%26/g')
			now_name=$(echo "$line" | jq -r '.value.now' )
			disp_name=$(echo $now_name | sed 's/\\u0026/\&/g')
			echo_date " " >> $LOG_FILE
			echo_date " " >> $LOGFILE
			echo_date "●代理集：$disp_group → 上次位置：$disp_name" >> $LOG_FILE
			echo_date "●代理集：$disp_group → 上次位置：$disp_name" >> $LOGFILE
			http_code=$(put_save curl "http://$lan_ipaddr:$ecport/proxies/${group_name}" "{\"name\":\"${now_name}\"}")
			if [ "$http_code" != "204" ]; then
				echo_date "------------------------------------------" >> $LOG_FILE
				echo_date "------------------------------------------" >> $LOGFILE
				echo_date "|●--代理集：$disp_group 节点还原失败，尝试使用wget还原->" >> $LOG_FILE
				echo_date "|●--代理集：$disp_group 节点还原失败，尝试使用wget还原->" >> $LOGFILE
				echo_date "------------------------------------------" >> $LOG_FILE
				echo_date "------------------------------------------" >> $LOGFILE
				put_save "wget" http://$lan_ipaddr:$ecport/proxies/${group_name} "{\"name\":\"${now_name}\"}"
			else
				echo_date "**************************************" >> $LOG_FILE
				echo_date "**************************************" >> $LOGFILE
				echo_date "******●代理集：$disp_group 节点还原成功******" >> $LOG_FILE
				echo_date "******●代理集：$disp_group 节点还原成功******" >> $LOGFILE
				echo_date "**************************************" >> $LOG_FILE
				echo_date "**************************************" >> $LOGFILE
			fi
		done
		echo "1i\######$(date "+%Y-%m-%d %H:%M:%S") #######" > /tmp/upload/${yamlname}_status.txt
		sed -i '$a BBABBBBC' /tmp/upload/${yamlname}_status.txt
	else
		echo_date "▶节点位置记录文件不存在 或 配置文件更换首次启动，跳过还原。" 
		rm -rf /tmp/upload/${yamlname}_status.txt
	fi

}

# BoJi configurations keep the normal Mihomo health-check result unchanged.
# This optional one-shot diagnostic records Apple and Cloudflare measurements
# side by side and calculates the lower observed value for troubleshooting.
diagnose_boji_delays(){
	case "$yamlname" in
	BoJi_*) ;;
	*) return 0 ;;
	esac
	if ! curl --version >/dev/null 2>&1 || ! jq --version >/dev/null 2>&1; then
		echo_date "波吉专用双地址测速诊断已跳过：设备缺少curl或jq。" >> $LOG_FILE
		return 0
	fi
	[ ! -d "$dirtmp/mark" ] && mkdir -p "$dirtmp/mark"
	group_path="%E2%99%BB%EF%B8%8F%E8%87%AA%E5%8A%A8%E9%80%89%E6%8B%A9"
	delay_api="http://$lan_ipaddr:$ecport/group/$group_path/delay"
	apple_json="$dirtmp/mark/boji_delay_apple_${yamlname}.json"
	cloudflare_json="$dirtmp/mark/boji_delay_cloudflare_${yamlname}.json"
	report_file="/tmp/upload/boji_delay_diagnostics_${yamlname}.tsv"
	apple_code=$(curl -sS --max-time 30 -G -o "$apple_json" -w '%{http_code}' -H "Authorization: Bearer ${secret}" --data-urlencode "url=https://www.apple.com/library/test/success.html" --data-urlencode "timeout=5000" "$delay_api" 2>/dev/null)
	cloudflare_code=$(curl -sS --max-time 30 -G -o "$cloudflare_json" -w '%{http_code}' -H "Authorization: Bearer ${secret}" --data-urlencode "url=https://cp.cloudflare.com/generate_204" --data-urlencode "timeout=5000" "$delay_api" 2>/dev/null)
	if [ "$apple_code" != "200" ] || [ "$cloudflare_code" != "200" ]; then
		echo_date "波吉专用双地址测速诊断不可用：Apple HTTP ${apple_code}，Cloudflare HTTP ${cloudflare_code}；不影响自动选择。" >> $LOG_FILE
		rm -f "$apple_json" "$cloudflare_json"
		return 0
	fi
	apple_tsv="$dirtmp/mark/boji_delay_apple_${yamlname}.tsv"
	cloudflare_tsv="$dirtmp/mark/boji_delay_cloudflare_${yamlname}.tsv"
	jq -r 'to_entries[] | select(.value | type == "number") | [.key, .value] | @tsv' "$apple_json" 2>/dev/null > "$apple_tsv"
	jq -r 'to_entries[] | select(.value | type == "number") | [.key, .value] | @tsv' "$cloudflare_json" 2>/dev/null > "$cloudflare_tsv"
	awk -F '\t' 'BEGIN { OFS="\t"; print "node","apple_ms","cloudflare_ms","minimum_ms" }
		FILENAME==ARGV[1] { apple[$1]=$2; order[++count]=$1; seen[$1]=1; next }
		{ cloudflare[$1]=$2; if (!seen[$1]) { order[++count]=$1; seen[$1]=1 } }
		END {
			for (i=1; i<=count; i++) {
				node=order[i]; a=apple[node]; c=cloudflare[node]; minimum=""
				if (a != "" && c != "") minimum=(a<c?a:c); else if (a != "") minimum=a; else if (c != "") minimum=c
				print node,a,c,minimum
			}
		}' "$apple_tsv" "$cloudflare_tsv" > "$report_file"
	report_count=$(awk 'END { print (NR>0 ? NR-1 : 0) }' "$report_file")
	echo_date "波吉专用双地址测速诊断完成：${report_count}个节点；结果：$report_file。此结果仅供诊断，不改写面板和自动选择。" >> $LOG_FILE
	rm -f "$apple_json" "$cloudflare_json" "$apple_tsv" "$cloudflare_tsv"
	return 0
}


#检查进程端口日志都启动成功，成功就执行还原节点记录。
start_remark () {
	if [ ! -z "$(pidof $name)" -a ! -z "$(netstat -anp | grep $name)" -a ! -n "$(grep "Parse config error" /tmp/clash_run.log)" ] ; then
		remark
		diagnose_boji_delays &
	else
		echo_date "remark：$name进程没启动成功或端口没监听，跳过还原节点记录。"
	fi
}

case $1 in
start_remark)
	start_remark
	;;
remark)
	remark
	;;
setmark)
	setmark
	;;
esac
