#!/bin/bash

# رنگ‌بندی منو (استایل YSGUARD)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# بررسی دسترسی Root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}لطفاً اسکریپت را با دسترسی root اجرا کنید.${NC}"
   exit 1
fi

# منوی اصلی
show_menu() {
    clear
    echo -e "${BLUE}======================================${NC}"
    echo -e "${GREEN}      HY-TUNNEL MANAGER (v1.0)       ${NC}"
    echo -e "${BLUE}======================================${NC}"
    echo -e "1) نصب و پیکربندی سرور (خارج)"
    echo -e "2) نصب و پیکربندی کلاینت (ایران)"
    echo -e "3) مشاهده وضعیت سرویس‌ها"
    echo -e "4) حذف کامل سرویس‌ها"
    echo -e "5) خروج"
    echo -e "${BLUE}--------------------------------------${NC}"
    read -p "انتخاب شما: " choice
}

# تابع نصب ایران (کلاینت + Gost)
install_iran() {
    echo -e "${YELLOW}در حال نصب پیش‌نیازها...${NC}"
    apt update && apt install -y wget curl tar net-tools

    # دریافت اطلاعات
    read -p "آی‌پی سرور خارج: " remote_ip
    read -p "رمز عبور هیستریا: " hy_pass
    read -p "پورت‌های مورد نظر (با فاصله جدا کنید، مثلاً 8485 2096): " ports

    # --- تنظیم سرویس udp2raw ایران ---
    # این باعث میشه بعد از ریست هم udp2raw خودش بالا بیاد
    cat <<EOF > /etc/systemd/system/udp2raw-client.service
[Unit]
Description=udp2raw Client Service
After=network.target

[Service]
ExecStart=/usr/local/bin/udp2raw -c -l 127.0.0.1:4444 -r $remote_ip:8888 -k "password" --raw-mode faketcp
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

    # --- تنظیم سرویس Hysteria کلاینت ---
    cat <<EOF > /root/client.yaml
server: 127.0.0.1:4444
auth: $hy_pass
tls:
  sni: bing.com
  insecure: true
socks5:
  listen: 127.0.0.1:5555
EOF

    cat <<EOF > /etc/systemd/system/hy-client.service
[Unit]
Description=Hysteria Client Service
After=network.target udp2raw-client.service

[Service]
ExecStart=/usr/local/bin/hysteria client -c /root/client.yaml
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

    # --- تنظیم سرویس Gost برای پورت‌های نامنظم ---
    GOST_ARGS=""
    for p in $ports; do
        GOST_ARGS="$GOST_ARGS -L=tcp://:$p/127.0.0.1:$p"
    done

    cat <<EOF > /etc/systemd/system/gost.service
[Unit]
Description=Gost Port Forwarder
After=network.target hy-client.service

[Service]
ExecStart=/usr/local/bin/gost $GOST_ARGS -F=socks5://127.0.0.1:5555
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

    # فعال‌سازی همه سرویس‌ها
    systemctl daemon-reload
    systemctl enable --now udp2raw-client hy-client gost
    echo -e "${GREEN}نصب با موفقیت انجام شد و سرویس‌ها بعد از ریست خودکار اجرا می‌شوند.${NC}"
    read -p "اینتر بزنید..."
}

# اجرای منو
while true; do
    show_menu
    case $choice in
        1) # تابع نصب خارج را اینجا اضافه کن
           ;;
        2) install_iran ;;
        3) systemctl status udp2raw-client hy-client gost ;;
        4) # تابع حذف
           ;;
        5) exit 0 ;;
        *) echo -e "${RED}گزینه نامعتبر!${NC}" ;;
    esac
done
