# Lab 5 — command and click reference

These are sanitized procedures reconstructed from the lab. Account and passphrase placeholders must be replaced locally; example addresses are not live. Do not blindly run these on production devices. The old-device SSH algorithms are shown only as the per-session compatibility workaround. The observed completion status is described in README.

## 01  |  The starting point

```text
# Management LAN tunnel (PowerShell; when on the management LAN)
ssh -N -L 9090:127.0.0.1:9090 -L 3000:127.0.0.1:3000 -L 9093:127.0.0.1:9093 SSH_USER@10.77.10.11

# Restore the ThinkPad's IT VLAN address (elevated PowerShell)
netsh interface ipv4 set address name="Ethernet 2" source=static address=10.77.20.50 mask=255.255.255.0 gateway=10.77.20.1
Get-NetIPConfiguration -InterfaceAlias "Ethernet 2"

# SSH tunnel once operating from the IT VLAN (via Ubuntu transit interface)
ssh -N -L 9090:127.0.0.1:9090 -L 3000:127.0.0.1:3000 -L 9093:127.0.0.1:9093 SSH_USER@10.77.99.1
```

## 02  |  Establishing safe prerequisites

```text
sudo find /etc /opt /home/SSH_USER -type f -name 'snmp.yml' 2>/dev/null
sudo grep -nE '^[[:space:]]*(version|security_level|auth_protocol|priv_protocol):' /etc/prometheus/snmp.yml
sudo grep -nA 4 -E '^[[:space:]]+auth:' /etc/prometheus/prometheus.yml
sudo grep -RIl --include='*.yml' --include='*.yaml' 'cisco_v3' /etc/prometheus /opt /home/SSH_USER 2>/dev/null
# Safer replacement for the accidental cat: allow-list nonsecret fields only.
sudo python3 - <<'PY19'
import json
with open('/etc/prometheus/snmp-cisco-auth.yml') as f:
    p = json.load(f)['auths']['cisco_v3']
for k in ('version','security_level','auth_protocol','priv_protocol'):
    print(k, p.get(k))
PY19
ip -br addr
ip route get 10.77.10.2
ip route get 10.77.10.3
ping -c 3 10.77.10.2
ping -c 3 10.77.10.3
sudo bash <<'SH'
set -euo pipefail
umask 077
BACKUP="/root/lab5-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp -a /etc/prometheus /etc/ufw /etc/grafana "$BACKUP/"
ls -ld "$BACKUP"
SH
sudo promtool check config /etc/prometheus/prometheus.yml
systemctl show prometheus-snmp-exporter -p FragmentPath -p DropInPaths -p ExecStart
prometheus-snmp-exporter --version
```

## 03  |  The Dell switch

```text
# PowerShell; per-session legacy SSH options used by this older device
ssh -o KexAlgorithms=+diffie-hellman-group14-sha1 -o HostKeyAlgorithms=+ssh-rsa -o MACs=+hmac-sha1 ADMIN_USER@10.77.20.1
# Dell CLI (enter credentials interactively)
enable
show version
show ip interface
show snmp groups
show snmp users
show snmp views
configure
snmp-server ?
snmp-server group ?
snmp-server user ?
snmp-server group LABS-MONITOR ?
snmp-server group LABS-MONITOR v3 ?
snmp-server group LABS-MONITOR v3 priv ?
snmp-server user MONITOR_USER ?
snmp-server user MONITOR_USER LABS-MONITOR ?
end
show snmp ?
show snmp engineid
configure
snmp-server group LABS-MONITOR v3 priv read Default
end
show snmp groups
configure
snmp-server user MONITOR_USER LABS-MONITOR auth-sha AUTH_PASSPHRASE ?
snmp-server user MONITOR_USER LABS-MONITOR auth-sha AUTH_PASSPHRASE priv-des PRIV_PASSPHRASE
end
show snmp users
show snmp groups
# Recommended (not verified): copy running-config startup-config
```

## 04  |  The monitoring bridge

```text
# Appendix A1-A3 contains the full sanitized direct test and Python generators.
sudo ls -l /etc/prometheus/snmp-dell-auth.yml
systemctl cat prometheus-snmp-exporter
prometheus-snmp-exporter --help 2>&1 | grep -E 'config.file|dry-run'
sudo grep -n 'ARGS' /etc/default/prometheus-snmp-exporter
sudo -u prometheus /usr/bin/prometheus-snmp-exporter \
    --config.file=/etc/prometheus/snmp.yml \
    --config.file=/etc/prometheus/snmp-cisco-auth.yml \
    --config.file=/etc/prometheus/snmp-cisco-module.yml \
    --config.file=/etc/prometheus/snmp-dell-auth.yml \
    --config.file=/etc/prometheus/snmp-dell-module.yml \
    --dry-run
sudo cp -a /etc/default/prometheus-snmp-exporter \
"/root/snmp-exporter-defaults-backup-$(date +%Y%m%d-%H%M%S)"
sudo tee /etc/default/prometheus-snmp-exporter >/dev/null <<'EOF'
ARGS="--config.file=/etc/prometheus/snmp.yml --config.file=/etc/prometheus/snmp-cisco-auth.yml --config.file=/etc/prometheus/snmp-cisco-module.yml --config.file=/etc/prometheus/snmp-dell-auth.yml --config.file=/etc/prometheus/snmp-dell-module.yml --web.listen-address=127.0.0.1:9116"
EOF
sudo systemctl restart prometheus-snmp-exporter
systemctl is-active prometheus-snmp-exporter
curl -fsS --max-time 45 \
'http://127.0.0.1:9116/snmp?target=10.77.10.3&auth=dell_v3&module=dell_pc6248' \
-o /tmp/lab5-dell-metrics.txt
grep '^sysUpTime ' /tmp/lab5-dell-metrics.txt

grep '^ifOperStatus{' /tmp/lab5-dell-metrics.txt | head -10

grep '^ifHCInOctets{' /tmp/lab5-dell-metrics.txt | head -5

grep '^ifHighSpeed{' /tmp/lab5-dell-metrics.txt | head -5
curl -fsS --max-time 45 \
'http://127.0.0.1:9116/snmp?target=10.77.10.2&auth=cisco_v3&module=cisco_sg220' \
-o /tmp/lab5-cisco-metrics.txt
grep '^sysUpTime ' /tmp/lab5-cisco-metrics.txt

grep '^ifOperStatus{' /tmp/lab5-cisco-metrics.txt | head -5
systemctl is-active \
prometheus-snmp-exporter \
prometheus \
grafana-server \
alertmanager \
tacacs-lab \
freeradius \
chrony
```

## 05  |  Making the data persistent

```text
sudo cp -a /etc/prometheus/prometheus.yml \
"/root/prometheus-pre-dell-$(date +%Y%m%d-%H%M%S).yml"
# Appendix A4 contains the guarded configuration generator.
sudo promtool check config /etc/prometheus/prometheus.yml
sudo kill -HUP "$(systemctl show -p MainPID --value prometheus)"
curl -fsS 'http://127.0.0.1:9090/api/v1/targets' | python3 -c '
import json, sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    print(
        t["labels"].get("job"),
        t["labels"].get("instance"),
        t["health"],
        t.get("lastError", "")
    )
'
# PromQL entered in the Prometheus Graph/Console view
up{job="dell-pc6248"}
ifOperStatus{job="dell-pc6248"}
rate(ifHCInOctets{job="dell-pc6248",ifName="1/0/1"}[5m]) * 8 / 1000000
rate(ifHCOutOctets{job="dell-pc6248",ifName="1/0/1"}[5m]) * 8 / 1000000
ifInErrors{job="dell-pc6248"}
sysUpTime{job="dell-pc6248"}
```

## 06  |  The visual payoff

```text
# Appendix A5 contains the exact sanitized dashboard generator.
scp SSH_USER@10.77.99.1:/home/SSH_USER/lab5-dell-dashboard.json "$HOME\Downloads\lab5-dell-dashboard.json"
ssh -N -L 9090:127.0.0.1:9090 -L 3000:127.0.0.1:3000 -L 9093:127.0.0.1:9093 SSH_USER@10.77.99.1
# GUI: http://localhost:3000
# Dashboards > New > Import > Upload dashboard JSON file
# Select prometheus as the DS_PROMETHEUS datasource > Import
# Set Last 1 hour and refresh 1m; inspect each panel.
```

## 07  |  Closeout

```text
# Optional persistence check (not executed as evidence in this session)
# Save the running switch configuration using the vendor's supported command.
# Verify the startup configuration and schedule a controlled maintenance reboot.
# After reboot, confirm the v3 group and user with show snmp groups/users,
# then confirm up{job="dell-pc6248"} = 1 and dashboard recovery.
```

## Appendix A1 — Direct SNMPv3 test

Full source: [`01-direct-snmp-test.sh`](scripts/01-direct-snmp-test.sh)

## Appendix A2 — Create a dedicated authentication profile

Full source: [`02-create-dell-auth.sh`](scripts/02-create-dell-auth.sh)

## Appendix A3 — Create a dedicated exporter module

Full source: [`03-create-dell-module.sh`](scripts/03-create-dell-module.sh)

## Appendix A4 — Safely add the Prometheus scrape job

Full source: [`04-add-prometheus-job.sh`](scripts/04-add-prometheus-job.sh)

## Appendix A5 — Generate the Grafana dashboard JSON

Full source: [`05-generate-dashboard.sh`](scripts/05-generate-dashboard.sh)
