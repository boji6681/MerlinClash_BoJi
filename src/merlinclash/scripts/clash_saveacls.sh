#!/bin/sh

# SBRAC3200P-R1: safe persistence for MerlinClash easy custom rules.
# The DBus values are the live copy. Each selected YAML also has an atomic
# sidecar snapshot under rule_custom. Missing/corrupt snapshots never erase
# the live DBus copy.

. "${MC_SOFTCENTER_ROOT:-/jffs/softcenter}/scripts/base.sh"

SOFTCENTER_ROOT="${MC_SOFTCENTER_ROOT:-/jffs/softcenter}"
LOG_FILE="${MC_LOG_FILE:-/tmp/upload/merlinclash_log.txt}"
RULE_DIR="$SOFTCENTER_ROOT/merlinclash/rule_custom"

mkdir -p "$RULE_DIR"

echo_date() {
	echo "【$(date '+%Y年%m月%d日 %X')】: $*"
}

log_rule() {
	echo_date "[自定义规则持久化] $*" >> "$LOG_FILE"
}

get() {
	dbus get "$1" 2>/dev/null
}

get_list() {
	dbus list merlinclash_acl_type_ 2>/dev/null \
		| cut -d "=" -f 1 \
		| awk -F "_" '{print $NF}' \
		| grep '^[0-9][0-9]*$' \
		| sort -n
}

yamlname=$(get merlinclash_yamlsel)
yamlselchange=$(get merlinclash_yamlselchange)

case "$yamlname" in
	""|"."|".."|*/*|*\\*)
		log_rule "配置名称无效，保留现有规则且不读写规则副本：$yamlname"
		exit 1
		;;
esac

RULE_FILE="$RULE_DIR/${yamlname}_custom_rule.yaml"

# Write the current DBus rules to a caller-supplied file and print the count.
dump_rules() {
	output_file="$1"
	: > "$output_file" || return 1
	count=0
	for acl in $(get_list); do
		type=$(get "merlinclash_acl_type_$acl")
		content=$(get "merlinclash_acl_content_$acl")
		lianjie=$(get "merlinclash_acl_lianjie_$acl")
		protocol=$(get "merlinclash_acl_protocol_$acl")
		# Ignore incomplete/empty API keys instead of creating a corrupt snapshot.
		[ -n "$type" ] || continue
		[ -n "$content" ] || continue
		[ -n "$lianjie" ] || continue
		if [ -n "$protocol" ]; then
			printf '%s,%s,%s,%s\n' "$type" "$content" "$lianjie" "$protocol" >> "$output_file" || return 1
		else
			printf '%s,%s,%s\n' "$type" "$content" "$lianjie" >> "$output_file" || return 1
		fi
		count=$((count + 1))
	done
	printf '%s\n' "$count"
}

valid_rule_file() {
	check_file="$1"
	[ -s "$check_file" ] || return 1
	awk -F ',' '
		NF < 3 || NF > 4 || $1 == "" || $2 == "" || $3 == "" { bad = 1 }
		END { exit bad }
	' "$check_file"
}

clear_dbus_rules() {
	for acl in $(get_list); do
		dbus remove "merlinclash_acl_type_$acl" >/dev/null 2>&1
		dbus remove "merlinclash_acl_content_$acl" >/dev/null 2>&1
		dbus remove "merlinclash_acl_lianjie_$acl" >/dev/null 2>&1
		dbus remove "merlinclash_acl_protocol_$acl" >/dev/null 2>&1
	done
}

restore_rule_file() {
	input_file="$1"
	i=1
	restore_ok=1
	exec 3< "$input_file" || return 1
	while IFS=, read -r type content lianjie protocol extra <&3; do
		[ -n "$type" ] && [ -n "$content" ] && [ -n "$lianjie" ] || {
			restore_ok=0
			break
		}
		dbus set "merlinclash_acl_type_$i=$type" >/dev/null 2>&1 || restore_ok=0
		dbus set "merlinclash_acl_content_$i=$content" >/dev/null 2>&1 || restore_ok=0
		dbus set "merlinclash_acl_lianjie_$i=$lianjie" >/dev/null 2>&1 || restore_ok=0
		if [ -n "$protocol" ]; then
			dbus set "merlinclash_acl_protocol_$i=$protocol" >/dev/null 2>&1 || restore_ok=0
		else
			dbus remove "merlinclash_acl_protocol_$i" >/dev/null 2>&1
		fi
		[ "$restore_ok" = "1" ] || break
		i=$((i + 1))
	done
	exec 3<&-
	[ "$restore_ok" = "1" ]
}

savefile() {
	tmp_file="${RULE_FILE}.tmp.$$"
	if ! count=$(dump_rules "$tmp_file"); then
		rm -f "$tmp_file"
		log_rule "写入临时副本失败，旧副本保持不变：$RULE_FILE"
		return 1
	fi

	if [ "$count" -gt 0 ]; then
		if ! valid_rule_file "$tmp_file"; then
			rm -f "$tmp_file"
			log_rule "临时副本校验失败，旧副本保持不变：$RULE_FILE"
			return 1
		fi
		if mv -f "$tmp_file" "$RULE_FILE"; then
			sync
			log_rule "已原子保存 $count 条规则：$RULE_FILE"
			return 0
		fi
		rm -f "$tmp_file"
		log_rule "替换规则副本失败，旧副本保持不变：$RULE_FILE"
		return 1
	fi

	rm -f "$tmp_file"
	rm -f "$RULE_FILE"
	sync
	log_rule "当前配置没有规则，已移除其规则副本：$RULE_FILE"
	return 0
}

ensurefile() {
	if valid_rule_file "$RULE_FILE"; then
		return 0
	fi
	if [ -n "$(get_list)" ]; then
		log_rule "规则副本缺失或损坏，使用当前 DBus 规则自愈"
		savefile
		return $?
	fi
	log_rule "当前 DBus 没有规则，不执行自动清除"
	return 0
}

usefile() {
	# A stale change flag must not repeatedly replay a destructive migration.
	if [ "$yamlselchange" != "1" ]; then
		ensurefile
		return $?
	fi

	if ! valid_rule_file "$RULE_FILE"; then
		if [ -n "$(get_list)" ]; then
			log_rule "目标配置副本缺失或损坏；保留当前规则并为目标配置生成副本"
			savefile || return 1
		else
			log_rule "目标配置没有可恢复副本；DBus 也无规则，保持空状态"
		fi
		dbus set merlinclash_yamlselchange=0 >/dev/null 2>&1
		return 0
	fi

	backup_file="/tmp/merlinclash_acl_backup.$$.txt"
	if ! backup_count=$(dump_rules "$backup_file"); then
		rm -f "$backup_file"
		log_rule "切换前快照失败，取消恢复并保留当前规则"
		return 1
	fi

	clear_dbus_rules
	if restore_rule_file "$RULE_FILE"; then
		restored_count=$(wc -l < "$RULE_FILE")
		dbus set merlinclash_yamlselchange=0 >/dev/null 2>&1
		rm -f "$backup_file"
		log_rule "配置切换完成，已恢复 $restored_count 条规则"
		return 0
	fi

	# Roll back the live DBus copy if a set operation unexpectedly fails.
	clear_dbus_rules
	if [ "$backup_count" -gt 0 ] && valid_rule_file "$backup_file"; then
		restore_rule_file "$backup_file" >/dev/null 2>&1
	fi
	rm -f "$backup_file"
	log_rule "恢复目标副本失败，已回滚切换前规则"
	return 1
}

clearall() {
	clear_dbus_rules
	rm -f "$RULE_FILE"
	dbus set merlinclash_yamlselchange=0 >/dev/null 2>&1
	sync
	log_rule "用户已明确删除当前配置的全部自定义规则"
}

ACTION="$2"
[ -n "$ACTION" ] || ACTION="$1"

case "$ACTION" in
	save|del)
		savefile
		result=$?
		http_response "$1"
		exit "$result"
		;;
	clear)
		clearall
		http_response "$1"
		;;
	use)
		usefile
		;;
	ensure)
		ensurefile
		;;
	*)
		log_rule "未知操作：$ACTION"
		exit 1
		;;
esac
