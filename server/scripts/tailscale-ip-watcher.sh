#!/bin/bash

ENV_FILE="/etc/tailscale-env"
LOG="/var/log/tailscale-ip-watcher.log"

echo "$(date): Tailscale IP watcher started" >> $LOG

while true; do
  # Get current Tailscale IP
  NEW_IP=$(tailscale ip -4 2>/dev/null)

  if [ -z "$NEW_IP" ]; then
    echo "$(date): Tailscale not ready, waiting..." >> $LOG
    sleep 10
    continue
  fi

  # Get stored IP
  CURRENT_IP=$(grep TAILSCALE_IP $ENV_FILE | cut -d= -f2)

  if [ "$NEW_IP" != "$CURRENT_IP" ]; then
    echo "$(date): IP changed from $CURRENT_IP to $NEW_IP" >> $LOG

    # Update environment file
    echo "TAILSCALE_IP=$NEW_IP" > $ENV_FILE

    # Update dnsmasq
    sed -i "s|$CURRENT_IP|$NEW_IP|g" /etc/dnsmasq.conf
    echo "$(date): Updated dnsmasq.conf" >> $LOG

    # Update k3s service file
    sed -i "s|$CURRENT_IP|$NEW_IP|g" /etc/systemd/system/k3s.service
    echo "$(date): Updated k3s.service" >> $LOG

    # Update kubeconfigs
    sed -i "s|$CURRENT_IP|$NEW_IP|g" /etc/rancher/k3s/k3s.yaml
    sed -i "s|$CURRENT_IP|$NEW_IP|g" /root/.kube/config 2>/dev/null
    sed -i "s|$CURRENT_IP|$NEW_IP|g" /home/stephen/.kube/config 2>/dev/null
    echo "$(date): Updated kubeconfig files" >> $LOG

    # Restart affected services
    systemctl daemon-reload
    systemctl restart dnsmasq
    echo "$(date): Restarted dnsmasq" >> $LOG
    systemctl restart k3s
    echo "$(date): Restarted k3s" >> $LOG

    echo "$(date): All services updated successfully with new IP $NEW_IP" >> $LOG
  fi

  sleep 30
done
