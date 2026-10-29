#!/usr/bin/env bash
# 设置字符编码，确保中文正常显示
# 尝试设置 locale，如果失败则静默处理（不显示警告）
{
    export LANG=C.UTF-8 2>/dev/null || export LANG=en_US.UTF-8 2>/dev/null || export LANG=POSIX 2>/dev/null || true
    export LC_ALL=C.UTF-8 2>/dev/null || export LC_ALL=en_US.UTF-8 2>/dev/null || export LC_ALL=POSIX 2>/dev/null || true
} 2>/dev/null
# Author: yulinzhihou <yulinzhihou@gmail.com>
# Project: https://github.com/yulinzhihou/gstlenv.git
# Date :  2026-10-29
# Notes:  宿主侧 MySQL 数据库初始化 (Docker 版)
#         对齐非 Docker 版 gstlenv_non_docker 的初始化逻辑 (src/modules/rhel/install.sh rhel_setup_db):
#         等待就绪 -> 卸载 validate_password(仅 MySQL 8) -> native 认证(root/gs) ->
#         建库(tlbbdb/web/gs_gmtools) -> 导入基线 SQL -> 校验表数
# 用法:   mysql_init   (自动识别 gsmysql 镜像版本, 幂等, 可重复执行)
# comment: 初始化数据库 (容器/镜像初始化失败时可重复执行修复)

if [ -f /root/.gs/.env ]; then
    . /root/.gs/.env
fi
if [ -f /usr/local/bin/color ]; then
    . /usr/local/bin/color
fi

# 基线 SQL 目录 (仓库内置 sql/, install.sh 部署到 ${GS_PROJECT}=/root/.tlgame)
SQL_DIR="${GS_PROJECT:-/root/.tlgame}/sql"
[ -d "$SQL_DIR" ] || SQL_DIR="/tlgame/sql"

# 等待 gsmysql 容器就绪
wait_mysql_ready() {
    echo -ne "${CYELLOW}正在等待数据库容器就绪"
    for i in $(seq 1 60); do
        if docker exec gsmysql mysqladmin ping >/dev/null 2>&1; then
            echo -e " ${CSUCCESS}数据库已就绪 ${CEND}"
            return 0
        fi
        echo -ne "."
        sleep 2
    done
    echo -e "${CRED}数据库容器等待超时，请检查 gsmysql 容器状态 ${CEND}"
    return 1
}

# 目标库表数量
db_table_count() {
    docker exec gsmysql mysql -uroot -p"${TL_MYSQL_PASSWORD}" -N -e \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$1';" 2>/dev/null | tr -d ' \n'
}

# 建库 + 账号授权
create_databases() {
    local is_mysql8="$1"
    if [ "$is_mysql8" = "1" ]; then
        # MySQL 8.0: 卸载密码强度组件 + 强制 native 认证 (兼容 ODBC 3.51/老驱动)
        docker exec gsmysql mysql -uroot -p"${TL_MYSQL_PASSWORD}" -e \
            "UNINSTALL COMPONENT 'file://component_validate_password';" >/dev/null 2>&1 || true
        docker exec gsmysql mysql -uroot -e \
            "UNINSTALL COMPONENT 'file://component_validate_password';" >/dev/null 2>&1 || true
        docker exec gsmysql mysql -uroot -p"${TL_MYSQL_PASSWORD}" -e "
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
ALTER USER 'root'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
CREATE USER IF NOT EXISTS '${TL_MYSQL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
ALTER USER '${TL_MYSQL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
GRANT ALL PRIVILEGES ON *.* TO '${TL_MYSQL_USER}'@'%' WITH GRANT OPTION;
CREATE DATABASE IF NOT EXISTS tlbbdb CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS web CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS gs_gmtools CHARACTER SET utf8;
FLUSH PRIVILEGES;" >/dev/null 2>&1 || \
        docker exec gsmysql mysql -uroot -e "
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
ALTER USER 'root'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
CREATE USER IF NOT EXISTS '${TL_MYSQL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
ALTER USER '${TL_MYSQL_USER}'@'%' IDENTIFIED WITH mysql_native_password BY '${TL_MYSQL_PASSWORD}';
GRANT ALL PRIVILEGES ON *.* TO '${TL_MYSQL_USER}'@'%' WITH GRANT OPTION;
CREATE DATABASE IF NOT EXISTS tlbbdb CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS web CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS gs_gmtools CHARACTER SET utf8;
FLUSH PRIVILEGES;" >/dev/null 2>&1
    else
        # 老版本 (5.1/5.7): GRANT 方式建号建库 (兼容 5.1 无 CREATE USER IF NOT EXISTS)
        docker exec gsmysql mysql -uroot -p"${TL_MYSQL_PASSWORD}" -e "
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' IDENTIFIED BY '${TL_MYSQL_PASSWORD}' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO '${TL_MYSQL_USER}'@'%' IDENTIFIED BY '${TL_MYSQL_PASSWORD}' WITH GRANT OPTION;
CREATE DATABASE IF NOT EXISTS tlbbdb CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS web CHARACTER SET utf8;
CREATE DATABASE IF NOT EXISTS gs_gmtools CHARACTER SET utf8;
FLUSH PRIVILEGES;" >/dev/null 2>&1 || true
    fi
}

# 导入基线 SQL (仅当目标库无表时执行, 幂等)
import_sql() {
    local db="$1" file="$2"
    if [ ! -f "$file" ]; then
        echo -e "${CYELLOW}未找到基线 SQL: $file, 跳过导入 ${CEND}"
        return 0
    fi
    local count
    count=$(db_table_count "$db")
    if [ "${count:-0}" -gt 0 ]; then
        echo -e "${CYELLOW}${db} 库已有 ${count} 张表, 跳过导入 (如需重置请执行【reset】) ${CEND}"
        return 0
    fi
    echo -ne "${CYELLOW}正在导入 ${db} 基线数据..."
    if docker exec -i gsmysql mysql -uroot -p"${TL_MYSQL_PASSWORD}" "$db" <"$file" >/dev/null 2>&1; then
        local after
        after=$(db_table_count "$db")
        echo -e " ${CSUCCESS}${db} 导入完成 (${after} 张表) ${CEND}"
    else
        echo -e "${CRED}${db} 导入失败, 请检查 SQL 文件与数据库状态 ${CEND}"
    fi
}

# 主流程
docker ps --format "{{.Names}}" | grep gsmysql >/dev/null || {
    echo -e "${CRED}gsmysql 容器不存在, 请先执行【 gstl 】创建环境 ${CEND}"
    exit 1
}
wait_mysql_ready || exit 1

# 识别 MySQL 版本 (8.0 镜像)
if docker inspect --format '{{.Config.Image}}' gsmysql 2>/dev/null | grep -q "mysql80"; then
    echo -e "${CYELLOW}检测到 MySQL 8.0 环境, 执行 8.0 初始化 (native 认证 + 建库导入) ${CEND}"
    create_databases 1
else
    echo -e "${CYELLOW}检测到 MySQL 5.x 环境, 先尝试镜像内置初始化, 再执行建库导入 ${CEND}"
    # 老版本优先使用镜像内置初始化脚本 (原逻辑)
    docker exec gsmysql /bin/bash -c '[ -f /usr/local/bin/init_db.sh ] && /bin/bash /usr/local/bin/init_db.sh' >/dev/null 2>&1 || true
    create_databases 0
fi

import_sql tlbbdb "$SQL_DIR/tlbbdb.sql"
import_sql web "$SQL_DIR/web.sql"

echo -e "${CSUCCESS}数据库初始化完成! tlbbdb=$(db_table_count tlbbdb) 张表, web=$(db_table_count web) 张表 ${CEND}"
exit 0