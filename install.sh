#!/bin/bash

# --- Colors & Essentials ---
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'
WHITE='\033[1;37m'

TELEGRAM_CONF="/etc/tunnel_telegram.conf"
HEALER_SCRIPT="/usr/local/bin/tunnel_healer.sh"
REPORT_SCRIPT="/usr/local/bin/tunnel_report.sh"
GOST_BIN="/usr/local/bin/gost"
HAPROXY_CONF="/etc/haproxy/haproxy.cfg"

# --- 1. Optimization Functions ---

optimize_system() {
    echo -e "${YELLOW}[*] Applying Kernel Optimizations & BBR...${NC}"
    cat <<EOF > /etc/sysctl.d/99-tunnel.conf
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
net.ipv4.tcp_fastopen=3
net.core.rmem_max=67108864
net.core.wmem_max=67108864
net.core.netdev_max_backlog=10000
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_tw_reuse=1
EOF
    sysctl --system > /dev/null 2>&1
}

apply_qos() {
    IFACE=$(ip route | grep default | awk '{print $5}' | head -n1)
    echo -e "${YELLOW}[*] Setting up Smart QoS on $IFACE...${NC}"
    tc qdisc del dev $IFACE root 2>/dev/null
    tc qdisc add dev $IFACE root fq_codel
}

# --- 2. Port Forwarders (GOST & HAProxy) ---

manage_gost() {
    while true; do
        echo -e "\n${CYAN}>>> GOST Port Forwarder <<<${NC}"
        echo "1) Install/Update GOST"
        echo "2) Add New Port(s)"
        echo "3) Remove Specific Port"
        echo "4) Back"
        read -p "Select [1-4]: " g_opt
        case $g_opt in
            1) curl -L https://github.com/ginuerzh/gost/releases/download/v2.11.1/gost-linux-amd64-2.11.1.gz | gunzip > $GOST_BIN && chmod +x $GOST_BIN && echo -e "${GREEN}✔ GOST installed.${NC}" ;;
            2) [ ! -f $GOST_BIN ] && echo -e "${RED}✘ Install GOST first!${NC}" && continue
               read -p "Enter Port(s) (e.g. 80,443): " PORTS; IFS=',' read -ra ADDR <<< "$PORTS"
               for port in "${ADDR[@]}"; do
                   cat <<EOF > /etc/systemd/system/gost-$port.service
[Unit]
Description=GOST Forward Port $port
After=network.target tunnel.service
[Service]
ExecStart=$GOST_BIN -L tcp://:$port/10.0.0.1:$port -L udp://:$port/10.0.0.1:$port
Restart=always
[Install]
WantedBy=multi-user.target
EOF
                   systemctl daemon-reload && systemctl enable --now gost-$port
               done; echo -e "${GREEN}✔ Ports forwarded via GOST.${NC}" ;;
            3) read -p "Port: " R_PORT; systemctl stop gost-$R_PORT 2>/dev/null; systemctl disable gost-$R_PORT 2>/dev/null; rm -f /etc/systemd/system/gost-$R_PORT.service; systemctl daemon-reload; echo -e "${GREEN}✔ Port $R_PORT removed.${NC}" ;;
            4) break ;;
        esac
    done
}

manage_haproxy() {
    while true; do
        echo -e "\n${CYAN}>>> HAProxy Port Forwarder <<<${NC}"
        echo "1) Install HAProxy"
        echo "2) Add New Port(s)"
        echo "3) Remove Specific Port"
        echo "4) Back"
        read -p "Select [1-4]: " h_opt
        case $h_opt in
            1) apt update && apt install haproxy -y && systemctl enable haproxy; echo -e "${GREEN}✔ HAProxy installed.${NC}" ;;
            2) read -p "Enter Port(s): " PORTS; IFS=',' read -ra ADDR <<< "$PORTS"
               for port in "${ADDR[@]}"; do
                   if ! grep -q "listen forward-$port" $HAPROXY_CONF; then
                       echo -e "listen forward-$port\n    bind :$port\n    mode tcp\n    server srv1 10.0.0.1:$port" >> $HAPROXY_CONF
                   fi
               done
               systemctl restart haproxy && echo -e "${GREEN}✔ Ports added to HAProxy.${NC}" ;;
            3) read -p "Port to remove: " R_PORT; sed -i "/listen forward-$R_PORT/,+3d" $HAPROXY_CONF; systemctl restart haproxy; echo -e "${GREEN}✔ Port removed.${NC}" ;;
            4) break ;;
        esac
    done
}

setup_port_forward() {
    echo -e "\n${CYAN}--- Port Forwarding Menu ---${NC}"
    echo "1) GOST (TCP/UDP Support)"
    echo "2) HAProxy (TCP Only)"
    echo "3) Global Forwarding Reset (Clean All)"
    echo "4) Back"
    read -p "Select: " tool
    case $tool in
        1) manage_gost ;;
        2) manage_haproxy ;;
        3) systemctl stop gost-* 2>/dev/null; rm -f /etc/systemd/system/gost-*.service; 
           [ -f $HAPROXY_CONF ] && echo "" > $HAPROXY_CONF && systemctl restart haproxy; 
           systemctl daemon-reload; echo -e "${RED}✔ All forwards cleared.${NC}" ;;
        4) return ;;
    esac
}

# --- 3. Telegram & Healer ---

setup_telegram() {
    clear
    echo -e "\n${CYAN}--- Telegram Bot Configuration ---${NC}"
    read -p "Enter Bot Token: " BTN; BTN=$(echo $BTN | sed 's/\$//g')
    read -p "Enter Chat ID: " CID; CID=$(echo $CID | sed 's/\$//g')
    
    echo -e "\n${YELLOW}Where is this server located?${NC}"
    echo "1) Outside Iran (Direct Connection)"
    echo "2) Inside Iran (Needs Cloudflare Worker Proxy)"
    read -p "Select [1-2]: " loc_opt

    if [ "$loc_opt" == "2" ]; then
        echo -e "\n${WHITE}Enter Worker URL (e.g., bot.venuseco.ir or bot.ir:8080):${NC}"
        read -p "URL: " W_URL
        W_URL=$(echo $W_URL | sed 's|https://||g;s|http://||g;s|/||g')
        
        echo -e "${YELLOW}Use Secure HTTPS? (y/n) [Recommended 'n' for .ir]:${NC}"
        read -p "Selection: " ssl_choice
        [[ "$ssl_choice" == "y" || "$ssl_choice" == "Y" ]] && TG_BASE="https://$W_URL" || TG_BASE="http://$W_URL"
    else
        TG_BASE="https://api.telegram.org"
    fi

    echo "TOKEN=$BTN" > $TELEGRAM_CONF
    echo "CHATID=$CID" >> $TELEGRAM_CONF
    echo "TG_URL=$TG_BASE" >> $TELEGRAM_CONF

    echo -e "\n${YELLOW}[*] Sending test message to $TG_BASE ...${NC}"
    RESULT=$(curl -sk --connect-timeout 10 -X POST "$TG_BASE/bot$BTN/sendMessage" -d "chat_id=$CID" -d "text=✅ MASTER TUNNEL PRO Connected via $TG_BASE")

    [[ $RESULT == *"ok\":true"* ]] && echo -e "${GREEN}✔ Linked!${NC}" || echo -e "${RED}❌ Failed: $RESULT${NC}"
    read -p "Press Enter..."
}

send_daily_report() {
    while true; do
        clear
        echo -e "${CYAN}--- Daily Traffic Report Settings ---${NC}"
        echo "1) Send Report NOW (Instant)"
        echo "2) Set/Change Auto-Report Time (Default 00:00)"
        echo "3) Disable Daily Report"
        echo "4) Back"
        read -p "Select [1-4]: " r_opt

        case $r_opt in
            1)
                echo -e "${YELLOW}[*] Collecting data and sending...${NC}"
                [ -f $TELEGRAM_CONF ] && source $TELEGRAM_CONF
                if [ -z "$TOKEN" ]; then
                    echo -e "${RED}❌ Telegram not configured!${NC}"
                else
                    RC=$(cat /etc/tunnel_reset_count 2>/dev/null || echo 0)
                    S=$(wg show wg0 transfer 2>/dev/null)
                    CD=$(echo $S | awk '{print $2}' | sed 's/[^0-9]//g'); CU=$(echo $S | awk '{print $5}' | sed 's/[^0-9]//g')
                    TD=$(( $(cat /etc/total_down 2>/dev/null || echo 0) + ${CD:-0} )); TU=$(( $(cat /etc/total_up 2>/dev/null || echo 0) + ${CU:-0} ))
                    MSG="📊 *Manual Traffic Report*%0A🖥 *Host:* $(hostname)%0A🔄 *Resets:* $RC%0A📥 *Total Down:* $((TD/1048576)) MB%0A📤 *Total Up:* $((TU/1048576)) MB"
                    curl -sk -X POST "$TG_URL/bot$TOKEN/sendMessage" -d "chat_id=$CHATID" -d "text=$MSG" -d "parse_mode=Markdown" >/dev/null 2>&1
                    echo -e "${GREEN}✔ Report sent!${NC}"
                fi
                sleep 2 ;;
            2)
                read -p "Enter Time (HH:MM): " R_TIME
                if [[ $R_TIME =~ ^([01]?[0-9]|2[0-3]):[0-5][0-9]$ ]]; then
                    sed -i "s/== \"[0-9]\{2\}:[0-9]\{2\}\"/== \"$R_TIME\"/g" $HEALER_SCRIPT
                    echo -e "${GREEN}✔ Time updated to $R_TIME.${NC}"
                else echo -e "${RED}❌ Invalid format!${NC}"; fi
                sleep 2 ;;
            3)
                sed -i "s/== \"[0-9]\{2\}:[0-9]\{2\}\"/== \"OFF\"/g" $HEALER_SCRIPT
                echo -e "${YELLOW}
