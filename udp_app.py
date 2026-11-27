#!/usr/bin/env python3
import socket
import sys
import time
import struct

FMT = "!QdB"
PAYLOAD_SIZE = 1024

def server_mode(port):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(('0.0.0.0', port))
    print(f"[*] UDP Server listening on port {port}...")

    stats = {}
    while True:
        data, addr = s.recvfrom(2048)
        recv_time = time.time()
        if len(data) < struct.calcsize(FMT):
            continue
        seq, send_time, class_id = struct.unpack(FMT, data[:struct.calcsize(FMT)])

        if class_id not in stats:
            stats[class_id] = {'received': 0, 'total_latency': 0.0}

        stats[class_id]['received'] += 1
        latency = (recv_time - send_time) * 1000.0 # ms
        stats[class_id]['total_latency'] += latency

        if stats[class_id]['received'] % 50 == 0:
            avg_lat = stats[class_id]['total_latency'] / stats[class_id]['received']
            print(f"[Server] Class {class_id} | Packets: {stats[class_id]['received']} | Avg Latency: {avg_lat:.2f} ms")

def client_mode(server_ip, server_port, class_id, rate_pps):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    seq = 0
    interval = 1.0 / rate_pps
    print(f"[*] Starting UDP Client for Class {class_id} -> {server_ip}:{server_port} at {rate_pps} pps")

    try:
        while True:
            send_time = time.time()
            payload = struct.pack(FMT, seq, send_time, class_id) + b'X' * (PAYLOAD_SIZE - struct.calcsize(FMT))
            s.sendto(payload, (server_ip, server_port))
            seq += 1
            time.sleep(interval)
    except KeyboardInterrupt:
        print(f"\n[Client] Class {class_id} stopped.")

if __name__ == '__main__':
    if sys.argv[1] == 'server':
        server_mode(int(sys.argv[2]))
    elif sys.argv[1] == 'client':
        client_mode(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5]))
