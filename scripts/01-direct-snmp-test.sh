# Sanitized lab reconstruction. Replace placeholders locally.
(
    set -eu
    umask 077

    TMPDIR_SNMP=$(mktemp -d)
    trap 'rm -rf "$TMPDIR_SNMP"' EXIT

    read -rsp "Dell SNMP authentication password: " AUTH
    echo
    read -rsp "Dell SNMP privacy password: " PRIV
    echo

    printf 'defAuthPassphrase %s\ndefPrivPassphrase %s\n' \
        "$AUTH" "$PRIV" > "$TMPDIR_SNMP/snmp.conf"

    unset AUTH PRIV

    export SNMPCONFPATH="$TMPDIR_SNMP"

    echo "=== DELL SYSTEM DESCRIPTION ==="
    snmpget -v3 -l authPriv -u MONITOR_USER -a SHA -x DES \
        10.77.10.3 1.3.6.1.2.1.1.1.0

    echo "=== DELL SYSTEM UPTIME ==="
    snmpget -v3 -l authPriv -u MONITOR_USER -a SHA -x DES \
        10.77.10.3 1.3.6.1.2.1.1.3.0

    echo "=== DELL INTERFACE NAMES ==="
    snmpwalk -v3 -l authPriv -u MONITOR_USER -a SHA -x DES \
        10.77.10.3 1.3.6.1.2.1.31.1.1.1.1
)
