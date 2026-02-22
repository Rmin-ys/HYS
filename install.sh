#!/bin/bash

# رنگ‌بندی منو
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# توابع کمکی
show_header() {
    clear
    echo -e "${BLUE}======================================${NC}"
    echo -e "${GREEN}      HY-TUNNEL PRO MANAGER (v1.0)    ${NC}"
    echo -e "${BLUE}======================================${NC}"
}

# بهینه‌سازی سیستم
optimize_speed() {
    echo -e "${YELLOW}در حال بهینه‌سازی سرعت (BBR)...${NC}"
    if ! grep -q "net.core.default_qdisc=fq" /etc/sysctl.conf; then
        echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
        echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
        sysctl -p
    fi
}

# نصب باینری‌ها
install_binaries() {
    echo -e "${YELLOW}در حال نصب باینری‌های مورد نیاز...${NC}"
    # Hysteria 2
    wget -q https://github.com/apernet/hysteria/releases/latest/download/hysteria-linux-amd64 -O /usr/local/bin/hysteria
    chmod +x /usr/local/bin/hysteria

    # Gost
    wget -qO- https://github.com/ginuerzh/gost/releases/download/v2.11.5/gost-linux-amd64-2.11.5.gz | gunzip > /usr/local/bin/gost
    chmod +x /usr/local/bin/gost

    # udp2raw (نسخه پیشنهادی)
    # ملاحظه: اینجا باید لینک مستقیم به باینری udp2raw خودت را بگذاری
    # فعلاً فرض بر این است که فایل در مسیر هست یا باید دانلود شود
}

# --- بخش سرور خارج ---
setup_outside() {
    read -p "رمز عبور برای تونل (Password): " hy_pass
    read -p "پورت UDP برای udp2raw (مثلاً 8888): " udp_port

    # کانفیگ هیستریا سرور
    cat <<EOF > /etc/hysteria.yaml
listen: :4444
auth: $hy_pass
tls:
  cert: /root/cert.pem
  key: /root/key.pem
EOF
    # (نکته: باید سرتیفیکیت در مسیر باشد یا Self-signed ساخته شود)

    # سرویس‌دهی
    cat <<EOF > /etc/systemd/system/hy-server.service
[Unit]
After=network.target
[Service]
ExecStart=/usr/local/bin/hysteria server -c /etc/hysteria.yaml
Restart=always
[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable --now hy-server
    echo -e "${GREEN}سرور خارج با موفقیت راه اندازی شد.${NC}"
}

# --- بخش سرور ایران ---
setup_iran() {
    read -p "آی‌پی سرور خارج: " remote_ip
    read -p "رمز عبور تونل (همانی که در خارج زدید): " hy_pass
    read -p "پورت‌های مورد نظر (مثلاً 8485 2096 8080): " ports

    # سرویس udp2raw ایران
    cat <<EOF > /etc/systemd/system/udp2raw-client.service
[Unit]
After=network.target
[Service]
ExecStart=/usr/local/bin/udp2raw -c -l 127.0.0.1:4444 -r $remote_ip:8888 -k "password" --raw-mode faketcp
Restart=always
[Install]
WantedBy=multi-user.target
EOF

    # کانفیگ هیستریا کلاینت (Socks5)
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
After=network.target udp2raw-client.service
[Service]
ExecStart=/usr/local/bin/hysteria client -c /root/client.yaml
Restart=always
[Install]
WantedBy=multi-user.target
EOF

    # سرویس Gost (برای پورت‌های نامنظم)
    GOST_ARGS=""
    for p in $ports; do
        GOST_ARGS="$GOST_ARGS -L=tcp://:$p/127.0.0.1:$p"
    done

    cat <<EOF > /etc/systemd/system/gost.service
[Unit]
After=network.target hy-client.service
[Service]
ExecStart=/usr/local/bin/gost $GOST_ARGS -F=socks5://127.0.0.1:5555
Restart=always
[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable --now udp2raw-client hy-client gost
    echo -e "${GREEN}سرور ایران با موفقیت راه اندازی شد.${NC}"
}

# منوی اصلی
main_menu() {
    show_header
    echo -e "1) نصب و راه اندازی سرور (خارج)"
    echo -e "2) نصب و راه اندازی کلاینت (ایران)"
    echo -e "3) وضعیت سرویس‌ها"
    echo -e "4) حذف کامل"
    echo -e "0) خروج"
    read -p "انتخاب کنید: " opt

    case $opt in
        1) optimize_speed; install_binaries; setup_outside ;;
        2) optimize_speed; install_binaries; setup_iran ;;
        3) systemctl status udp2raw-client hy-client gost hy-server ;;
        4) # کدهای حذف سرویس‌ها
           ;;
        0) exit ;;
    esac
}

main_menu
