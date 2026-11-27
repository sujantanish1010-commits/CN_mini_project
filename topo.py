#!/usr/bin/python
from mininet.topo import Topo
from mininet.net import Mininet
from mininet.node import Controller, OVSKernelSwitch
from mininet.link import TCLink
from mininet.cli import CLI
from mininet.log import setLogLevel

class ProjectTopo(Topo):
    def build(self):
        s1 = self.addSwitch('s1', protocols='OpenFlow13')

        h1 = self.addHost('h1', ip='10.0.0.1/24') 
        h2 = self.addHost('h2', ip='10.0.0.2/24') 
        h3 = self.addHost('h3', ip='10.0.0.3/24') 
        server = self.addHost('h4', ip='10.0.0.4/24')

        self.addLink(h1, s1, bw=100, delay='2ms')
        self.addLink(h2, s1, bw=100, delay='5ms')
        self.addLink(h3, s1, bw=100, delay='10ms')

        self.addLink(s1, server, bw=5, delay='15ms', max_queue_size=50)

def run():
    net = Mininet(topo=ProjectTopo(), switch=OVSKernelSwitch, controller=Controller, link=TCLink)
    net.start()
    print("*** Mininet running. Use CLI to test.")
   
    import time
    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        net.stop()

if __name__ == '__main__':
    setLogLevel('info')
    run()
