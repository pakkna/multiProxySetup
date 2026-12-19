# Multi-IP Squid HTTP Proxy Setup

High-performance multi-IP Squid proxy installer for **Ubuntu 24.04 (Squid 6.x)**.

## Features
- Auto-detects all global IPv4 addresses on the server (up to 15 proxies, starting at port `6154`).
- 1 dedicated port per outgoing IP (`tcp_outgoing_address`).
- Dynamic **Username & Password** (interactive prompt or pre-defined via command line / env).
- Browser-like **5-minute (`300s`) timeouts** (`forward_timeout`, `read_timeout`, `request_timeout`, `pconn_timeout`) for slow/busy connections.
- High concurrency (`NOFILE_LIMIT=65536`, `auth_param basic children 40`).
- Zero disk logging & zero cache for maximum speed.

---

## 1. Direct Install (Interactive — Asks Username & Password)

Run on your Ubuntu 24.04 VPS as `root`:

```bash
curl -fsSL https://raw.githubusercontent.com/pakkna/multiProxySetup/main/multi-ip-squid-setup.sh -o multi-ip-squid-setup.sh
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
```

> The script will prompt you to enter `Username` and `Password`.

---

## 2. Direct Install with Username & Password Pre-Defined

### Method A: One-Line Command (Arguments)
Replace `myuser` and `mypass` with your desired proxy credentials:

```bash
curl -fsSL https://raw.githubusercontent.com/pakkna/multiProxySetup/main/multi-ip-squid-setup.sh | sudo bash -s -- myuser mypass
```

### Method B: Using Environment Variables

```bash
curl -fsSL https://raw.githubusercontent.com/pakkna/multiProxySetup/main/multi-ip-squid-setup.sh -o multi-ip-squid-setup.sh
chmod +x multi-ip-squid-setup.sh
sudo SQUID_USER=myuser SQUID_PASS=mypass ./multi-ip-squid-setup.sh
```

---

## 3. Install via `git clone`

```bash
git clone https://github.com/pakkna/multiProxySetup.git
cd multiProxySetup
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
```

Or with pre-defined username & password:
```bash
sudo ./multi-ip-squid-setup.sh myuser mypass
```

---

## 4. Useful Maintenance Commands

```bash
# Check Squid service status
sudo systemctl status squid

# Restart Squid after any manual config edit
sudo systemctl restart squid

# Check Squid configuration syntax
sudo squid -k parse
```
