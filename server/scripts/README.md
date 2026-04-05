# Server Scripts

Automation scripts for server maintenance and monitoring tasks.

## Scripts

### restic-backup.sh
Automated backup script for persistent volume claims (PVCs) using Restic.

**Purpose:** Backs up application data from Kubernetes PVCs to a centralized Restic repository with error notification via Gotify.

**Configuration:**
- `REPO` - Restic repository path (e.g., `/mnt/backup/gaiadev`)
- `PASSWORD_FILE` - Restic password file location
- `LOG` - Log output location (e.g., `/var/log/restic-backup.log`)
- `GOTIFY_URL` / `GOTIFY_TOKEN` - Notification settings
- `VAULTWARDEN_PVC`, `UPTIME_KUMA_PVC`, etc. - PVC paths to backup

**Features:**
- Backs up multiple PVCs (Vaultwarden, Uptime Kuma, Gotify, Beszel, Homarr, Immich)
- Safe SQLite database snapshots (temporary copies prevent corruption)
- Locks to prevent overlapping backup jobs
- Automatic Gotify notifications on success/failure
- Log rotation for approximately 2 weeks of history

**Usage:** Typically run via cron job, e.g.:
```bash
0 2 * * * /path/to/restic-backup.sh
```

### tailscale-ip-watcher.sh
Monitors Tailscale network IP address and updates cluster configuration on changes.

**Purpose:** Maintains cluster connectivity when Tailscale IP addresses change by automatically updating configuration files and restarting affected services.

**Monitored Configuration Files:**
- `/etc/tailscale-env` - Tailscale IP environment variable
- `/etc/dnsmasq.conf` - DNS configuration
- `/etc/systemd/system/k3s.service` - k3s service file
- `/etc/rancher/k3s/k3s.yaml` - k3s kubeconfig
- `~/.kube/config` - User kubeconfigs

**Services Restarted on IP Change:**
- dnsmasq (DNS)
- k3s (Kubernetes)

**Usage:** Typically run as a persistent background service:
```bash
systemctl start tailscale-ip-watcher
systemctl enable tailscale-ip-watcher
```

Or manually:
```bash
./tailscale-ip-watcher.sh
```

**Log Location:** `/var/log/tailscale-ip-watcher.log`
