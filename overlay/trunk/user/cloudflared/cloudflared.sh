#!/bin/sh

PROG="$(nvram get cloudflared_bin)"
if [ -z "$PROG" ]; then
	if [ -x /usr/bin/cloudflared ]; then
		PROG="/usr/bin/cloudflared"
	else
		PROG="/tmp/cloudflared"
	fi
	nvram set cloudflared_bin="$PROG"
fi

CMD="$(nvram get cloudflared_cmd)"
LOG_FILE="/tmp/cloudflared.log"
RELEASE_API="https://api.github.com/repos/metathrone/jcg-q20-padavan/releases/latest"
FALLBACK_URL="https://github.com/metathrone/jcg-q20-padavan/releases/latest/download/cloudflared-linux-mipsle"
SCRIPT_PATH="/usr/bin/cloudflared.sh"
RELOCK="/var/lock/cloudflared_restart.lock"

log_msg() {
	logger -t "【cloudflared】" "$1"
	printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE"
}

sync_local_ver() {
	if [ -x "$PROG" ]; then
		cf_ver="$("$PROG" --version 2>/dev/null | awk '{print $3}' | sed -n '1p')"
		[ -n "$cf_ver" ] && nvram set cloudflared_ver="$cf_ver"
	fi
}

download_cf() {
	target_bin="$PROG"
	case "$target_bin" in
		/usr/*|/bin/*|/sbin/*)
			# SquashFS rootfs is read-only; write updated binary to /tmp/cloudflared (RAM) to avoid NAND wear
			target_bin="/tmp/cloudflared"
			;;
	esac
	mkdir -p "$(dirname "$target_bin")"

	dl_url="$(curl -fsSL --connect-timeout 5 "$RELEASE_API" 2>/dev/null | grep -o 'https://[^"]*cloudflared-linux-mipsle' | sed -n '1p')"
	[ -z "$dl_url" ] && dl_url="$FALLBACK_URL"

	log_msg "开始下载最新 mipsle 组件: $dl_url -> $target_bin"
	if curl -fL --connect-timeout 10 --retry 2 -o "${target_bin}.tmp" "$dl_url"; then
		chmod 755 "${target_bin}.tmp"
		if "${target_bin}.tmp" --version >/dev/null 2>&1; then
			mv -f "${target_bin}.tmp" "$target_bin"
			PROG="$target_bin"
			nvram set cloudflared_bin="$PROG"
			sync_local_ver
			log_msg "下载更新成功，当前版本: $(nvram get cloudflared_ver)"
			return 0
		fi
	fi
	rm -f "${target_bin}.tmp"
	log_msg "下载或校验失败，请检查网络连接"
	return 1
}

cf_keep() {
	if [ -s /tmp/script/_opt_script_check ]; then
		sed -Ei '/【cloudflared】|^$/d' /tmp/script/_opt_script_check
		cat >> /tmp/script/_opt_script_check <<-EOF
		[ -z "\$(pidof cloudflared)" ] && logger -t "进程守护" "cloudflared 进程离线，正在重连" && $SCRIPT_PATH start & #【cloudflared】
		[ -s $LOG_FILE ] && [ "\$(stat -c %s $LOG_FILE 2>/dev/null || echo 0)" -gt 524288 ] && : > $LOG_FILE #【cloudflared】
		EOF
	fi
}

kill_cf() {
	if [ -n "$(pidof cloudflared)" ]; then
		killall cloudflared >/dev/null 2>&1
		sleep 1
		[ -n "$(pidof cloudflared)" ] && killall -9 cloudflared >/dev/null 2>&1
	fi
}

stop_cf() {
	log_msg "正在停止 cloudflared..."
	[ -s /tmp/script/_opt_script_check ] && sed -Ei '/【cloudflared】|^$/d' /tmp/script/_opt_script_check
	rm -f "$RELOCK"
	kill_cf
	[ -z "$(pidof cloudflared)" ] && log_msg "cloudflared 已停止"
}

start_cf() {
	cf_enable="$(nvram get cloudflared_enable)"
	if [ "$cf_enable" != "1" ]; then
		exit 0
	fi

	sync_local_ver
	if [ ! -x "$PROG" ]; then
		if [ -x /usr/bin/cloudflared ]; then
			PROG="/usr/bin/cloudflared"
			nvram set cloudflared_bin="$PROG"
			sync_local_ver
		else
			log_msg "未找到可执行文件 $PROG，尝试在线拉取..."
			download_cf || exit 1
		fi
	fi

	if [ -z "$CMD" ]; then
		log_msg "未配置启动参数或 Tunnel Token，请在网页后台填写后重试"
		exit 1
	fi

	kill_cf

	# Support both raw Zero Trust Token (eyJ...) and full CLI arguments
	case "$CMD" in
		eyJ*)
			RUN_ARGS="tunnel --no-autoupdate --loglevel info --logfile $LOG_FILE run --token $CMD"
			;;
		*)
			RUN_ARGS="$CMD"
			;;
	esac

	log_msg "启动命令: $PROG (日志输出至内存 $LOG_FILE)"
	# shellcheck disable=SC2086
	"$PROG" $RUN_ARGS >> "$LOG_FILE" 2>&1 &
	sleep 4

	if [ -n "$(pidof cloudflared)" ]; then
		sync_local_ver
		rm -f "$RELOCK"
		cf_keep
		log_msg "cloudflared 启动成功 (PID: $(pidof cloudflared), 版本: $(nvram get cloudflared_ver))"
	else
		log_msg "cloudflared 启动失败，请查看运行日志检查 Token 或参数是否正确"
		exit 1
	fi
}

update_cf() {
	was_running=0
	[ -n "$(pidof cloudflared)" ] && was_running=1
	if download_cf && [ "$was_running" = "1" ]; then
		start_cf
	fi
}

case "$1" in
	start)
		start_cf &
		;;
	stop)
		stop_cf
		;;
	restart)
		stop_cf
		start_cf &
		;;
	update)
		update_cf &
		;;
	*)
		sync_local_ver
		;;
esac
