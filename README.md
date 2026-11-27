# SDN-Based Multi-Class QoS & Bottleneck Flow Control

A Computer Networks mini project (SDN-Socket Programming) that combines a custom **UDP socket application** with an **OpenFlow 1.3 switch in Mininet**. Three traffic classes (VoIP, Video, Bulk) compete for a deliberately throttled 5 Mbps link, and OpenFlow priority rules on the switch are compared against an unmanaged best-effort baseline.

## Repository Contents

| File | Description |
|------|-------------|
| `topo.py` | Mininet topology: one OpenFlow 1.3 OVS switch (`s1`), four hosts, bandwidth/delay-shaped links |
| `udp_app.py` | UDP client/server application that generates traffic and measures one-way latency |
| `run_qos.sh` | Orchestration script: starts the topology, runs the baseline and managed phases, prints results |

## Architecture

```
h1 (VoIP,  10.0.0.1) --100 Mbps, 2 ms--\
h2 (Video, 10.0.0.2) --100 Mbps, 5 ms---+-- s1 (OVS, OpenFlow 1.3) --5 Mbps, 15 ms, queue 50-- h4 (Server, 10.0.0.4)
h3 (Bulk,  10.0.0.3) --100 Mbps, 10 ms-/
```

| Class | Host | UDP port | Rate | Approx. load |
|-------|------|----------|------|--------------|
| 1 - VoIP | h1 | 6001 | 100 pps | 0.82 Mbps |
| 2 - Video | h2 | 6002 | 500 pps | 4.10 Mbps |
| 3 - Bulk | h3 | 6003 | 3,000 pps | 24.58 Mbps |

Combined demand (about 29.5 Mbps) is roughly 6x the bottleneck capacity, so the `s1` to `h4` link is always congested.

### UDP Application (`udp_app.py`)

- Each datagram is **1,024 bytes**: a header packed with `struct` format `!QdB` (8-byte sequence number, 8-byte send timestamp, 1-byte class ID) followed by padding.
- **Server mode** binds to a UDP port, unpacks each datagram, computes one-way latency `(recv_time - send_time) * 1000` ms, and prints a per-class running average every 50 packets.
- **Client mode** sends datagrams at a fixed packets-per-second rate.

### OpenFlow Rules (installed on `s1` by `run_qos.sh`)

| Priority | Match | Action | Purpose |
|----------|-------|--------|---------|
| 200 | `ip,udp,tp_dst=6001` | `output:4` | VoIP (high) |
| 100 | `ip,udp,tp_dst=6002` | `output:4` | Video (medium) |
| 10 | `ip,udp,tp_dst=6003` | `output:4` | Bulk (low) |
| 1 | `arp` | `NORMAL` | ARP fallback |
| 1 | `ip` | `NORMAL` | IP fallback |

The **baseline** phase flushes all flows and installs only `priority=1,actions=NORMAL` (plain best-effort forwarding).

## Requirements

- Linux (Ubuntu recommended) with root/`sudo` access
- [Mininet](http://mininet.org/) (with its default controller)
- Open vSwitch (`ovs-ofctl`, kernel datapath)
- Python 3

## How to Run

### Full automated experiment

```bash
git clone https://github.com/sujantanish1010-commits/CN_mini_project
cd CN_mini_project
chmod +x run_qos.sh
sudo ./run_qos.sh
```

The script will:

1. Clean up any previous Mininet session (`mn -c`).
2. Start `topo.py` in the background and wait for `s1`.
3. **Phase 1 (baseline):** install the single `NORMAL` rule, start all three clients, run for 60 s, and print the VoIP latency from the server log.
4. **Phase 2 (managed QoS):** install the priority rules, restart servers on ports 6001-6003, run all clients for 60 s, then print `ovs-ofctl dump-ports s1`.
5. Stream the live server logs. Press `Ctrl+C` to stop; the script cleans up Mininet and the background processes.

Logs are written to `/tmp/base_6001.log` (baseline) and `/tmp/server_600{1,2,3}.log` (managed).

### Manual usage

Start the topology and open a Mininet shell on its own:

```bash
sudo python3 topo.py
```

The application can also be run by hand from the Mininet CLI (for example `mn` with `h4 python3 udp_app.py server 6001 &`):

```bash
# Server (on h4): python3 udp_app.py server <port>
python3 udp_app.py server 6001

# Client: python3 udp_app.py client <server_ip> <port> <class_id> <rate_pps>
python3 udp_app.py client 10.0.0.4 6001 1 100
```

### Inspecting the switch

```bash
sudo ovs-ofctl -O OpenFlow13 dump-flows s1    # installed flow rules
sudo ovs-ofctl -O OpenFlow13 dump-ports s1    # per-port packet/byte counters
```

## Results Summary

Measured over the 5 Mbps bottleneck under concurrent load (see the Deliverable 2 report for the full analysis):

| Class | Baseline latency | Managed QoS latency |
|-------|------------------|---------------------|
| VoIP (6001) | 140.61 ms | 122.44 ms |
| Video (6002) | 140.95 ms | 103.51 ms |
| Bulk (6003) | 140.61 ms | 109.20 ms |

## Notes

- The managed phase classifies traffic by UDP destination port using flow priorities; it does not configure separate egress queues.
- `run_qos.sh` runs two 60-second phases, so a full run takes a little over two minutes.
- Run `sudo mn -c` if a previous session was left behind.
