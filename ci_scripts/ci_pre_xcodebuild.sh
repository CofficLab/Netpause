#!/bin/sh
# 让扩展的 Mach service 端点随每次 Xcode Cloud 构建变化。
#
# Xcode Cloud 分发 macOS 构建时使用云端构建号（CI_BUILD_NUMBER），仓库里的
# 构建号可能被云端覆盖。端点名若在相邻上传间重复，旧扩展任务会继续占用同名
# 端点，新扩展 listener 绑定失败（Operation not permitted）且不重试，App 会
# 永久显示「扩展连接中断」并静默放行全部流量，只能重启系统恢复。
#
# 脚本在 xcodebuild 之前把云构建号直接写入 Info.plist，保证：
#   - 每次上传的端点名唯一；
#   - 本地构建（无 CI_BUILD_NUMBER）保持引用 $(CURRENT_PROJECT_VERSION)。
set -eu

if [ -z "${CI_BUILD_NUMBER:-}" ]; then
  echo "CI_BUILD_NUMBER 未设置（非 Xcode Cloud 构建），保留 Info.plist 中的端点模板"
  exit 0
fi

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_path="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$script_dir/.." && pwd)}"
plist="$repo_path/Extension/Info.plist"
endpoint="Y6HZ9JJYV6.com.yueyi.TravelMode.SimpleFirewall.SimpleFirewallExtension.${CI_BUILD_NUMBER}"

/usr/bin/plutil -replace "NetworkExtension.NEMachServiceName" -string "$endpoint" "$plist"
echo "扩展端点已注入构建号: $endpoint"
