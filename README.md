# Lab 5 — SNMPv3 Network Monitoring

**Cisco SG220-50 & Dell PowerConnect 6248 | Enterprise homelab case study**

**Completed collection and visualization • December 21, 2026**

> Public-safe edition. Addresses in text are fictional (10.77.x.x); account names and secrets are placeholders. Prometheus result-label pixels with actual addresses have been removed. No production credentials or original config dumps are included.

## Architecture

```mermaid
flowchart LR
  A[Cisco SG220-50] -->|SNMPv3| E[SNMP Exporter]
  B[Dell PowerConnect 6248] -->|SNMPv3| E
  E -->|HTTP metrics| P[Prometheus]
  P -->|PromQL| G[Grafana]
```

| Device / network | Fictional address | Role |

|---|---|---|

| Management LAN | 10.77.10.0/24 | Lab router 10.77.10.1 |

| Cisco SG220-50 | 10.77.10.2 | SNMPv3 (existing) |

| Dell PowerConnect 6248 | 10.77.10.3 | SNMPv3 (new) |

| Ubuntu monitoring host | 10.77.10.11 | br-lan; exporter + Prometheus + Grafana |

| VLAN 99 transit | 10.77.99.0/30 | Ubuntu 10.77.99.1; Dell 10.77.99.2 |

| VLAN 20 IT | 10.77.20.0/24 | Dell 10.77.20.1; T480 10.77.20.50 |

| VLAN 30 Finance | 10.77.30.0/24 | Dell 10.77.30.1; Fedora 10.77.30.10 |

| VLAN 40 HR | 10.77.40.0/24 | Dell 10.77.40.1; Debian 10.77.40.12 |

| Proxmox host | 10.77.10.13 | Existing virtualization host |

## Contents

- [Command transcript and procedures](COMMANDS.md)

- [Security review](SECURITY_REVIEW.md)

- [Sanitized scripts](scripts/)
- [Import-ready dashboard JSON](dashboard/dell-pc6248.json)

## 01  |  The starting point — A monitoring gap, not a new network

On December 21, 2026, the homelab already had a working Cisco SG220-50 and an Ubuntu Server 24.04 LTS monitoring stack. The Dell PowerConnect 6248 had been brought back online after earlier network access and segmentation labs. The next objective was to extend the monitoring service to the Dell without disturbing the established Cisco dashboard, authentication services, or department isolation. Monitoring before link aggregation gives a baseline for later fault and performance testing.

The Lenovo ThinkPad T480 (Windows 11) was the administration workstation. The Dell Inspiron 15 3567 hosted Prometheus, SNMP Exporter, Grafana, Alertmanager, FreeRADIUS, TACACS+ and time synchronization. The Dell Inspiron 3593 (Fedora KDE) was the Finance 802.1X client, the HP Slimline s5-1010 (Debian XFCE) was the HR 802.1X client, and the HP Pavilion 15z-cw100 hosted Proxmox VE. These services and network access policies were inherited, not newly built in Lab 5.

The Cisco switch was already monitored. Its dashboard displayed ONLINE, 5 active interfaces out of 50 detected physical ports, approximately 5.28 days of SNMP uptime, link speed, bandwidth, utilization, errors, discards and administrative status. That evidence became the comparison baseline for the Dell rollout.

The Dell was temporarily powered off earlier. The administrator could temporarily use the management LAN on the ThinkPad to reach Ubuntu, then restored the Dell-connected administration network. The Finance and HR endpoints remained assigned to their respective 802.1X profiles. No VLAN, ACL or RADIUS changes were required for this lab.

### Evidence

**Figure 01.** Cisco baseline: availability, uptime, five active ports and 50 detected interfaces.

![Cisco baseline: availability, uptime, five active ports and 50 detected interfaces.](images/121.png)

**Figure 02.** Cisco baseline: negotiated link speeds and inbound/outbound bandwidth.

![Cisco baseline: negotiated link speeds and inbound/outbound bandwidth.](images/122.png)

**Figure 03.** Cisco baseline: utilization and packet error rates.

![Cisco baseline: utilization and packet error rates.](images/123.png)

**Figure 04.** Cisco baseline: discard rates and administrative interface status.

![Cisco baseline: discard rates and administrative interface status.](images/124.png)

**Figure 05.** Cisco baseline: administratively enabled ports.

![Cisco baseline: administratively enabled ports.](images/125.png)

## 02  |  Establishing safe prerequisites — Confirm the Cisco version and protect the existing services

A visual Grafana dashboard alone cannot identify the SNMP protocol version. On Ubuntu, the administrator looked for the exporter configuration. The first search located /etc/prometheus/snmp.yml, but the protocol grep returned nothing because the Cisco authentication profile was stored separately. The Prometheus job referred to cisco_v3, cisco_sg220 and target 10.77.10.2; a recursive filename-only search identified /etc/prometheus/snmp-cisco-auth.yml.

A command typo used cat with a regular-expression argument instead of grep. It returned a file-not-found error and printed sensitive authentication configuration. The resulting profile nevertheless confirmed version 3, authPriv, SHA authentication and DES privacy. No credential or raw output is reproduced here. Treat the exposed Cisco credential as compromised and rotate it if not already rotated; this was not verified during the lab.

Before touching files, reachability to both switch management IPs was established over br-lan from Ubuntu. Existing monitoring and AAA services were checked. The old Fedora and Debian node targets were already down because their monitoring addresses were from the former management LAN; this was a preexisting issue and not changed in this lab. A backup attempt initially used the misspelling pipefall, which bash rejected; the corrected pipefail command ran with restrictive permissions. The original Prometheus configuration and five rule files passed validation. Exporter version 0.25.0 was identified. A backup under /root retained Prometheus, UFW and Grafana configuration without sharing it publicly.

## 03  |  The Dell switch — Create a read-only, authenticated and encrypted monitoring identity

From the T480, the administrator connected to the Dell routing interface 10.77.20.1 and entered privileged EXEC mode. The switch's active firmware was image2, version 3.3.18.1 (image1 was 3.2.1.3). Its management interface remained 10.77.10.3/24 on VLAN 1, and routed interfaces for VLANs 20, 30, 40 and 99 were up. The switch showed default SNMPv1/v2 groups but no SNMPv3 users; default groups alone do not prove that community access is active.

The CLI help was interrogated step by step instead of assuming Cisco syntax. The operator confirmed v3, priv, read and the Default view. An attempted show snmp from configuration mode failed; exiting to privileged mode resolved it. The local engine ID existed and was left unchanged (identifier withheld). The authentication options included SHA and MD5; the SHA user help exposed DES privacy, not AES. The lab used SHA/DES with authPriv because that is what this legacy CLI exposed. DES and SHA-1 are legacy algorithms; this is not a recommendation for production deployments.

A new LABS-MONITOR group was created with a read view but no write or notification view. A monitoring-only v3 user was created using separate authentication and privacy passphrases, both omitted. The show commands confirmed V3 Auth-Priv, Default read, SHA and DES. No SNMP write privileges were granted. A copy to startup-config was recommended; no execution confirmation was captured.

## 04  |  The monitoring bridge — Direct SNMP test, dedicated configuration, and regression checks

Before Prometheus was changed, the Ubuntu host queried the Dell using Net-SNMP with the version 3 read-only identity. The test script used a private temporary configuration, prompted silently for both passphrases and removed the directory on exit. Numeric OIDs retrieved the system description, uptime and interface names. Textual MIB warnings were noisy but did not negate the successful numeric responses. This established that the switch, network path and credentials were functioning before adding the exporter.

Python was used as a configuration-generation tool, not as the network protocol. The first Python generator wrote /etc/prometheus/snmp-dell-auth.yml with the dell_v3 profile using entered credentials and restrictive permissions. File inspection showed root:prometheus and mode 0640. The existing systemd unit and startup arguments showed how Cisco used multiple configuration files. An attempt to inspect the base /etc/prometheus/snmp.yml via yaml.safe_load failed with AttributeError because the base file parsed as None. Instead of modifying the old files, a second generator created /etc/prometheus/snmp-dell-module.yml containing the dedicated dell_pc6248 module and 16 metric definitions.

The exporter dry run validated the five constituent files before the service was restarted. The existing startup configuration was backed up and extended, preserving all Cisco entries. Direct HTTP requests to the exporter then retrieved both switches' metrics. Dell returned sysUpTime 378600 ticks, port 1/0/1 operational status 1 (up), an inbound high-capacity octet counter of 4.44939076e+08 and a link speed of 1000 Mbps. The Cisco regression query also succeeded (uptime 4.642738e+07 ticks). All seven previously established services reported active. This proved that the new Dell configuration did not replace or break Cisco's monitoring.

## 05  |  Making the data persistent — Prometheus scrapes the exporter

The next link in the chain was Prometheus. Its existing configuration was backed up, then a dedicated dell-pc6248 scrape job was added using a guarded Python generator. The job points to the Dell management address as the SNMP target, tells the exporter to use the dell_v3 authentication profile and dell_pc6248 module, sets the scrape path to /snmp and relabels the original target into the instance label. The real HTTP scrape destination is 127.0.0.1:9116. The 60-second interval and 45-second timeout were chosen for the lab; the existing Cisco job was preserved. The script checks for duplicate jobs, validates the updated configuration before replacing it, and preserves file ownership and permissions. A configuration reload was requested, not a new stack installation.

The ThinkPad used SSH local forwarding to view Prometheus at localhost:9090. The user opened the Graph page, entered the PromQL queries shown below and selected Execute/Console for instantaneous results. The screenshots provide direct evidence that the Dell target was up and being scraped: up=1; 105 operational interface series; four copper ports up (1/0/1, 1/0/3, 1/0/7 and 1/0/8); all four routed VLAN interfaces up. The 105 series include physical, internal, CPU and logical interfaces, not 105 switch ports. Ports 49 and 50 showed status 6 (not present); the dashboard later excluded non-copper interfaces from the copper count.

A five-minute inbound sample on port 1/0/1 was approximately 0.0744 Mbps, and outbound approximately 0.1212 Mbps. ifInErrors showed eight cumulative errors on port 1/0/8, with the other displayed values zero. The cumulative count alone is not proof of an active error condition. SNMP uptime was 418700 hundredths of a second (1 hour, 9 minutes, 47 seconds). The captured browser evidence verifies successful collection; a separate terminal response from the configuration reload was not supplied.

### Evidence

**Figure 06.** Prometheus: Dell target is successfully scraped (up = 1).

![Prometheus: Dell target is successfully scraped (up = 1).](images/126.png)

**Figure 07.** Prometheus: 105 operational interface series; initial copper-port rows.

![Prometheus: 105 operational interface series; initial copper-port rows.](images/127.png)

**Figure 08.** Prometheus: copper interface states, including active port 1/0/3.

![Prometheus: copper interface states, including active port 1/0/3.](images/128.png)

**Figure 09.** Prometheus: remaining physical rows and internal/CPU interface entries.

![Prometheus: remaining physical rows and internal/CPU interface entries.](images/129.png)

**Figure 10.** Prometheus: internal interface entries (continued).

![Prometheus: internal interface entries (continued).](images/130.png)

**Figure 11.** Prometheus: internal interface entries (continued).

![Prometheus: internal interface entries (continued).](images/131.png)

**Figure 12.** Prometheus: routed VLANs 99, 20, 30, 40 and copper ports 7 and 8 up.

![Prometheus: routed VLANs 99, 20, 30, 40 and copper ports 7 and 8 up.](images/132.png)

**Figure 13.** Prometheus: inbound bandwidth on port 1/0/1 (approximately 0.0744 Mbps).

![Prometheus: inbound bandwidth on port 1/0/1 (approximately 0.0744 Mbps).](images/133.png)

**Figure 14.** Prometheus: outbound bandwidth on port 1/0/1 (approximately 0.1212 Mbps).

![Prometheus: outbound bandwidth on port 1/0/1 (approximately 0.1212 Mbps).](images/134.png)

**Figure 15.** Prometheus: inbound error counter for initial interface rows.

![Prometheus: inbound error counter for initial interface rows.](images/135.png)

**Figure 16.** Prometheus: inbound errors, copper rows (continued).

![Prometheus: inbound errors, copper rows (continued).](images/136.png)

**Figure 17.** Prometheus: inbound errors, remaining copper and internal rows.

![Prometheus: inbound errors, remaining copper and internal rows.](images/137.png)

**Figure 18.** Prometheus: inbound errors, internal rows (continued).

![Prometheus: inbound errors, internal rows (continued).](images/138.png)

**Figure 19.** Prometheus: inbound errors, internal rows (continued).

![Prometheus: inbound errors, internal rows (continued).](images/139.png)

**Figure 20.** Prometheus: inbound errors, VLAN rows and remaining interfaces.

![Prometheus: inbound errors, VLAN rows and remaining interfaces.](images/140.png)

**Figure 21.** Prometheus: port 1/0/8 has eight accumulated inbound errors.

![Prometheus: port 1/0/8 has eight accumulated inbound errors.](images/141.png)

**Figure 22.** Prometheus: sysUpTime equals 418700 hundredths of a second.

![Prometheus: sysUpTime equals 418700 hundredths of a second.](images/142.png)

## 06  |  The visual payoff — Grafana turns stored time series into switch health

With the data already in Prometheus, no additional SNMP connection was needed in Grafana. A Python generator produced a dashboard JSON definition with 16 panels, a Prometheus datasource placeholder, one-minute refresh and a last-hour default view. It filtered the copper interfaces by their 1/0/1–48 names and selected VLAN 20, 30, 40 and 99 separately. The administrator transferred the dashboard file to the ThinkPad and opened Grafana through localhost:3000. In Dashboards, the import workflow was opened; the JSON file was selected, the dashboard name and UID appeared, the existing prometheus datasource was selected, and Import was clicked.

The final Grafana screenshots showed the Dell ONLINE, 1.25 hours SNMP uptime, four active copper ports and 48 detected copper ports. All four routed interfaces were up. Ports 1/0/1 and 1/0/3 negotiated 1000 Mbps, and 1/0/7 and 1/0/8 negotiated 100 Mbps. Inbound and outbound bandwidth and utilization populated with live samples beginning around 11:20 on the displayed local timeline. Packet error rates were visually near zero, with some inbound discard activity; all 48 copper ports were administratively enabled. Gray down tiles reflect unused/disconnected ports, not automatically a failure. Administrative status and operational status are different concepts.

This dashboard used the existing Prometheus datasource and a separate Dell-specific job filter. The existing Cisco dashboard remained separate. The topology is now visible from two vendors through one Ubuntu-hosted monitoring stack.

### Evidence

**Figure 23.** Grafana dashboard import: selected existing Prometheus datasource.

![Grafana dashboard import: selected existing Prometheus datasource.](images/143.png)

**Figure 24.** Dell dashboard: ONLINE, 1.25 hours, four active of 48 copper ports.

![Dell dashboard: ONLINE, 1.25 hours, four active of 48 copper ports.](images/144.png)

**Figure 25.** Dell dashboard: four routed VLANs up, negotiated speeds, bandwidth.

![Dell dashboard: four routed VLANs up, negotiated speeds, bandwidth.](images/145.png)

**Figure 26.** Dell dashboard: utilization and inbound/outbound error rates.

![Dell dashboard: utilization and inbound/outbound error rates.](images/146.png)

**Figure 27.** Dell dashboard: inbound discards and administrative port statuses.

![Dell dashboard: inbound discards and administrative port statuses.](images/147.png)

**Figure 28.** Dell dashboard: administrative status of all 48 copper ports.

![Dell dashboard: administrative status of all 48 copper ports.](images/148.png)

## 07  |  Closeout — What passed and what remains optional

The primary lab objective was achieved: both physical switches can be polled through SNMPv3 from the Ubuntu monitoring server, Prometheus stores the Dell samples, and Grafana visualizes Dell switch operational health. The workflow was Switch SNMPv3 agent → SNMP Exporter → Prometheus → Grafana. Ubuntu hosts the three software services; the exporter polls the switch over UDP/161 and exposes Prometheus-format data over HTTP. Prometheus pulls and stores that data; Grafana queries Prometheus and displays it. Python generated configuration and dashboard files; the services themselves consume configuration and HTTP/SNMP, not Python scripts.

The Cisco regression scrape passed and all existing services were active. The working Finance and HR access profiles were left intact. A unified multivendor dashboard was optional and not created. The administrator declined a repeat Dell outage/recovery drill because the Cisco equivalent had already been performed; the Dell-specific recovery behavior therefore remains untested in this session. Startup configuration persistence after a reboot was not demonstrated. No new Dell-specific Alertmanager rules or alerts were verified. Lab completion refers to the collection and visualization objective, not these untested extensions.

For future work, retain confidential local backups, restrict SNMP reachability to the monitoring host where feasible, rotate the exposed Cisco credential if not done already, and favor newer encryption-capable hardware. Keep legacy SSH options limited to this device, never a global weakening of configuration. The public repository uses fictional addressing, placeholder identities, and permanently masked screenshots. Neither edition contains usable passphrases, hashes, engine identifiers, MAC addresses or credential dumps.
