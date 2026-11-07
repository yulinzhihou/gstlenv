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
# Date :  2021-07-05
# Notes:  gstlenv for CentOS/RedHat 7+ Debian 10+ and Ubuntu 18+
# comment: 解压tar.gz文件包到指定的目录，并给相应的权限，自动适配任意目录名

# ============================================================
# 自动修复 .env 文件（CRLF 换行符 / 语法错误）
# ============================================================
fix_env_file() {
    local env_file="/root/.gs/.env"
    [ -f "$env_file" ] || return 0

    # 取消不可修改属性，否则 sed 无法写入
    chattr -i "$env_file" 2>/dev/null

    # 检测并转换 CRLF 换行符（行尾 ^M）
    if grep -q $'\r' "$env_file" 2>/dev/null; then
        sed -i 's/\r$//' "$env_file"
    fi

    # 语法检查：source 一次，看是否报错
    local err_output
    err_output=$(bash -c ". $env_file" 2>&1 >/dev/null)
    if [ -n "$err_output" ]; then
        echo -e "${CYELLOW}检测到 .env 文件有语法错误，正在自动修复...${CEND}"
        # 从原始 env.sample 重新复制
        if [ -f "/root/.tlgame/env.sample" ]; then
            \cp -rf /root/.tlgame/env.sample "$env_file"
            # 重新设置不可修改属性
            chattr +i "$env_file" 2>/dev/null
            echo -e "${CGREEN}.env 文件已从 env.sample 恢复${CEND}"
        fi
    fi

    # 重新加载配置
    . "$env_file"
}

# 引入全局参数
if [ -f /root/.gs/.env ]; then
    . /root/.gs/.env
fi
# 颜色代码
if [ -f ./color.sh ]; then
    . ${GS_PROJECT}/scripts/color.sh
else
    . /usr/local/bin/color
fi

# 自动修复 .env 文件（解决 line 64: -e: command not found 等问题）
fix_env_file

# 默认服务端根目录
TLBB_HOME="${TLBB_HOME:-/tlgame}"
TLBB_DEFAULT_PATH="${TLBB_HOME}/tlbb"

# ============================================================
# 解压后自动检测服务端目录名并标准化
# 支持：tlbb / tlbb2 / tlbbh / tlbbhj 等任意目录名
# ============================================================
normalize_tlbb_dir() {
    local target_dir="${TLBB_DEFAULT_PATH}"

    # 如果默认目录已经存在且包含 ServerInfo.ini，直接返回
    if [ -f "${target_dir}/Server/Config/ServerInfo.ini" ]; then
        TLBB_PATH="${target_dir}"
        return 0
    fi

    # 在 /tlgame 下查找包含 Server/Config/ServerInfo.ini 的目录
    local found_dir=""
    while IFS= read -r line; do
        if [ -f "$line" ]; then
            found_dir=$(dirname "$(dirname "$(dirname "$line")")")
            break
        fi
    done < <(find "${TLBB_HOME}" -maxdepth 3 -path "*/Server/Config/ServerInfo.ini" 2>/dev/null | head -5)

    if [ -n "${found_dir}" ] && [ "${found_dir}" != "${target_dir}" ]; then
        # 找到的目录名不是默认的 tlbb，自动重命名为 tlbb
        echo -e "${CYELLOW}检测到服务端目录: ${found_dir}，正在标准化为 ${target_dir} ...${CEND}"
        rm -rf "${target_dir}"
        mv "${found_dir}" "${target_dir}"
    fi

    # 更新 TLBB_PATH 变量
    TLBB_PATH="${target_dir}"

    # 写入 .env 文件，下次直接生效
    if [ -f "/root/.gs/.env" ]; then
        chattr -i /root/.gs/.env 2>/dev/null
        sed -i "s|^TLBB_PATH=.*|TLBB_PATH=${TLBB_PATH}|g" /root/.gs/.env
        chattr +i /root/.gs/.env 2>/dev/null
    fi

    # 验证是否成功
    if [ -f "${TLBB_PATH}/Server/Config/ServerInfo.ini" ]; then
        echo -e "${CGREEN}服务端目录定位成功: ${TLBB_PATH}${CEND}"
        return 0
    else
        echo -e "${CRED}未找到有效的服务端目录（缺少 Server/Config/ServerInfo.ini）${CEND}"
        return 1
    fi
}

if [ -f "/root/tlbb.tar.gz" ]; then
    # 备份旧端
    if [ -d "${TLBB_DEFAULT_PATH}" ]; then
        tar zcf /root/tlgame-$(date +%Y%m%d%H%I%S)${SUFFIX} -C /tlgame tlbb 2>/dev/null
    fi
    rm -rf ${TLBB_DEFAULT_PATH} &&
        tar zxf /root/tlbb.tar.gz -C /tlgame/ >/dev/null 2>&1 &&
        mv /root/tlbb.tar.gz /root/$(date +%Y%m%d%H%I%S)-tlbb.tar.gz 2>/dev/null

    # 自动检测并标准化目录名
    normalize_tlbb_dir

    echo -e "${CSUCCESS}服务端文件【tlbb.tar.gz】已经解压成功！接下来可以执行【 setini 】进行配置文件写入！${CEND}"
    exit 0
elif [ -f "/root/tlbb.zip" ]; then
    # 备份旧端
    if [ -d "${TLBB_DEFAULT_PATH}" ]; then
        tar zcf /root/tlgame-$(date +%Y%m%d%H%I%S)${SUFFIX} -C /tlgame tlbb 2>/dev/null
    fi
    rm -rf ${TLBB_DEFAULT_PATH} &&
        unzip -q /root/tlbb.zip -d /tlgame/ >/dev/null 2>&1 &&
        mv /root/tlbb.zip /root/$(date +%Y%m%d%H%I%S)-tlbb.zip 2>/dev/null

    # 自动检测并标准化目录名
    normalize_tlbb_dir

    echo -e "${CSUCCESS}服务端文件【tlbb.zip】 已经解压成功！，可以执行【 setini 】进行配置文件写入${CEND}"
    exit 0
else
    echo -e "${GSISSUE}\r\n"
    echo -e "${CRED}服务端文件不存在，或者位置上传错误，请上传至 [/root] 目录下面${CEND}"
    exit 1
fi
