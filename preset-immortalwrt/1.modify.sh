#!/usr/bin/env bash

# modify login IP
#sed -i 's/192.168.1.1/192.168.10.1/g' package/base-files/files/bin/config_generate

# replace geodata source
. $(dirname $0)/../extra-files/update-geodata.sh

# ==============================================================================
# 【2026-12-27 AI 改动】把 BBR 真正编进内核
#
# 为什么不写进 2.config：
#   顶层 .config 里只有被 Kconfig 定义过的符号，才能在 `make defconfig` 之后留下来。
#   TCP_CONG_BBR 不在 config/Config-kernel.in 里（那里只有 136 个 KERNEL_* 符号），
#   所以 CONFIG_KERNEL_TCP_CONG_BBR=y 会被 defconfig 静默丢掉、也不报错。
#   include/kernel-defaults.mk 里那条 awk 只负责把"已经留下来的" CONFIG_KERNEL_*
#   转成内核的 CONFIG_*，救不回被丢掉的行。
#   （之前 CONFIG_TCP_CONG_BBR=y / CONFIG_DEFAULT_CONGESTION_BBR=y 同理，从来就没生效过。）
#
# 正确位置：target/linux/generic/config-6.6（内核默认配置）。
#   ramips/mt7621 的 config-6.6 里没有覆盖 TCP_CONG*，所以改 generic 这层就生效。
#
# 作用范围：只对 CR6609 生效（读生成的临时配置里的机型行判断），
#   不改动其他机型的默认拥塞控制。日志里会打印 [BBR] 开头的两行，可在 Actions 里核对。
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

if [ -f "$_KC" ]; then
	if [ "$_is_cr6609" = "1" ]; then
		sed -i 's/^# CONFIG_TCP_CONG_BBR is not set$/CONFIG_TCP_CONG_BBR=y/' "$_KC"
		sed -i 's/^CONFIG_DEFAULT_TCP_CONG="cubic"$/CONFIG_DEFAULT_TCP_CONG="bbr"/' "$_KC"
		echo "[BBR] 检测到 cr6609：TCP_CONG_BBR=y，DEFAULT_TCP_CONG=bbr"
	else
		echo "[BBR] 未检测到 cr6609，跳过（不改其他机型的默认拥塞控制）"
	fi
	echo "[BBR] 内核配置当前状态："
	grep -E 'TCP_CONG_BBR|DEFAULT_TCP_CONG' "$_KC"
else
	echo "[BBR] 警告：找不到 $_KC，跳过"
fi
