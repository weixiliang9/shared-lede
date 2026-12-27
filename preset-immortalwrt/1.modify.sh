#!/usr/bin/env bash

# modify login IP
#sed -i 's/192.168.1.1/192.168.10.1/g' package/base-files/files/bin/config_generate

# replace geodata source
. $(dirname $0)/../extra-files/update-geodata.sh

# ==============================================================================
# 【2026-12-27 AI 改动 v2】把 BBR 真正编进内核，并让"默认拥塞控制"在 CI 里不弹菜单
#
# 一、为什么不能写进 2.config
#   顶层 .config 只保留 Kconfig 定义过的符号，`make defconfig` 会把不认识的静默丢掉。
#   TCP_CONG_BBR / DEFAULT_BBR 都不在 config/Config-kernel.in 里，写 .config 无效。
#
# 二、为什么 CONFIG_DEFAULT_TCP_CONG="bbr" 也不行（Run #11 失败的直接原因）
#   Linux 6.6 的 net/ipv4/Kconfig 里，默认拥塞控制是一个三选一的 choice：
#       choice
#         prompt "Default TCP congestion control"
#         default DEFAULT_CUBIC
#         config DEFAULT_CUBIC / DEFAULT_BBR / DEFAULT_RENO ...
#   DEFAULT_TCP_CONG 只是由这个 choice 派生出来的字符串，不可直接设置。
#   一旦写了 CONFIG_TCP_CONG_BBR=y，choice 里就多出一个新选项 DEFAULT_BBR (NEW)，
#   而 choice 在老配置里没有明确答案，kconfig 就在编译时弹交互菜单：
#       Default TCP congestion control
#       > 1. Cubic (DEFAULT_CUBIC)
#         2. BBR (DEFAULT_BBR) (NEW)
#         3. Reno (DEFAULT_RENO)
#       choice[1-3?]:
#   CI 里没人按键 → 读不到输入(EOF)
#       make[8]: *** [scripts/kconfig/Makefile:77: syncconfig] Error 1
#       ERROR: target/linux failed to build.
#   所以必须把 choice 的答案显式写进内核配置：DEFAULT_BBR=y，另外两个 is not set。
#
# 三、作用范围
#   只对 CR6609 生效（读生成的临时配置里的机型行判断），不改动其他机型的默认拥塞控制。
#   日志里会打印 [BBR] 开头的行，可在 Actions 的 Modify configuration 步骤核对。
# ==============================================================================
_KC=target/linux/generic/config-6.6
_is_cr6609=0
for _f in "$(dirname "$0")"/*.config .config; do
	[ -f "$_f" ] || continue
	if grep -qs 'DEVICE_xiaomi_mi-router-cr6609=y' "$_f" || grep -qs 'xiaomi-cr6609' "$_f"; then
		_is_cr6609=1
		break
	fi
done

if [ ! -f "$_KC" ]; then
	echo "[BBR] 警告：找不到 $_KC，跳过"
elif [ "$_is_cr6609" != "1" ]; then
	echo "[BBR] 未检测到 cr6609，跳过（不改其他机型的默认拥塞控制）"
else
	# 先把这 5 个符号的所有旧写法删干净（含上一版误写的 CONFIG_DEFAULT_TCP_CONG="..."），
	# 再在文件末尾统一追加，保证每个符号只出现一次、取值明确。
	grep -v -E '^(# )?CONFIG_(TCP_CONG_BBR|DEFAULT_TCP_CONG|DEFAULT_CUBIC|DEFAULT_BBR|DEFAULT_RENO)(=| |$)' \
		"$_KC" > "$_KC.ai"
	cat >> "$_KC.ai" <<'EOF'
# --- [AI 2026-12-27] cr6609: 默认拥塞控制 = BBR（choice 显式定案，避免 syncconfig 弹菜单）---
CONFIG_TCP_CONG_BBR=y
# CONFIG_DEFAULT_CUBIC is not set
CONFIG_DEFAULT_BBR=y
# CONFIG_DEFAULT_RENO is not set
EOF
	mv "$_KC.ai" "$_KC"
	echo "[BBR] 检测到 cr6609：TCP_CONG_BBR=y，DEFAULT_BBR=y（choice 已定案，不会再弹交互菜单）"
	echo "[BBR] 内核配置当前状态："
	grep -nE 'TCP_CONG_BBR|DEFAULT_(TCP_CONG|CUBIC|BBR|RENO)' "$_KC"
fi
