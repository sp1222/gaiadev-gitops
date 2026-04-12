# Server

Server-side utilities and documentation for GaiaDev infrastructure.

- **docs/** - Server documentation
- **scripts/** - Automation scripts for backup and network management

See [scripts/README.md](scripts/README.md) for script details.

## Nodes

The following is a list of nodes on the k3s cluster


| Node | Static IP | Tailscale IP | Role |
|------|---------|------------|------------|
| gaiadev | `192.168.0.99` | `100.92.77.106` | Control Plane |
| metisdev | `192.168.0.98` | `100.90.182.107` | Compute Node |


## Tailscale
- Installed via apt, systemd unit at `/usr/lib/systemd/system/tailscaled.service`
- Authenticate with: `sudo tailscale up`
- Tailnet name: `pumpkinseed-jazz.ts.net` (cannot be renamed on personal accounts)
- Split DNS: `gaiadev` zone → tailscaleIP `100.92.77.106` (covers all `*.gaiadev` subdomains)
- HTTPS certs enabled in Tailscale admin → DNS settings
- All internal services accessible via `https://service.gaiadev` from any tailnet device

## k3s Cluster
- k3s API server TLS SAN includes both LAN and Tailscale IPs (see /etc/rancher/k3s/config.yaml)

```yaml
tls-san:
  - 100.92.77.106 # Tailscale
  - 192.168.0.99  # Local LAN
  - 127.0.0.1
```

## UFW Critical Rules

For `gaiadev` and `metisdev` to communicate with each other, these firewall rules need to be in place.

- Worker nodes MUST have `ufw default allow forward` — default DROP kills pod networking silently
- Port 8472/udp (flannel VXLAN) must be open on ALL nodes bidirectionally
- Port 6443 must be open on control plane from worker LAN IPs
- Port 10250 must be open on all nodes within LAN CIDR

```sh
# Control plane node (gaiadev)
# Kubelet API (for kubectl exec/logs to worker pods)
sudo ufw allow from 192.168.0.0/24 to any port 10250

# Flannel VXLAN (cross-node pod networking)
sudo ufw allow from 192.168.0.0/24 to any port 8472 proto udp
sudo ufw allow from 10.42.0.0/16 to any port 8472 proto udp

# k3s API server (worker agents tunnel back to this)
sudo ufw allow from 192.168.0.0/24 to any port 6443
```

```sh
# Worker nodes (metisdev and others)
# Kubelet API
sudo ufw allow from 192.168.0.0/24 to any port 10250
sudo ufw allow from 10.42.0.0/16 to any port 10250

# Flannel VXLAN
sudo ufw allow from 192.168.0.0/24 to any port 8472 proto udp

# k3s API server (agent needs to reach control plane at its static IP)
sudo ufw allow from 192.168.0.99 to any port 6443

# Default forward policy (CRITICAL - must be ACCEPT for pod networking)
sudo ufw default allow forward
```

### Gotchas

* UFW default FORWARD policy is DROP on fresh Ubuntu — this silently kills all cross-node pod traffic. Always set sudo ufw default allow forward on worker nodes before joining them to the cluster.
* Port 6443 must be open both ways — workers connect to the control plane's 6443, and the control plane proxies back through that tunnel for kubectl exec/logs.

### Troubleshooting

Commands to create a pod to test with on a specified node and running a `ping` command to it.

```sh
kubectl run test-pod --image=busybox --overrides='{"spec":{"nodeName":"metisdev"}}' --restart=Never -- sleep 6000
kubectl exec test-pod -- ping -c3 $GAIADEV_POD_IP
```

And to clean up
```sh
kubectl delete pod test-pod
```
