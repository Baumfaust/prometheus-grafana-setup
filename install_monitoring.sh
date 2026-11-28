#!/bin/bash

# ------------------- check if last command was successful -----------------
check_success() {
  if [ $? -ne 0 ]; then
    echo "❌ Error encountered in previous step. Exiting..."
    exit 1
  fi
}

# ---------------------- Get latest release tag from GitHub ----------------------
# Follows the redirect of /releases/latest instead of using the GitHub API,
# which is rate limited for unauthenticated requests (60/h, shared on CI runners)
latest_release() {
  local URL
  URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest") || return 1
  [[ "${URL##*/}" == v* ]] || return 1
  echo "${URL##*/}"
}

# ---------------------- Verify SHA256 checksum ----------------------
# verify_checksum <file> <url of sha256sums.txt or <file>.sha256>
verify_checksum() {
  local EXPECTED
  EXPECTED=$(curl -fsSL "$2" | awk -v f="$1" 'NF == 1 || $2 == f {print $1; exit}')
  if [ -z "$EXPECTED" ] || ! echo "$EXPECTED  $1" | sha256sum -c --quiet -; then
    echo "❌ Checksum verification failed for $1"
    exit 1
  fi
  echo "🔒 Checksum verified: $1"
}

# ---------------------- Create system user ----------------------
create_system_user() {
  if ! id "$1" &>/dev/null; then
    sudo useradd --system --no-create-home --shell /usr/sbin/nologin "$1"
    check_success
  fi
}

# ---------------------- Detect System Architecture ----------------------
detect_architecture() {
  ARCH=$(uname -m)
  if [[ "$ARCH" == "aarch64" ]]; then
    ARCH="arm64"
  elif [[ "$ARCH" == "x86_64" ]]; then
    ARCH="amd64"
  else
    echo "❌ Unsupported architecture: $ARCH"
    exit 1
  fi
  echo "🚀 Detected Architecture: $ARCH"
}

# ---------------------- Check Reboot System ----------------------
check_reboot_required() {
  if [ -f /var/run/reboot-required ]; then
    echo "⚠️ A reboot is required after the system update. Please reboot and run the script again."
    exit 1
  fi
}

# ---------------------- Update System ----------------------
update_system() {
  echo "🚀 Updating System..."
  sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
  check_success

  # Check for reboot after upgrade
  check_reboot_required
}

# ---------------------- Install Node Exporter ----------------------
install_node_exporter() {
  echo "📌 Fetching Latest Node Exporter Version..."
  NODE_EXPORTER_VERSION=$(latest_release prometheus/node_exporter)
  check_success

  echo "📌 Downloading Node Exporter ($NODE_EXPORTER_VERSION)..."
  cd "$WORK_DIR" || exit 1
  wget -q https://github.com/prometheus/node_exporter/releases/download/$NODE_EXPORTER_VERSION/node_exporter-${NODE_EXPORTER_VERSION#v}.linux-${ARCH}.tar.gz
  check_success
  verify_checksum node_exporter-${NODE_EXPORTER_VERSION#v}.linux-${ARCH}.tar.gz \
    https://github.com/prometheus/node_exporter/releases/download/$NODE_EXPORTER_VERSION/sha256sums.txt

  echo "📌 Installing Node Exporter ($NODE_EXPORTER_VERSION)..."
  tar xf node_exporter-${NODE_EXPORTER_VERSION#v}.linux-${ARCH}.tar.gz
  check_success
  sudo install -m 755 node_exporter-${NODE_EXPORTER_VERSION#v}.linux-${ARCH}/node_exporter /usr/local/bin/
  check_success
  rm -rf node_exporter-${NODE_EXPORTER_VERSION#v}*
  create_system_user node_exporter

  # Create Node Exporter Service
  sudo tee /etc/systemd/system/node_exporter.service > /dev/null <<EOF
[Unit]
Description=Node Exporter
After=network.target

[Service]
User=node_exporter
Group=node_exporter
ExecStart=/usr/local/bin/node_exporter
Restart=always

[Install]
WantedBy=multi-user.target
EOF
}

# ---------------------- Install Prometheus ----------------------
install_prometheus() {
  echo "📌 Fetching Latest Prometheus Version..."
  PROMETHEUS_VERSION=$(latest_release prometheus/prometheus)
  check_success

  echo "📌 Installing Prometheus ($PROMETHEUS_VERSION)..."
  sudo mkdir -p /etc/prometheus /var/lib/prometheus
  cd "$WORK_DIR" || exit 1
  wget -q https://github.com/prometheus/prometheus/releases/download/$PROMETHEUS_VERSION/prometheus-${PROMETHEUS_VERSION#v}.linux-${ARCH}.tar.gz
  check_success
  verify_checksum prometheus-${PROMETHEUS_VERSION#v}.linux-${ARCH}.tar.gz \
    https://github.com/prometheus/prometheus/releases/download/$PROMETHEUS_VERSION/sha256sums.txt

  tar xf prometheus-${PROMETHEUS_VERSION#v}.linux-${ARCH}.tar.gz
  check_success
  PROMETHEUS_DIR=prometheus-${PROMETHEUS_VERSION#v}.linux-${ARCH}
  sudo install -m 755 "$PROMETHEUS_DIR/prometheus" "$PROMETHEUS_DIR/promtool" /usr/local/bin/
  check_success
  # consoles/console_libraries were removed from the release tarball in Prometheus 3.0
  for DIR in consoles console_libraries; do
    if [ -d "$PROMETHEUS_DIR/$DIR" ]; then
      sudo rm -rf "/etc/prometheus/$DIR"
      sudo mv "$PROMETHEUS_DIR/$DIR" /etc/prometheus/
    fi
  done
  rm -rf prometheus-${PROMETHEUS_VERSION#v}*

  # Create Prometheus Configuration (keep an existing one on re-runs)
  if [ -f /etc/prometheus/prometheus.yml ]; then
    echo "📌 Keeping existing /etc/prometheus/prometheus.yml"
  else
    sudo tee /etc/prometheus/prometheus.yml > /dev/null <<EOF
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'node_exporter'
    static_configs:
      - targets: ['localhost:9100']
EOF
  fi

  create_system_user prometheus
  sudo chown -R prometheus:prometheus /etc/prometheus /var/lib/prometheus
  check_success

  # Create Prometheus Service
  sudo tee /etc/systemd/system/prometheus.service > /dev/null <<EOF
[Unit]
Description=Prometheus
After=network.target

[Service]
User=prometheus
Group=prometheus
ExecStart=/usr/local/bin/prometheus --config.file=/etc/prometheus/prometheus.yml --storage.tsdb.path=/var/lib/prometheus
Restart=always

[Install]
WantedBy=multi-user.target
EOF
}

# ---------------------- Install Grafana ----------------------
install_grafana() {
  echo "📌 Fetching Latest Grafana Version..."
  GRAFANA_VERSION=$(latest_release grafana/grafana)
  check_success

  echo "📌 Installing Grafana ($GRAFANA_VERSION)..."
  cd "$WORK_DIR" || exit 1
  wget -q https://dl.grafana.com/oss/release/grafana_${GRAFANA_VERSION#v}_${ARCH}.deb
  check_success
  verify_checksum grafana_${GRAFANA_VERSION#v}_${ARCH}.deb \
    https://dl.grafana.com/oss/release/grafana_${GRAFANA_VERSION#v}_${ARCH}.deb.sha256

  # apt resolves the dependencies (musl, libfontconfig1, ...) and marks them as
  # automatically installed, so "apt-get autoremove" cleans them up on uninstall
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ./grafana_${GRAFANA_VERSION#v}_${ARCH}.deb
  check_success
  rm -f grafana_${GRAFANA_VERSION#v}_${ARCH}.deb
}

# ---------------------- Start Services ----------------------
start_services() {
  echo "📌 Enabling Services..."
  sudo systemctl daemon-reload
  check_success

  # restart (not just start) so re-runs pick up new binaries and unit files
  for SERVICE in node_exporter prometheus grafana-server; do
    sudo systemctl enable "$SERVICE"
    check_success
    sudo systemctl restart "$SERVICE"
    check_success
  done
}

# ---------------------- Configure Firewall ----------------------
configure_firewall() {
    # Check if iptables is installed
    if ! command -v iptables &> /dev/null; then
        echo "⚠️ iptables is not installed. Skipping firewall configuration..."
        return 0
    fi

    echo "⚠️ Updating firewall rules"
    RULES=(
        "INPUT -p tcp -m state --state NEW -m tcp --dport 3000 -j ACCEPT"
        "INPUT -p tcp -m state --state NEW -m tcp --dport 9090 -j ACCEPT"
        "INPUT -p tcp -m state --state NEW -m tcp --dport 9100 -j ACCEPT"
    )
    FIREWALL_RULES_ADDED=false
    for RULE in "${RULES[@]}"; do
        # shellcheck disable=SC2086 # We need the variable to be split
        if ! sudo iptables -C ${RULE} 2>/dev/null; then
            # shellcheck disable=SC2086 # We need the variable to be split
            sudo iptables -I ${RULE}
            FIREWALL_RULES_ADDED=true
        fi
    done
    if $FIREWALL_RULES_ADDED; then
        if [ -f /etc/iptables/rules.v4 ]; then
            sudo cp /etc/iptables/rules.v4{,.bak.monitor}
            TMP_FILE=$(mktemp)

            # shellcheck disable=SC2024 # We need to run the command as root
            sudo iptables-save >"${TMP_FILE}"
            check_success
            sudo mv "${TMP_FILE}" /etc/iptables/rules.v4
            check_success
            echo "📌 Firewall rules updated and saved."
        else
            echo "⚠️ /etc/iptables/rules.v4 not found (iptables-persistent not installed?)."
            echo "⚠️ Firewall rules are active but will be lost after a reboot."
        fi
    else
        echo "📌 No new firewall rules to add. Firewall is up-to-date."
    fi
    echo "✅ Firewall configuration completed."
    echo "ℹ️ Cloud VMs (e.g. Oracle OCI, AWS, Azure, GCP) also need ports 3000/9090/9100"
    echo "   opened in the provider's network firewall. See README → Cloud Firewall."
}
# ---------------------- Final Status ----------------------
display_status() {
  echo "--------------------------------------"
  echo "✅ Installation Complete!"
  echo "--------------------------------------"
  SERVER_IP=$(curl -s --max-time 5 ifconfig.me || hostname -I | awk '{print $1}')
  echo "🌐 Access Grafana: http://${SERVER_IP}:3000 (default login: admin / admin)"
  echo "📊 Access Prometheus: http://${SERVER_IP}:9090"
  echo "📈 Node Exporter Metrics: http://${SERVER_IP}:9100/metrics"
  echo "--------------------------------------"

  # Show service statuses
  systemctl status prometheus --no-pager --lines 5
  systemctl status node_exporter --no-pager --lines 5
  systemctl status grafana-server --no-pager --lines 5
}

# Main function to execute all steps
main() {
  WORK_DIR=$(mktemp -d)
  trap 'rm -rf "$WORK_DIR"' EXIT

  detect_architecture
  update_system
  install_node_exporter
  install_prometheus
  install_grafana
  start_services
  configure_firewall
  display_status
}

# Run main function and log output (pipefail: report failures of main, not of tee)
set -o pipefail
main 2>&1 | tee setup.log