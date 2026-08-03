#!/bin/sh

source /jffs/softcenter/scripts/base.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'

LOG_FILE=/tmp/upload/merlinclash_log.txt

UPDATE_LOCK=/tmp/merlinclash_regular_update.lock
UPDATE_RESTARTED=/tmp/merlinclash_regular_update_restarted
MAX_WAIT=1800
WAIT_STEP=10
waited=0
waited_pid=""

mcenable=$(dbus get merlinclash_enable)
if [ "$mcenable" != "1" ]; then
	echo_date "定时重启跳过：Merlin Clash当前未开启" >> $LOG_FILE
	exit 0
fi

while [ -f "$UPDATE_LOCK" ] && [ "$waited" -lt "$MAX_WAIT" ]; do
	update_pid=$(cat "$UPDATE_LOCK" 2>/dev/null)
	if [ -z "$update_pid" ] || ! kill -0 "$update_pid" 2>/dev/null; then
		rm -f "$UPDATE_LOCK"
		break
	fi
	waited_pid="$update_pid"
	[ "$waited" -eq 0 ] && echo_date "06:10定时重启检测到06:00订阅更新仍在运行，最多等待30分钟" >> $LOG_FILE
	sleep "$WAIT_STEP"
	waited=$((waited + WAIT_STEP))
done

if [ -f "$UPDATE_LOCK" ]; then
	echo_date "定时重启等待订阅更新超时，为避免中断配置写入，本次跳过" >> $LOG_FILE
	exit 0
fi

if [ -n "$waited_pid" ] && [ "$(cat "$UPDATE_RESTARTED" 2>/dev/null)" = "$waited_pid" ]; then
	echo_date "订阅更新完成时已重启Clash，跳过重复重启" >> $LOG_FILE
	exit 0
fi

echo_date "定时重启Clash进程... " >> $LOG_FILE
/bin/sh /jffs/softcenter/merlinclash/clashconfig.sh restart

