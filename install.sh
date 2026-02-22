#!/bin/bash

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

show_menu() {
    clear
    echo -e "${BLUE}======================================${NC}"
    echo -e "${GREEN}      HY-TUNNEL MANAGER (v1.0)       ${NC}"
    echo -e "${BLUE}======================================${NC}"
    echo -e "1) Nasb Server (KHAREJ)"
    echo -e "2) Nasb Client (IRAN)"
    echo -e "3) Check Status (Vaziat)"
    echo -e "4) Hazf Service (Uninstall)"
    echo -e "5) Exit (Khorooj)"
    echo -e "${BLUE}--------------------------------------${NC}"
    read -p "Lotfan entekhab konid [1-5]: " choice
}

install_iran() {
    echo -e "${YELLOW}Dar hal-e nasb-e pishniaz ha...${NC}"
    apt update && apt install -y wget curl tar net-tools

    read -p "IP Kharej ro vared konid: " remote_ip
    read -p "Password-e Hysteria: " hy_pass
    read -p "Port haye mored nazar (ba fasele, mesle: 8485 2096): " ports

    # 1. Setup udp2raw Client Service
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

    # 2. Setup Hysteria Client Config
    cat <<EOF > /root/client.yaml
server: 127.0.0.1:4444
auth: $hy_pass
tls:
  sni: bing.com
  insecure: true
socks5:
  listen: 127.0.0.1:5555
EOF

    # 3. Setup Hysteria Client Service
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

    # 4. Setup Gost Service (Multi-Port)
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

    systemctl daemon-reload
    systemctl enable --now udp2raw-client hy-client gost
    echo -e "${GREEN}Nasb tamom shod! Tunnel ba movafaghiat bala amad.${NC}"
    read -p "Enter bezanid baraye bargasht be menu..."
}

# Inja Baghiye Tavabe (nasb kharej, status, etc) ezafe mishan...

while true; do
    show_menu
    case $choice in
        1) # install_kharej (Logic-e server) ;;
        2) install_iran ;;
        3) systemctl status udp2raw-client hy-client gost ;;
        4) # uninstall_logic ;;
        5) exit 0 ;;
        *) echo -e "${RED}Gozine eshtebah!${NC}" ; sleep 2 ;;
    esac
done
