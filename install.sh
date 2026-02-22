#!/bin/bash

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Check Root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Lotfan ba dasterasi root ejra konid (sudo -i).${NC}"
   exit 1
fi

# Function: Header
show_header() {
    clear
    echo -e "${BLUE}======================================${NC}"
    echo -e "${GREEN}      HYS TUNNEL MANAGER (v1.0)       ${NC}"
    echo -e "${BLUE}======================================${NC}"
}

# Function: Install Iran (Client)
install_iran() {
    show_header
    echo -e "${YELLOW}Dar hal-e nasb-e pishniaz ha...${NC}"
    apt update && apt install -y wget curl tar net-tools

    read -p "IP Kharej ro vared konid: " remote_ip
    read -p "Password-e Hysteria: " hy_pass
    read -p "Port haye mored nazar (mesle: 8485 2096): " ports

    # 1. udp2raw Service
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

    # 2. Hysteria Config & Service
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

    # 3. Gost Multi-Port Service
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
    echo -e "${GREEN}Nasb tamom shod va tunnel bala amad!${NC}"
    read -p "Enter bezanid baraye bargasht be menu..."
}

# Function: Status
check_status() {
    show_header
    echo -e "${YELLOW}Vaziat-e Service ha:${NC}"
    systemctl status udp2raw-client hy-client gost --no-pager
    read -p "Enter bezanid baraye bargasht be menu..."
}

# Main Menu Logic
while true; do
    show_header
    echo -e "1) Nasb Server (Kharej)"
    echo -e "2) Nasb Client (Iran)"
    echo -e "3) Check Status"
    echo -e "4) Uninstall All"
    echo -e "5) Exit"
    echo -e "${BLUE}--------------------------------------${NC}"
    read -p "Lotfan entekhab konid: " choice

    case $choice in
        1)
            echo "Bakhsh-e Kharej be zoodi ezafe mishavad..."
            sleep 2
            ;;
        2)
            install_iran
            ;;
        3)
            check_status
            ;;
        4)
            systemctl stop udp2raw-client hy-client gost
            systemctl disable udp2raw-client hy-client gost
            rm /etc/systemd/system/gost.service /etc/systemd/system/hy-client.service /etc/systemd/system/udp2raw-client.service
            echo -e "${RED}Service ha pak shodand.${NC}"
            sleep 2
            ;;
        5)
            exit 0
            ;;
        *)
            echo -e "${RED}Gozine eshtebah!${NC}"
            sleep 2
            ;;
    esac
done
