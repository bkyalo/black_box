#!/bin/bash

# A script to install and configure Prometheus Blackbox Exporter
# Based on: https://www.squadcast.com/blog/prometheus-blackbox-exporter
#
# Note: This script must be run as root.

# Ensure the script is run as root
if [ "$(id -u)" -ne 0 ]; then
    echo "This script must be run as root. Please use sudo."
    exit 1
fi

# Function to check the last command status and exit on failure
check_status() {
    if [ $? -ne 0 ]; then
        echo "Error occurred in the previous command. Exiting.."
        exit 1
    fi
}

# --- Configuration ---
VERSION="0.25.0" # Check for the latest version on GitHub
ARCH="amd64" # Change if you are on a different architecture (e.g., arm64)
DOWNLOAD_URL="https://github.com/prometheus/blackbox_exporter/releases/download/v${VERSION}/blackbox_exporter-${VERSION}.linux-${ARCH}.tar.gz"
DOWNLOAD_DIR="/tmp"
INSTALL_DIR="/usr/local/bin"
CONFIG_DIR="/etc/blackbox_exporter"
CONFIG_FILE="${CONFIG_DIR}/blackbox.yml"
SYSTEMD_SERVICE_FILE="/etc/systemd/system/blackbox_exporter.service"
USERNAME="blackbox_exporter"

echo "Starting Prometheus Blackbox Exporter installation (v${VERSION})..."

# --- 1. Create User ---
echo "1. Creating system user '$USERNAME'..."
if ! id "$USERNAME" &>/dev/null; then
    useradd --system --no-create-home --shell /bin/false "$USERNAME"
    check_status
    echo "User '$USERNAME' created."
else
    echo "User '$USERNAME' already exists. Skipping creation."
fi

# --- 2. Download and Extract ---
echo "2. Downloading Blackbox Exporter from $DOWNLOAD_URL..."
cd "$DOWNLOAD_DIR"
wget -q "$DOWNLOAD_URL"
check_status
tar -xzf "blackbox_exporter-${VERSION}.linux-${ARCH}.tar.gz"
check_status
echo "Download and extraction complete."

# --- 3. Install Binaries ---
echo "3. Installing binaries to $INSTALL_DIR..."
cp "blackbox_exporter-${VERSION}.linux-${ARCH}/blackbox_exporter" "$INSTALL_DIR/"
check_status
chown root:root "${INSTALL_DIR}/blackbox_exporter"
check_status
chmod 755 "${INSTALL_DIR}/blackbox_exporter"
check_status
echo "Binary installed."

# --- 4. Create Configuration File ---
echo "4. Creating configuration directory and file ($CONFIG_FILE)..."
mkdir -p "$CONFIG_DIR"
check_status

# Create a basic blackbox.yml configuration
tee "$CONFIG_FILE" > /dev/null <<'EOF'
modules:
  http_2xx:
    prober: http
    timeout: 5s
    http:
      valid_status_codes: []  # Defaults to 2xx
      method: GET
      preferred_ip_protocol: "ip4" # Optional: "ip4" or "ip6"

  http_post_2xx:
    prober: http
    timeout: 5s
    http:
      method: POST
      preferred_ip_protocol: "ip4"

  tcp_connect:
    prober: tcp
    timeout: 5s

  icmp:
    prober: icmp
    timeout: 5s
    icmp:
      preferred_ip_protocol: "ip4"
EOF
check_status

chown -R "$USERNAME":"$USERNAME" "$CONFIG_DIR"
check_status
chmod 644 "$CONFIG_FILE"
check_status
echo "Configuration file created."

# --- 5. Create systemd Service File ---
echo "5. Creating systemd service file ($SYSTEMD_SERVICE_FILE)..."
tee "$SYSTEMD_SERVICE_FILE" > /dev/null <<'EOF'
[Unit]
Description=Prometheus Blackbox Exporter
Wants=network-online.target
After=network-online.target

[Service]
User=blackbox_exporter
Group=blackbox_exporter
Type=simple
ExecStart=/usr/local/bin/blackbox_exporter --config.file=/etc/blackbox_exporter/blackbox.yml
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
check_status

echo "systemd service file created."

# --- 6. Reload, Enable, and Start Service ---
echo "6. Reloading systemd, enabling and starting blackbox_exporter service..."
systemctl daemon-reload
check_status
systemctl enable blackbox_exporter
check_status
systemctl start blackbox_exporter
check_status
echo "Service enabled and started."

# --- 7. Cleanup ---
echo "7. Cleaning up downloaded files..."
rm -f "$DOWNLOAD_DIR/blackbox_exporter-${VERSION}.linux-${ARCH}.tar.gz"
check_status
rm -rf "$DOWNLOAD_DIR/blackbox_exporter-${VERSION}.linux-${ARCH}"
check_status
echo "Cleanup complete."

# --- 8. Verification ---
echo -e "\n--- Installation Complete ---"
echo "Verifying service status:"
systemctl status blackbox_exporter --no-pager
check_status
echo -e "\nTo check the Blackbox Exporter, run:"
echo "curl http://localhost:9115/"
echo -e "\nTo test a probe, run:"
echo "curl 'http://localhost:9115/probe?module=http_2xx&target=https://google.com'"
echo "------------------------------"

