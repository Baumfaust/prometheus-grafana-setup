#!/bin/bash

# ---------------------- Stop & Remove Services ----------------------
remove_services() {
  echo "📌 Stopping and disabling services..."
  for SERVICE in prometheus node_exporter grafana-server; do
    sudo systemctl disable --now "$SERVICE" 2>/dev/null
  done
  sudo rm -f /etc/systemd/system/prometheus.service /etc/systemd/system/node_exporter.service
  sudo systemctl daemon-reload
}

# ---------------------- Remove Prometheus & Node Exporter ----------------------
remove_prometheus() {
  echo "📌 Removing Prometheus and Node Exporter..."
  sudo rm -f /usr/local/bin/prometheus /usr/local/bin/promtool /usr/local/bin/node_exporter
  sudo rm -rf /etc/prometheus /var/lib/prometheus
  for USER_NAME in prometheus node_exporter; do
    if id "$USER_NAME" &>/dev/null; then
      sudo userdel "$USER_NAME"
    fi
  done
}

# ---------------------- Remove Grafana ----------------------
remove_grafana() {
  echo "📌 Removing Grafana..."
  if dpkg -s grafana &>/dev/null; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y grafana
  fi
  sudo rm -rf /etc/grafana /var/lib/grafana /var/log/grafana
  sudo rm -f /etc/apt/sources.list.d/grafana.list /etc/apt/keyrings/grafana.asc

  # Removes dependencies that were pulled in automatically (e.g. musl)
  sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y

  # Older versions of the install script installed musl explicitly, so autoremove keeps it
  if dpkg -s musl &>/dev/null; then
    read -r -p "❓ musl is still installed (older versions of the install script added it). Remove it? [y/N] " ANSWER
    if [[ "$ANSWER" =~ ^[Yy]$ ]]; then
      sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y musl
    fi
  fi
}

# ---------------------- Remove Firewall Rules ----------------------
remove_firewall_rules() {
  if ! command -v iptables &> /dev/null; then
    return 0
  fi

  echo "📌 Removing firewall rules..."
  RULES=(
    "INPUT -p tcp -m state --state NEW -m tcp --dport 3000 -j ACCEPT"
    "INPUT -p tcp -m state --state NEW -m tcp --dport 9090 -j ACCEPT"
    "INPUT -p tcp -m state --state NEW -m tcp --dport 9100 -j ACCEPT"
  )
  FIREWALL_RULES_REMOVED=false
  for RULE in "${RULES[@]}"; do
    # shellcheck disable=SC2086 # We need the variable to be split
    while sudo iptables -C ${RULE} 2>/dev/null; do
      # shellcheck disable=SC2086 # We need the variable to be split
      sudo iptables -D ${RULE}
      FIREWALL_RULES_REMOVED=true
    done
  done
  if $FIREWALL_RULES_REMOVED && [ -f /etc/iptables/rules.v4 ]; then
    TMP_FILE=$(mktemp)
    # shellcheck disable=SC2024 # We need to run the command as root
    sudo iptables-save >"${TMP_FILE}"
    sudo mv "${TMP_FILE}" /etc/iptables/rules.v4
    sudo rm -f /etc/iptables/rules.v4.bak.monitor
    echo "📌 Firewall rules removed and saved."
  fi
}

main() {
  remove_services
  remove_prometheus
  remove_grafana
  remove_firewall_rules

  SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  echo "--------------------------------------"
  echo "✅ Uninstall Complete!"
  echo "--------------------------------------"
  echo "ℹ️ Ports opened in your cloud provider's firewall (e.g. OCI security list) must be closed there manually."
  echo "ℹ️ To remove this repository as well, run:"
  echo "   cd ~ && rm -rf \"$SCRIPT_DIR\""
}

main
