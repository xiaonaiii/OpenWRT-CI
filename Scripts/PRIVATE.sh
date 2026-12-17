#!/bin/bash
# SPDX-License-Identifier: MIT
# 红米 AX6 原版定制：引入 DAED 包并开启内核 eBPF
# 由 Scripts/Packages.sh 在源码根目录（./wrt）中自动 source。

CI_WORKSPACE="${GITHUB_WORKSPACE:-$(cd .. && pwd)}"

# 1. 引入 DAED / LuCI 包（QiuSimons/luci-app-daed kix 分支）
if declare -F UPDATE_PACKAGE >/dev/null 2>&1; then
  UPDATE_PACKAGE "daed" "QiuSimons/luci-app-daed" "kix" "pkg" "luci-app-daed"
else
  echo "UPDATE_PACKAGE not found; skip daed injection" >&2
fi

# 2. 把 v2ray 规则库映射到 DAED 默认搜索路径，避免 /overlay 空间不足
mkdir -p ./files/usr/share/daed
ln -sfn /usr/share/v2ray/geoip.dat ./files/usr/share/daed/geoip.dat
ln -sfn /usr/share/v2ray/geosite.dat ./files/usr/share/daed/geosite.dat

# 3. 修复 daed 构建（参考 daewrt-ci）
if [ -f ./package/daed/Makefile ]; then
  sed -i 's/pnpm install ; \\/pnpm install --no-frozen-lockfile ; \\/g' ./package/daed/Makefile
fi
if [ -f ./package/luci-app-daed/root/etc/init.d/luci_daed ]; then
  sed -i 's|/run/i\\  procd_set_param|/procd_set_param command/i \\\tprocd_set_param|g' ./package/luci-app-daed/root/etc/init.d/luci_daed
fi

# 4. 给 ipq807x 内核追加 eBPF 选项（参考 daewrt-ci）
WRT_CFG="${WRT_CONFIG:-REDMI-AX6-STOCK}"
CFG_FILE="$CI_WORKSPACE/Config/$WRT_CFG.txt"
if [ -f "$CFG_FILE" ] && grep -q '^CONFIG_TARGET_qualcommax_ipq807x=y' "$CFG_FILE"; then
  for KCFG in ./target/linux/qualcommax/ipq807x/config-default ./target/linux/qualcommax/config-default; do
    [ -f "$KCFG" ] || continue
    if ! grep -q 'REDMI-AX6-EBPF-BEGIN' "$KCFG"; then
      cat >> "$KCFG" <<'EOF'
# REDMI-AX6-EBPF-BEGIN
CONFIG_BPF=y
CONFIG_BPF_SYSCALL=y
CONFIG_BPF_JIT=y
CONFIG_CGROUPS=y
CONFIG_CGROUP_BPF=y
CONFIG_KPROBES=y
CONFIG_NET_INGRESS=y
CONFIG_NET_EGRESS=y
CONFIG_NET_SCH_INGRESS=m
CONFIG_NET_CLS_BPF=m
CONFIG_NET_CLS_ACT=y
CONFIG_BPF_STREAM_PARSER=y
CONFIG_DEBUG_INFO=y
# CONFIG_DEBUG_INFO_REDUCED is not set
CONFIG_DEBUG_INFO_BTF=y
CONFIG_KPROBE_EVENTS=y
CONFIG_BPF_EVENTS=y
CONFIG_NET_SCH_BPF=y
CONFIG_XDP_SOCKETS=y
# REDMI-AX6-EBPF-END
EOF
      echo "eBPF kernel config appended to $KCFG"
    fi
    break
  done
fi

# 5. 为 zram 追加内核交换支持
for KCFG in ./target/linux/qualcommax/ipq807x/config-default ./target/linux/qualcommax/config-default; do
  [ -f "$KCFG" ] || continue
  if ! grep -q 'REDMI-AX6-ZRAM-BEGIN' "$KCFG"; then
    cat >> "$KCFG" <<'EOF'
# REDMI-AX6-ZRAM-BEGIN
CONFIG_SWAP=y
CONFIG_ZRAM=m
# REDMI-AX6-ZRAM-END
EOF
    echo "zram kernel config appended to $KCFG"
  fi
  break
done

# 6. 预置当前路由器配置，刷机后免设置
if [ -d "$CI_WORKSPACE/preset/etc" ]; then
  mkdir -p ./files
  cp -a "$CI_WORKSPACE/preset/etc" ./files/
  echo "Preset router config copied into ./files/"
fi
