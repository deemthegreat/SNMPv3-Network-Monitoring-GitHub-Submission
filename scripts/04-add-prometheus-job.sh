# Sanitized lab reconstruction. Replace placeholders locally.
sudo python3 <<'PY'
import os
import stat
import yaml
import subprocess
import tempfile
from pathlib import Path

p = Path("/etc/prometheus/prometheus.yml")
original = p.read_text()
config = yaml.safe_load(original)

jobs = config.get("scrape_configs", [])

if any(j.get("job_name") == "dell-pc6248" for j in jobs):
    raise SystemExit("Dell scrape job already exists. Stopping.")

job = {
    "job_name": "dell-pc6248",
    "scrape_interval": "60s",
    "scrape_timeout": "45s",
    "metrics_path": "/snmp",
    "params": {
        "auth": ["dell_v3"],
        "module": ["dell_pc6248"]
    },
    "static_configs": [
        {"targets": ["10.77.10.3"]}
    ],
    "relabel_configs": [
        {
            "source_labels": ["__address__"],
            "target_label": "__param_target"
        },
        {
            "source_labels": ["__param_target"],
            "target_label": "instance"
        },
        {
            "target_label": "__address__",
            "replacement": "127.0.0.1:9116"
        }
    ]
}

lines = original.splitlines(keepends=True)

headers = [
    i for i, line in enumerate(lines)
    if line.strip() == "scrape_configs:"
    and not line.startswith(" ")
]

if len(headers) != 1:
    raise SystemExit("Unexpected scrape configuration structure. Stopping.")

index = headers[0] + 1

root = yaml.compose(original)
scrape_node = next(
    value for key, value in root.value
    if key.value == "scrape_configs"
)

indent = scrape_node.start_mark.column

job_yaml = yaml.safe_dump([job], sort_keys=False)

insert = "".join(
    " " * indent + line + "\n"
    for line in job_yaml.splitlines()
)

updated = "".join(lines[:index]) + insert + "".join(lines[index:])

expected = yaml.safe_load(original)
expected["scrape_configs"].insert(0, job)

if yaml.safe_load(updated) != expected:
    raise SystemExit("Configuration comparison failed. Stopping.")

st = p.stat()

fd, tmp = tempfile.mkstemp(
    prefix=".prometheus-lab5-",
    suffix=".yml",
    dir=p.parent
)

try:
    with os.fdopen(fd, "w") as f:
        f.write(updated)

    os.chown(tmp, st.st_uid, st.st_gid)
    os.chmod(tmp, stat.S_IMODE(st.st_mode))

    subprocess.run(
        ["promtool", "check", "config", tmp],
        check=True
    )

    os.replace(tmp, p)

    print("Dell scrape job added successfully.")
    print("Existing Prometheus configuration preserved.")

finally:
    if os.path.exists(tmp):
        os.unlink(tmp)
PY
