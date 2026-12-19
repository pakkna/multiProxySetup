#!/usr/bin/env bash
set -Eeuo pipefail

# ============================================================
# SQUID HTTP PROXY - HIGH PERFORMANCE MULTI-IP SETUP
# Ubuntu 24.04 (Squid 6.x)
#
# Features:
#   - Auto-detects all global IPv4 addresses on the server
#   - 1 Port per IP (Port -> Outgoing IP mapping via tcp_outgoing_address)
#   - High concurrency & extended timeouts for slow APIs
#   - Zero disk logging & zero cache for maximum speed
#   - Daily 5:00 AM BD Time (BST) auto-restart
#   - Automatic HTTP connectivity & outgoing IP verification
# ============================================================

USERNAME="${1:-${SQUID_USER:-}}"
PASSWORD="${2:-${SQUID_PASS:-}}"

START_PORT=6154
DEFAULT_PROXY_COUNT=15

# ------------------------------------------------------------
# Resource & Limits
# ------------------------------------------------------------
NOFILE_LIMIT=65536
TASKS_MAX=2048

CONFIG_DIR="/etc/squid"
CONFIG_FILE="/etc/squid/squid.conf"
PASSWD_FILE="/etc/squid/passwd"

# ------------------------------------------------------------
# Output helpers
# ------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info() { echo -e "${CYAN}[INFO]${NC} $1"; }
ok()   { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
die()  { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ============================================================
# ROOT CHECK
# ============================================================
if [[ "${EUID}" -ne 0 ]]; then
    die "Run this script as root."
fi

echo
echo "============================================================"
echo "       SQUID HTTP PROXY MULTI-IP INSTALLER"
echo "============================================================"
echo

# ============================================================
# DYNAMIC PROXY CREDENTIALS INPUT
# ============================================================
if [[ -z "${USERNAME}" ]]; then
    while true; do
        read -rp "Enter Proxy Username: " USERNAME
        USERNAME="${USERNAME// /}"
        if [[ -n "${USERNAME}" ]]; then
            break
        fi
        warn "Username cannot be empty."
    done
fi

if [[ -z "${PASSWORD}" ]]; then
    while true; do
        read -rp "Enter Proxy Password: " PASSWORD
        if [[ -n "${PASSWORD}" ]]; then
            break
        fi
        warn "Password cannot be empty."
    done
fi

echo "Using Proxy Auth : ${USERNAME} / ********"
echo

# ============================================================
# DETECT GLOBAL IPv4 ADDRESSES
# ============================================================
info "Detecting global IPv4 addresses..."

mapfile -t DETECTED_IPS < <(
    ip -4 -o addr show scope global |
    awk '{print $4}' |
    cut -d/ -f1 |
    grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'
)

mapfile -t UNIQUE_IPS < <(
    printf '%s\n' "${DETECTED_IPS[@]}" |
    awk '!seen[$0]++'
)

if [[ "${#UNIQUE_IPS[@]}" -eq 0 ]]; then
    die "No global IPv4 addresses detected on this server."
fi

PROXY_COUNT="${#UNIQUE_IPS[@]}"
if [[ "${PROXY_COUNT}" -gt "${DEFAULT_PROXY_COUNT}" ]]; then
    PROXY_COUNT="${DEFAULT_PROXY_COUNT}"
fi

IPS=("${UNIQUE_IPS[@]:0:${PROXY_COUNT}}")

echo "Detected IPs     : ${#UNIQUE_IPS[@]}"
echo "Proxies to setup : ${PROXY_COUNT}"
echo "Port range       : ${START_PORT}-$((START_PORT + PROXY_COUNT - 1))"
echo

# ============================================================
# INSTALL SQUID & APACHE2-UTILS (FOR HTPASSWD)
# ============================================================
info "Installing Squid and dependencies (this takes ~30s)..."

export DEBIAN_FRONTEND=noninteractive

# Free stuck background apt / unattended-upgrades locks if present
release_apt_locks() {
    local wait_count=0
    while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 || fuser /var/lib/apt/lists/lock >/dev/null 2>&1 || fuser /var/lib/dpkg/lock >/dev/null 2>&1; do
        if (( wait_count >= 10 )); then
            warn "Apt lock held for too long. Stopping background updater & clearing stale locks..."
            systemctl stop unattended-upgrades apt-daily.service apt-daily-upgrade.service 2>/dev/null || true
            killall -9 apt apt-get dpkg unattended-upgrade 2>/dev/null || true
            rm -f /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/lib/apt/lists/lock /var/cache/apt/archives/lock 2>/dev/null || true
            dpkg --configure -a 2>/dev/null || true
            break
        fi
        info "Waiting for background apt / package manager to release lock ($(( (10 - wait_count) * 2 ))s left)..."
        sleep 2
        ((wait_count++))
    done
}

release_apt_locks
apt-get update -y
apt-get install -y --no-install-recommends squid apache2-utils curl iproute2

ok "Squid and tools installed."

# Enable non-local bind
sysctl -w net.ipv4.ip_nonlocal_bind=1 >/dev/null 2>&1 || true
if ! grep -q "net.ipv4.ip_nonlocal_bind" /etc/sysctl.conf 2>/dev/null; then
    echo "net.ipv4.ip_nonlocal_bind = 1" >> /etc/sysctl.conf
fi

# ============================================================
# CREATE AUTH USER
# ============================================================
info "Creating Squid authentication credentials..."

mkdir -p "${CONFIG_DIR}"
htpasswd -b -c "${PASSWD_FILE}" "${USERNAME}" "${PASSWORD}" >/dev/null 2>&1
chmod 640 "${PASSWD_FILE}"
chown root:proxy "${PASSWD_FILE}" 2>/dev/null || chown root:squid "${PASSWD_FILE}" 2>/dev/null || true

ok "Authentication configured for user: ${USERNAME}"

# ============================================================
# GENERATE OPTIMIZED SQUID CONFIGURATION
# ============================================================
info "Generating Squid configuration..."

AUTH_PROGRAM="/usr/lib/squid/basic_ncsa_auth"
if [[ ! -f "${AUTH_PROGRAM}" ]]; then
    FOUND_AUTH=$(find /usr/lib* -name basic_ncsa_auth 2>/dev/null | head -n 1)
    if [[ -n "${FOUND_AUTH}" ]]; then
        AUTH_PROGRAM="${FOUND_AUTH}"
    fi
fi

cat > "${CONFIG_FILE}" <<SQUID_HEADER
# ============================================================
# SQUID PROXY - MULTI-IP HIGH RELIABILITY CONFIG
# ============================================================

visible_hostname api-proxy
max_filedescriptors ${NOFILE_LIMIT}
workers 1

# ------------------------------------------------------------
# LISTEN PORTS
# ------------------------------------------------------------
SQUID_HEADER

for ((i=0; i<PROXY_COUNT; i++)); do
    PORT=$((START_PORT + i))
    echo "http_port ${PORT}" >> "${CONFIG_FILE}"
done

cat >> "${CONFIG_FILE}" <<SQUID_AUTH

# ------------------------------------------------------------
# AUTHENTICATION
# ------------------------------------------------------------
auth_param basic program ${AUTH_PROGRAM} ${PASSWD_FILE}
auth_param basic realm API-Proxy
auth_param basic children 40 startup=10 idle=10
auth_param basic credentialsttl 24 hours
auth_param basic casesensitive on

acl auth_users proxy_auth REQUIRED

# ------------------------------------------------------------
# PORT -> OUTGOING IP MAPPING
# ------------------------------------------------------------
SQUID_AUTH

for ((i=0; i<PROXY_COUNT; i++)); do
    PORT=$((START_PORT + i))
    IP="${IPS[$i]}"
    echo "acl port${PORT} localport ${PORT}" >> "${CONFIG_FILE}"
    echo "tcp_outgoing_address ${IP} port${PORT}" >> "${CONFIG_FILE}"
done

cat >> "${CONFIG_FILE}" <<SQUID_BODY

# ------------------------------------------------------------
# ACCESS CONTROL
# ------------------------------------------------------------
http_access allow auth_users
http_access deny all

# ------------------------------------------------------------
# EXTENDED TIMEOUTS FOR SLOW APIS (BROWSER-LIKE 5 MIN WAIT)
# ------------------------------------------------------------
connect_timeout 20 seconds
forward_timeout 300 seconds
read_timeout 300 seconds
request_timeout 300 seconds
shutdown_lifetime 3 seconds

# ------------------------------------------------------------
# PERSISTENT TCP KEEP-ALIVE
# ------------------------------------------------------------
client_persistent_connections on
server_persistent_connections on
client_idle_pconn_timeout 300 seconds
server_idle_pconn_timeout 300 seconds
pconn_timeout 300 seconds

pipeline_prefetch off
half_closed_clients off
quick_abort_min 0 KB
quick_abort_max 0 KB

# ------------------------------------------------------------
# FAST DNS RESOLUTION
# ------------------------------------------------------------
dns_nameservers 1.1.1.1 8.8.8.8
dns_timeout 3 seconds
positive_dns_ttl 5 minutes
negative_dns_ttl 10 seconds
dns_v4_first on

# ------------------------------------------------------------
# CACHE OFF & ZERO DISK LOGGING
# ------------------------------------------------------------
cache deny all
cache_mem 0 MB
memory_pools off
client_db off
collapsed_forwarding off

access_log none
cache_log /dev/null
cache_store_log none
logfile_rotate 0

# ------------------------------------------------------------
# ANONYMITY / CLEAN HEADERS
# ------------------------------------------------------------
forwarded_for delete
via off

request_header_access X-Forwarded-For deny all
request_header_access Via deny all
request_header_access all allow all
reply_header_access all allow all
SQUID_BODY

chmod 644 "${CONFIG_FILE}"
ok "Squid configuration written."

info "Configuring systemd service limits..."

SERVICE_OVERRIDE_DIR="/etc/systemd/system/squid.service.d"
mkdir -p "${SERVICE_OVERRIDE_DIR}"
cat > "${SERVICE_OVERRIDE_DIR}/override.conf" <<OVERRIDE_EOF
[Service]
LimitNOFILE=${NOFILE_LIMIT}
TasksMax=${TASKS_MAX}
Restart=on-failure
RestartSec=3
OVERRIDE_EOF

systemctl daemon-reload

info "Configuring daily auto-restart at 5:00 AM BD Time..."

CRON_FILE="/etc/cron.d/squid-restart"
cat > "${CRON_FILE}" <<CRON_EOF
CRON_TZ=Asia/Dhaka
0 5 * * * root /usr/bin/systemctl restart squid.service >/dev/null 2>&1
CRON_EOF
chmod 644 "${CRON_FILE}"

ok "Daily 5:00 AM BST auto-restart scheduled."

# ============================================================
# START / RESTART SQUID
# ============================================================
info "Starting Squid service..."

systemctl enable squid >/dev/null 2>&1
systemctl restart squid

sleep 2

if systemctl is-active --quiet squid; then
    ok "Squid service is active and running."
else
    die "Squid failed to start. Check: journalctl -u squid -n 50"
fi

# ============================================================
# VERIFY PORTS
# ============================================================
echo
info "Checking listening ports..."

PORT_FAILURE=0
for ((i=0; i<PROXY_COUNT; i++)); do
    PORT=$((START_PORT + i))
    if ss -lnt | awk '{print $4}' | grep -qE ":${PORT}$"; then
        echo -e "${GREEN}OPEN${NC}   ${PORT} -> ${IPS[$i]}"
    else
        echo -e "${RED}FAIL${NC}   ${PORT} -> ${IPS[$i]}"
        PORT_FAILURE=1
    fi
done

# ============================================================
# LOCAL CONNECTIVITY TEST
# ============================================================
echo
info "Testing HTTP proxy connectivity & Outgoing IP..."
echo

TEST_FAILURE=0
for ((i=0; i<PROXY_COUNT; i++)); do
    PORT=$((START_PORT + i))
    EXPECTED_IP="${IPS[$i]}"

    printf "%-5s -> %-15s : " "${PORT}" "${EXPECTED_IP}"

    RESULT=$(
        curl \
            --silent \
            --show-error \
            -x "http://${USERNAME}:${PASSWORD}@127.0.0.1:${PORT}" \
            --connect-timeout 8 \
            --max-time 15 \
            https://api.ipify.org \
            2>/dev/null
    ) || RESULT="FAILED"

    if [[ "${RESULT}" == "${EXPECTED_IP}" ]]; then
        echo -e "${GREEN}PASS (Matches Outgoing IP)${NC}"
    elif [[ "${RESULT}" == "FAILED" ]]; then
        echo -e "${RED}FAILED${NC}"
        TEST_FAILURE=1
    else
        echo -e "${YELLOW}RETURNED ${RESULT}${NC}"
    fi
done

# ============================================================
# SUMMARY LIST
# ============================================================
echo
echo "============================================================"
echo "FINAL PROXY LIST"
echo "============================================================"
printf "%-8s %-18s %-15s %-15s %-8s\n" "PORT" "IP" "USER" "PASSWORD" "TYPE"
echo "------------------------------------------------------------"
for ((i=0; i<PROXY_COUNT; i++)); do
    PORT=$((START_PORT + i))
    printf "%-8s %-18s %-15s %-15s %-8s\n" \
        "${PORT}" \
        "${IPS[$i]}" \
        "${USERNAME}" \
        "${PASSWORD}" \
        "http"
done
echo "============================================================"
echo

if [[ "${PORT_FAILURE}" -eq 0 && "${TEST_FAILURE}" -eq 0 ]]; then
    ok "ALL PROXIES CONFIGURED AND TESTED SUCCESSFULLY!"
else
    warn "Squid started, but some outgoing IP tests failed. Verify network routing."
fi
