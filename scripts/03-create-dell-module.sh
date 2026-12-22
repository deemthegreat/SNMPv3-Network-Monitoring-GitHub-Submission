# Sanitized lab reconstruction. Replace placeholders locally.
sudo python3 <<'PY'
import json
import os
from pathlib import Path

p = Path("/etc/prometheus/snmp-dell-module.yml")

if p.exists():
    raise SystemExit("Dell module already exists. Stopping.")

base = "1.3.6.1.2.1.2.2.1"
extended = "1.3.6.1.2.1.31.1.1.1"

metrics = [
    {
        "name": "sysUpTime",
        "oid": "1.3.6.1.2.1.1.3",
        "type": "gauge",
        "help": "SNMP agent uptime in hundredths of a second."
    }
]

definitions = [
    ("ifDescr", base + ".2", "DisplayString"),
    ("ifType", base + ".3", "gauge"),
    ("ifSpeed", base + ".5", "gauge"),
    ("ifAdminStatus", base + ".7", "gauge"),
    ("ifOperStatus", base + ".8", "gauge"),
    ("ifInOctets", base + ".10", "counter"),
    ("ifInDiscards", base + ".13", "counter"),
    ("ifInErrors", base + ".14", "counter"),
    ("ifOutOctets", base + ".16", "counter"),
    ("ifOutDiscards", base + ".19", "counter"),
    ("ifOutErrors", base + ".20", "counter"),
    ("ifName", extended + ".1", "DisplayString"),
    ("ifHCInOctets", extended + ".6", "counter"),
    ("ifHCOutOctets", extended + ".10", "counter"),
    ("ifHighSpeed", extended + ".15", "gauge")
]

for name, oid, kind in definitions:
    metric = {
        "name": name,
        "oid": oid,
        "type": kind,
        "help": name + " from standard IF-MIB.",
        "indexes": [
            {"labelname": "ifIndex", "type": "gauge"}
        ]
    }

    if name != "ifName":
        metric["lookups"] = [
            {
                "labels": ["ifIndex"],
                "labelname": "ifName",
                "oid": extended + ".1",
                "type": "DisplayString"
            }
        ]

    metrics.append(metric)

config = {
    "modules": {
        "dell_pc6248": {
            "get": ["1.3.6.1.2.1.1.3.0"],
            "walk": [oid for _, oid, _ in definitions],
            "metrics": metrics,
            "max_repetitions": 10,
            "retries": 1,
            "timeout": "3s"
        }
    }
}

fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)

with os.fdopen(fd, "w") as f:
    json.dump(config, f, indent=2)
    f.write("\n")

print("Dell PowerConnect 6248 module created.")
print("Total metric definitions:", len(metrics))
PY
