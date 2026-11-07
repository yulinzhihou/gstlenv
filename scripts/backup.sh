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
# Date :  2021-07-18
# Notes:  gstlenv for CentOS/RedHat 7+ Debian 10+ and Ubuntu 18+
# comment: 手动执行备份数据库功能和打包服务端
# 颜色代码
docker ps --format "{{.Names}}" | grep gsserver >/dev/null
TIME="[$(date +%Y_%m_%d_%H_%M_%S)]"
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

  FILENAME="$(date +%Y-%m-%d)"
  FILEPATH="/tlgame/backup/"
  LOG_FILE="backup-${FILENAME}.log"

  # 检测
  if [ ! -d ${FILEPATH} ]; then
    mkdir -p ${FILEPATH}
  fi

  backup_tlbb() {
    #rm -rf /tlgame/tlbb/Server/Log
    echo -e "${CYELLOW}正在备份服务端版本目录，请稍等……${CEND}\r\n"
    #备份服务端
    cd /tlgame && tar zcf tlbb-${FILENAME}.tar.gz tlbb &&
      mv tlbb-*.tar.gz ${FILEPATH}
    #判断是否备份成功
    if [ $? -eq 0 ]; then
      echo -ne "${CSUCCESS}$(date '+%Y-%m-%d-%H-%M-%S')\ttlbb-${FILENAME}.tar.gz\t备份成功 ！！！${CEND}\r\n" | tee -a ${FILEPATH}${LOG_FILE}
    else
      echo -ne "${CRED}$(date '+%Y-%m-%d-%H-%M-%S')\ttlbb-${FILENAME}.tar.gz\t备份失败${CEND}\r\n" | tee -a ${FILEPATH}${LOG_FILE}
    fi
  }

  backup_mysql() {
    echo -e "${CYELLOW}正在备份数据库，请稍等……${CEND}\r\n"
    docker exec -it gsmysql /bin/bash /usr/local/bin/gsmysqlBackup.sh
  }

  # 根据输入判断备份类型
  if [ $# -eq 0 ]; then
    while :; do
      echo
      echo -e "${CYELLOW}请选择需要备份的类型，0=备份版本+数据库，1=只备份版本，2=只备份数据库。默认为[0]备份所有.备份目录[/tlgame/backup]${CEND}"
      read -e -p "${CYELLOW}请输入[0]=备份版本+数据库,[1]=只备份版本,[2]=只备份数据库[0、1、2](默认: 0):${CEND} " IS_MODIFY
      IS_MODIFY=${IS_MODIFY:-'0'}
      case ${IS_MODIFY} in
      0)
        backup_tlbb &&
          backup_mysql
        break
        ;;
      1)
        backup_tlbb
        break
        ;;
      2)
        backup_mysql
        break
        ;;
      *)
        echo -e "${CWARNING}输入错误! 请输入 0-2 ${CEND}"
        break
        ;;
      esac
    done
  else
    if [ $1 == 'all' ] || [ $1 -eq 0 ]; then
      backup_tlbb && backup_mysql
    elif [ $1 -eq 1 ]; then
      backup_tlbb
    elif [ $1 -eq 2 ]; then
      backup_mysql
    else
      echo -e "${CRED}${TIME}参数错误！backup 后面跟 all,0,1,2这4个参数中的任意一个${CEND}" | tee -a ${GS_PROJECT}/gs.log
      exit 1
    fi

  fi

  if [ $? -eq 0 ]; then
    echo -e "${CSUCCESS}${TIME}已经成功备份完成，备份文件在 [/tlgame/backup] 目录下${CEND}" | tee -a ${GS_PROJECT}/gs.log
    exit 0
  else
    echo -e "${GSISSUE}\r\n"
    echo -e "${CRED}${TIME}备份失败！${CEND}" | tee -a ${GS_PROJECT}/gs.log
    exit 1
  fi
else
  echo -e "${GSISSUE}\r\n"
  echo -e "${CRED}${TIME}环境毁坏，需要重新安装或者移除现有的环境重新安装！！！${CEND}" | tee -a ${GS_PROJECT}/gs.log
  exit 1
fi
