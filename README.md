# Multi-IP Squid HTTP Proxy Setup Guide

High-performance multi-IP Squid proxy installer for **Ubuntu 24.04 (Squid 6.x)** using `multi-ip-squid-setup.sh`.

## Features
- Auto-detects all global IPv4 addresses on the server (default up to 15 proxies, starting at port `6154`).
- 1 dedicated port per outgoing IP (`tcp_outgoing_address`).
- Dynamic interactive **Username & Password** prompt (or CLI/env override).
- Browser-like **5-minute (`300s`) timeouts** (`forward_timeout`, `read_timeout`, `request_timeout`, `pconn_timeout`) for slow/busy API uploads.
- High concurrency (`NOFILE_LIMIT=65536`, `auth_param basic children 40`).
- Zero disk logging & zero cache for maximum speed.

---

## 1. Push Script to GitHub (From Local PC)

```bash
git add multi-ip-squid-setup.sh PROXY_SETUP_README.md
git commit -m "Add dynamic multi-ip squid setup script and README"
git push origin optimize
```

---

## 2. Install & Run on a New Proxy VPS (Ubuntu 24.04)

### Option A: Download Single Script via `curl` (Recommended)

**Public Repository:**
```bash
curl -fsSL https://raw.githubusercontent.com/pakkna/sniper/optimize/multi-ip-squid-setup.sh -o multi-ip-squid-setup.sh
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
```

**Private Repository (using GitHub Personal Access Token):**
```bash
curl -H "Authorization: token YOUR_GITHUB_TOKEN" -fsSL https://raw.githubusercontent.com/pakkna/sniper/optimize/multi-ip-squid-setup.sh -o multi-ip-squid-setup.sh
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
```

> **Note:** Do not pipe directly with `curl ... | bash` because the script asks for your proxy username and password interactively. Save it with `-o` first and then run `sudo ./multi-ip-squid-setup.sh`.

---

### Option B: Clone Repository & Run

```bash
git clone -b optimize https://github.com/pakkna/sniper.git /tmp/sniper-proxy
cd /tmp/sniper-proxy
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
```

---

### Option C: Non-Interactive (Pass Credentials Directly)

```bash
sudo ./multi-ip-squid-setup.sh myuser mypass
```
Or via environment variables:
```bash
sudo SQUID_USER=myuser SQUID_PASS=mypass ./multi-ip-squid-setup.sh
```

---

## 3. Useful Maintenance Commands

```bash
# Check Squid service status
sudo systemctl status squid

# Restart Squid after any manual config edit
sudo systemctl restart squid

# Check Squid configuration syntax
sudo squid -k parse
```

