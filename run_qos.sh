#!/usr/bin/env bash
# ==============================================================================
# Multi-Class UDP QoS & Bottleneck Demonstration & Benchmarking Script
# ==============================================================================

set -e

cleanup() {
    echo "Cleaning up background processes and network..."
    sudo mn -c > /dev/null 2>&1 || true
    sudo pkill -f "udp_app.py" 2>/dev/null || true
    if [ ! -z "$TOPO_PID" ]; then
        kill $TOPO_PID 2>/dev/null || true
    fi
}

trap cleanup INT TERM EXIT

echo "[1/6] Cleaning up previous Mininet sessions..."
sudo mn -c > /dev/null 2>&1 || true

echo "[2/6] Starting Mininet topology in background..."
sudo python3 topo.py &
TOPO_PID=$!

# Wait for switch s1 to be initialized by Mininet
echo "Waiting for OpenFlow switch s1..."
until sudo ovs-ofctl -O OpenFlow13 show s1 > /dev/null 2>&1; do
    sleep 1
done
echo "Switch s1 is up!"

# Pre-create log files
touch /tmp/server_6001.log /tmp/server_6002.log /tmp/server_6003.log
touch /tmp/base_6001.log
sudo chmod 666 /tmp/server_*.log /tmp/base_6001.log

H4_PID=$(pgrep -f "mininet:h4" | head -n 1)
H3_PID=$(pgrep -f "mininet:h3" | head -n 1)
H2_PID=$(pgrep -f "mininet:h2" | head -n 1)
H1_PID=$(pgrep -f "mininet:h1" | head -n 1)

# ==============================================================================
# PHASE 1: BASELINE TEST (WITHOUT OPENFLOW QoS RULES)
# ==============================================================================
echo "=============================================================================="
echo "                   PHASE 1: RUNNING BASELINE (WITHOUT QoS)                    "
echo "=============================================================================="

# Apply basic normal forwarding only (no priority queues)
sudo ovs-ofctl -O OpenFlow13 del-flows s1
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=1,actions=NORMAL

# Start VoIP server for baseline collection
sudo mnexec -a $H4_PID pkill -f udp_app.py 2>/dev/null || true
sudo mnexec -a $H4_PID python3 -u udp_app.py server 6001 > /tmp/base_6001.log 2>&1 &
sleep 1

# Start all three traffic streams concurrently to create bottleneck congestion
sudo mnexec -a $H3_PID python3 -u udp_app.py client 10.0.0.4 6003 3 3000 &
sudo mnexec -a $H2_PID python3 -u udp_app.py client 10.0.0.4 6002 2 500 &
sudo mnexec -a $H1_PID python3 -u udp_app.py client 10.0.0.4 6001 1 100 &

echo "Measuring baseline congestion for 12 seconds..."
sleep 60

# Stop clients for baseline phase
sudo pkill -f "udp_app.py client" 2>/dev/null || true
sleep 1

echo "------------------------------------------------------------------------------"
echo "BASELINE VoIP (Port 6001) Results [Without QoS]:"
tail -n 3 /tmp/base_6001.log || echo "No baseline packets captured."
echo "------------------------------------------------------------------------------"

# ==============================================================================
# PHASE 2: MANAGED QoS TEST (WITH OPENFLOW 1.3 PRIORITY RULES)
# ==============================================================================
echo "=============================================================================="
echo "             PHASE 2: RUNNING MANAGED QoS (WITH OPENFLOW RULES)               "
echo "=============================================================================="

# Configure OpenFlow 1.3 Priority Rules on s1
sudo ovs-ofctl -O OpenFlow13 del-flows s1
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=200,ip,udp,tp_dst=6001,actions=output:4
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=100,ip,udp,tp_dst=6002,actions=output:4
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=10,ip,udp,tp_dst=6003,actions=output:4
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=1,arp,actions=NORMAL
sudo ovs-ofctl -O OpenFlow13 add-flow s1 priority=1,ip,actions=NORMAL

# Restart servers cleanly
sudo mnexec -a $H4_PID pkill -f udp_app.py 2>/dev/null || true
sudo mnexec -a $H4_PID python3 -u udp_app.py server 6001 > /tmp/server_6001.log 2>&1 &
sudo mnexec -a $H4_PID python3 -u udp_app.py server 6002 > /tmp/server_6002.log 2>&1 &
sudo mnexec -a $H4_PID python3 -u udp_app.py server 6003 > /tmp/server_6003.log 2>&1 &
sleep 2

# Launch clients with QoS rules active
sudo mnexec -a $H3_PID python3 -u udp_app.py client 10.0.0.4 6003 3 3000 &
sudo mnexec -a $H2_PID python3 -u udp_app.py client 10.0.0.4 6002 2 500 &
sudo mnexec -a $H1_PID python3 -u udp_app.py client 10.0.0.4 6001 1 100 &

echo "Running prioritized QoS traffic streams for 12 seconds..."
sleep 60

echo "=============================================================================="
echo "                           SWITCH S1 PORT STATISTICS                          "
echo "=============================================================================="
sudo ovs-ofctl -O OpenFlow13 dump-ports s1
echo "=============================================================================="
echo "MANAGED QoS VoIP (Port 6001) Results [With Priority 200]:"
tail -n 3 /tmp/server_6001.log
echo "=============================================================================="
echo "Streaming live server logs for all classes (Press Ctrl+C to exit)..."
echo "=============================================================================="

tail -f /tmp/server_6001.log /tmp/server_6002.log /tmp/server_6003.log
