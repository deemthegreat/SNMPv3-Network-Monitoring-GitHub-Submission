# Sanitized lab reconstruction. Replace placeholders locally.
python3 <<'PY'
import json
from pathlib import Path

ds = {"type": "prometheus", "uid": "${DS_PROMETHEUS}"}

job = 'job="dell-pc6248"'
ports = job + ',ifName=~"1/0/([1-9]|[1-3][0-9]|4[0-8])"'
vlans = job + ',ifName=~"VLAN- ?(20|30|40|99)"'

panels = []

def metric(name, selector=ports):
    return name + "{" + selector + "}"

def mappings(values):
    return [{
        "type": "value",
        "options": {
            str(k): {"text": v[0], "color": v[1]}
            for k, v in values.items()
        }
    }]

status = mappings({
    1: ("UP", "green"),
    2: ("DOWN", "gray"),
    3: ("TESTING", "yellow"),
    4: ("UNKNOWN", "orange"),
    5: ("DORMANT", "yellow"),
    6: ("NOT PRESENT", "gray"),
    7: ("LOWER LAYER DOWN", "red")
})

availability = mappings({
    0: ("OFFLINE", "red"),
    1: ("ONLINE", "green")
})

admin = mappings({
    1: ("ENABLED", "green"),
    2: ("DISABLED", "gray"),
    3: ("TESTING", "yellow")
})

def panel(title, expr, x, y, w, h,
          kind="stat", unit="none", mapping=None,
          legend="{{ifName}}"):

    p = {
        "id": len(panels) + 1,
        "title": title,
        "type": kind,
        "datasource": ds,
        "gridPos": {"x": x, "y": y, "w": w, "h": h},
        "targets": [{
            "refId": "A",
            "datasource": ds,
            "expr": expr,
            "legendFormat": legend,
            "instant": kind == "stat",
            "range": kind != "stat",
            "format": "time_series"
        }],
        "fieldConfig": {
            "defaults": {
                "unit": unit,
                "mappings": mapping or [],
                "color": {
                    "mode": "thresholds" if kind == "stat"
                    else "palette-classic"
                },
                "thresholds": {
                    "mode": "absolute",
                    "steps": [{"color": "green", "value": None}]
                }
            },
            "overrides": []
        }
    }

    if kind == "stat":
        p["options"] = {
            "reduceOptions": {
                "calcs": ["lastNotNull"],
                "fields": "",
                "values": False
            },
            "colorMode": "background",
            "graphMode": "none",
            "justifyMode": "center",
            "textMode": "auto",
            "orientation": "auto"
        }
    else:
        p["options"] = {
            "legend": {
                "showLegend": True,
                "displayMode": "list",
                "placement": "bottom"
            },
            "tooltip": {"mode": "multi"}
        }

    panels.append(p)

oper = metric("ifOperStatus")
speed = metric("ifHighSpeed")

panel("Switch Availability", metric("up", job),
      0, 0, 6, 4, mapping=availability, legend="Dell")

panel("SNMP Uptime", metric("sysUpTime", job) + " / 100",
      6, 0, 6, 4, unit="s", legend="Uptime")

panel("Active Copper Ports", f"sum({oper} == bool 1)",
      12, 0, 6, 4, legend="Active")

panel("Total Detected Copper Ports", f"count({oper})",
      18, 0, 6, 4, legend="Total")

panel("Physical Interface Status", oper,
      0, 4, 24, 12, mapping=status)

panel("VLAN Routing Interface Status",
      metric("ifOperStatus", vlans),
      0, 16, 24, 4, mapping=status)

panel("Active Interface Link Speed",
      f"{speed} and on(instance,job,ifIndex,ifName) ({oper} == 1)",
      0, 20, 24, 5, unit="suffix: Mbps")

for i, direction in enumerate(["In", "Out"]):
    title = "Inbound" if direction == "In" else "Outbound"

    octets = metric("ifHC" + direction + "Octets")
    bits = f"8 * rate({octets}[5m])"
    active = f" and on(instance,job,ifIndex,ifName) ({oper} == 1)"

    panel(title + " Bandwidth",
          f"({bits})" + active,
          i * 12, 25, 12, 8, "timeseries", "bps")

    panel(title + " Link Utilization",
          f"(100 * ({bits}) / ({speed} > 0) / 1000000)" + active,
          i * 12, 33, 12, 8, "timeseries", "percent")

    panel(title + " Packet Errors",
          'rate(' + metric("if" + direction + "Errors") + '[5m])',
          i * 12, 41, 12, 8, "timeseries", "suffix: errors/s")

    panel(title + " Packet Discards",
          'rate(' + metric("if" + direction + "Discards") + '[5m])',
          i * 12, 49, 12, 8, "timeseries", "suffix: packets/s")

panel("Administrative Interface Status",
      metric("ifAdminStatus"),
      0, 57, 24, 12, mapping=admin)

dashboard = {
    "__inputs": [{
        "name": "DS_PROMETHEUS",
        "label": "Prometheus",
        "type": "datasource",
        "pluginId": "prometheus",
        "pluginName": "Prometheus"
    }],
    "id": None,
    "uid": "lab5-dell-pc6248",
    "title": "Dell PowerConnect 6248 Network Monitoring",
    "tags": ["SNMPv3", "Dell", "Layer 3", "Homelab"],
    "timezone": "browser",
    "schemaVersion": 39,
    "version": 1,
    "editable": True,
    "refresh": "1m",
    "time": {"from": "now-1h", "to": "now"},
    "templating": {"list": []},
    "panels": panels
}

path = Path.home() / "lab5-dell-dashboard.json"
path.write_text(json.dumps(dashboard, indent=2))

print("Dashboard successfully generated.")
print("Location:", path)
print("Total panels:", len(panels))
PY
