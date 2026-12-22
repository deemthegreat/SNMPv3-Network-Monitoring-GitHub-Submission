# Sanitized lab reconstruction. Replace placeholders locally.
sudo python3 <<'PY'
import os
import json
import getpass
import pwd
import grp
import subprocess
from pathlib import Path

p = Path("/etc/prometheus/snmp-dell-auth.yml")

if p.exists():
    raise SystemExit("Dell authentication file already exists. Stopping.")

user = subprocess.check_output(
    ["systemctl", "show", "prometheus-snmp-exporter",
     "-p", "User", "--value"], text=True
).strip() or "root"

group = subprocess.check_output(
    ["systemctl", "show", "prometheus-snmp-exporter",
     "-p", "Group", "--value"], text=True
).strip()

gid = grp.getgrnam(group).gr_gid if group else pwd.getpwnam(user).pw_gid

auth = getpass.getpass("Dell SNMP authentication password: ")
priv = getpass.getpass("Dell SNMP privacy password: ")

if len(auth) < 8 or len(priv) < 8:
    raise SystemExit("Passwords must contain at least 8 characters.")

if auth == priv:
    raise SystemExit("Use separate authentication and privacy passwords.")

data = {
    "auths": {
        "dell_v3": {
            "version": 3,
            "username": "MONITOR_USER",
            "security_level": "authPriv",
            "auth_protocol": "SHA",
            "password": auth,
            "priv_protocol": "DES",
            "priv_password": priv
        }
    }
}

fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)

with os.fdopen(fd, "w") as f:
    os.fchown(f.fileno(), 0, gid)
    os.fchmod(f.fileno(), 0o640)
    json.dump(data, f, indent=2)
    f.write("\n")

print("Dell SNMPv3 authentication profile created successfully.")
PY
