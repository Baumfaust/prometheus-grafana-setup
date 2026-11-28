# 🚀 Prometheus & Grafana Auto-Installer  

![Prometheus](https://img.shields.io/badge/Prometheus-Monitoring-orange?style=for-the-badge) 
![Grafana](https://img.shields.io/badge/Grafana-Dashboard-blue?style=for-the-badge) 
![Automation](https://img.shields.io/badge/Automation-Bash-green?style=for-the-badge)  

## 🎯 **Overview**  
This **automated setup script** installs and configures:  
✅ [Prometheus](https://prometheus.io/) - **Metrics Collection**  
✅ [Node Exporter](https://github.com/prometheus/node_exporter) - **Server Monitoring**  
✅ [Grafana](https://grafana.com/) - **Data Visualization**  
✅ **Firewall Configuration** (optional, auto-detected)  

---

## 🛠 **Installation**  

### 1️⃣ **Download & Run the Script**  
```
git clone https://github.com/Baumfaust/prometheus-grafana-setup.git
cd prometheus-grafana-setup
chmod +x install_monitoring.sh
./install_monitoring.sh
```

### 2️⃣ **Wait for Installation**  
The script will:  
✔️ Detect your system architecture  
✔️ Install necessary packages  
✔️ Set up services for **Prometheus, Grafana, and Node Exporter**  
✔️ Optionally configure **iptables firewall**  

---

## 🌐 **Access Your Services**  

| Service      | URL                                      |
|-------------|------------------------------------------|
| 📊 **Grafana**  | [http://your-server-ip:3000](http://your-server-ip:3000) |
| 📈 **Prometheus**  | [http://your-server-ip:9090](http://your-server-ip:9090) |
| 🔍 **Node Exporter** | [http://your-server-ip:9100/metrics](http://your-server-ip:9100/metrics) |

---

## 🔥 **Features**  
✨ **Fully Automated** – One command to set up everything  
✨ **Firewall Rules** – **Only if** iptables is installed  
✨ **Service Management** – Enables & starts systemd services  
✨ **Logging Enabled** – Outputs to `setup.log`  
✨ **Verified Downloads** – SHA256 checksums of all downloads are checked  
✨ **Grafana Updates via APT** – Installed from the official Grafana repository, updated with `apt upgrade`  
✨ **Unprivileged Services** – Prometheus & Node Exporter run as dedicated system users  
✨ **Safe Re-runs** – Updates to the latest versions and keeps your `prometheus.yml`  
✨ **Clean Uninstall** – `uninstall_monitoring.sh` removes everything again  

---

## 📌 **Requirements**  
- ✅ Ubuntu / Debian (64-bit)  
- ✅ `sudo` permissions  
- ✅ Internet connection  

---

## ☁️ **Cloud Firewall (OCI, AWS, Azure, GCP)**  
The script only configures the **host firewall** (iptables). Cloud providers filter traffic a second time
in their network layer, so the ports must also be opened there – otherwise the web pages just time out.

| Provider | Where to open the ports |
|----------|-------------------------|
| **Oracle Cloud (OCI)** | Networking → Virtual Cloud Networks → *your VCN* → Security Lists → *Default Security List* → **Add Ingress Rules** |
| **AWS** | EC2 → Security Groups → *instance security group* → Inbound rules |
| **Azure** | VM → Networking → Inbound port rules (NSG) |
| **GCP** | VPC network → Firewall → Create firewall rule |

Example ingress rules for **OCI**:

| Stateless | Source CIDR | IP Protocol | Source Port Range | Destination Port Range | Description |
|-----------|-------------|-------------|-------------------|------------------------|-------------|
| No | `0.0.0.0/0` | TCP | All | `3000` | Grafana |
| No | `0.0.0.0/0` | TCP | All | `9090` | Prometheus |
| No | `0.0.0.0/0` | TCP | All | `9100` | Node Exporter Metrics |

> ⚠️ Prometheus (9090) and Node Exporter (9100) have **no authentication**. If possible, restrict the
> source CIDR to your own IP instead of `0.0.0.0/0`, or only open Grafana (3000).
> Also change the default Grafana login (`admin` / `admin`) right after the first login.

---

## ❌ **Uninstall**  
To remove all services, binaries, configurations, data, Grafana (incl. dependencies such as `musl`) and the firewall rules:  
```
./uninstall_monitoring.sh
```
Afterwards you can remove the cloned repository:  
```
cd ~ && rm -rf prometheus-grafana-setup
```
Ports opened in your cloud provider's firewall (see above) have to be closed there manually.

---

## 💡 **Contributions & Support**  
📌 Feel free to **fork, improve, and submit PRs**!  
💬 **Questions?** Open an issue or reach out!  

🚀 Happy Monitoring! 🎯  
