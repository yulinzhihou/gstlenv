#!/usr/bin/env bash
# 设置字符编码，确保中文正常显示
# 尝试设置 locale，如果失败则静默处理（不显示警告）
# 使用命令块包裹并重定向所有错误输出，彻底屏蔽警告信息
{
    export LANG=C.UTF-8 2>/dev/null || export LANG=en_US.UTF-8 2>/dev/null || export LANG=POSIX 2>/dev/null || true
    export LC_ALL=C.UTF-8 2>/dev/null || export LC_ALL=en_US.UTF-8 2>/dev/null || export LC_ALL=POSIX 2>/dev/null || true
} 2>/dev/null
# Author: yulinzhihou <yulinzhihou@gmail.com>
# Forum:  https://gsgamesahre.com
# Project: https://github.com/yulinzhihou/gstlenv.git
# Date :  2021-02-01
# Notes:  gstlenv for CentOS/RedHat 7+ Debian 10+ and Ubuntu 18+
# comment: 颜色代码
_red() {
  printf '\033[1;31;31m%b\033[0m' "$1"
}

_green() {
  printf '\033[1;31;32m%b\033[0m' "$1"
}

_yellow() {
  printf '\033[1;31;33m%b\033[0m' "$1"
}

echo=echo
for cmd in echo /bin/echo; do
  $cmd >/dev/null 2>&1 || continue
  if ! $cmd -e "" | grep -qE '^-e'; then
    echo=$cmd
    break
  fi
done
CSI=$($echo -e "\033[")
CEND="${CSI}0m"
CDGREEN="${CSI}32m"
CRED="${CSI}1;31m"
CGREEN="${CSI}1;32m"
CYELLOW="${CSI}1;33m"
CBLUE="${CSI}1;34m"
CMAGENTA="${CSI}1;35m"
CCYAN="${CSI}1;36m"
CSUCCESS="$CDGREEN"
CFAILURE="$CRED"
CQUESTION="$CMAGENTA"
CWARNING="$CYELLOW"
CMSG="$CCYAN"
GSISSUE="${CRED}如果您有疑问，将上述报错截图或者复制提交到: https://gitee.com/yulinzhihou/gstlenv/issues 我们会第一时间为您处理！！ ${CEND}"

# ============================================================
# 自动检测服务端目录路径（兼容 tlbb / tlbb2 / tlbbh 等任意目录名）
# 查找规则：在 /tlgame/ 下寻找包含 Server/Config/ServerInfo.ini 的目录
# 结果：自动更新全局变量 TLBB_PATH，无需手动指定
# ============================================================
detect_tlbb_path() {
    local search_root="${TLBB_HOME:-/tlgame}"
    local found_dir=""

    # 如果 .env 里已经指定了 TLBB_PATH 且目录存在，直接使用
    if [ -n "${TLBB_PATH}" ] && [ -f "${TLBB_PATH}/Server/Config/ServerInfo.ini" ]; then
        return 0
    fi

    # 在 /tlgame 下递归查找 Server/Config/ServerInfo.ini（最多 3 层深度）
    while IFS= read -r line; do
        if [ -f "$line" ]; then
            # Server/Config/ServerInfo.ini 的上两级就是服务端根目录
            found_dir=$(dirname "$(dirname "$(dirname "$line")")")
            break
        fi
    done < <(find "${search_root}" -maxdepth 4 -path "*/Server/Config/ServerInfo.ini" 2>/dev/null | head -5)

    if [ -n "${found_dir}" ] && [ -d "${found_dir}" ]; then
        TLBB_PATH="${found_dir}"
        export TLBB_PATH
        return 0
    fi

    # 兜底：如果没找到，使用默认路径
    TLBB_PATH="${search_root}/tlbb"
    export TLBB_PATH
    return 1
}
