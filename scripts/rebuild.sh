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
# comment: 服务器环境重构，删除容器，重新启动
docker ps --format "{{.Names}}" | grep gsserver >/dev/null
if [ $? -eq 0 ]; then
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

  # 自动检测服务端目录路径
  detect_tlbb_path

  # 备份数据
  setconfig_backup() {
    echo -ne "正在备份版本数据请稍候……\r\n"
    cd /tlgame && tar zcf tlbb-setconfig-backup.tar.gz tlbb &&
      docker exec -d gsmysql /bin/bash /usr/local/bin/gsmysqlBackup.sh
  }

  # 还原数据
  setconfig_restore() {
    echo -ne "正在还原修改参数之前的数据库与版本请稍候……\r\n"
    if [ -f "/tlgame/tlbb-setconfig-backup.tar.gz" ]; then
      cd /tlgame && tar zxf tlbb-setconfig-backup.tar.gz && mv /tlgame/tlbb-setconfig-backup.tar.gz /tlgame/backup/
    fi

    docker exec -d gsmysql /bin/bash /usr/local/bin/gsmysqlRestore.sh

  }

  # mysql 初始化 (宿主侧, 对齐非 Docker 版初始化逻辑)
  init_mysql() {
    if [ -f ${GS_PROJECT}/scripts/mysql_init.sh ]; then
      bash ${GS_PROJECT}/scripts/mysql_init.sh
    else
      # 老逻辑兜底: 镜像内置初始化脚本
      docker exec -d gsmysql /bin/bash /usr/local/bin/init_db.sh
    fi
  }

  while :; do
    echo
    for ((time = 5; time >= 0; time--)); do
      echo -ne "\r在准备正行重构操作！！，剩余 ${CYELLOW}$time${CEND} 秒，可以在计时结束前，按 CTRL+C 退出！\r"
      sleep 1
    done
    echo -ne "\r\n"
    echo -ne "${CYELLOW}正在重构，数据不会清除……${CEND}\r\n"
    #重构前，先备份数据库以及版本数据。
    setconfig_backup &&
    cd ${ROOT_PATH}/${GSDIR} &&
      docker-compose down &&
      rm -rf /tlgame/gsmysql/mysql &&
      rm -rf ${TLBB_PATH}/* &&
      cd ${ROOT_PATH}/${GSDIR} &&
      docker-compose up -d &&
      setconfig_restore &&
      init_mysql
    if [ $? -eq 0 ]; then
      echo -e "${CSUCCESS}环境已经重构成功，请上传服务端到指定位置，然后再开服操作！！可以重新上传服务端进行【untar】【setini】【runtlbb】进行开服操作！！${CEND}"
      exit 0
    else
      echo -e "${GSISSUE}\r\n"
      echo -e "${CRED}环境已经重构失败！可能需要重装系统或者环境了！${CEND}"
      exit 1
    fi
  done
else
  echo -e "${GSISSUE}\r\n"
  echo "${CRED}环境毁坏，需要重新安装或者移除现有的环境重新安装！！！${CEND}"
  exit 1
fi
