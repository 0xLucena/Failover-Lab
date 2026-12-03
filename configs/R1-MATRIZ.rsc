# =====================================================================
# R1-MATRIZ  ·  roteador PRINCIPAL da matriz  ·  MikroTik CHR RouterOS 7
# ---------------------------------------------------------------------
# ether1 = LAN MATRIZ  (VirtualBox: rede interna "lan-matriz")
# ether2 = WAN MPLS    (VirtualBox: rede interna "wan-mpls")  -> R3
# ether3 = GERENCIA    (VirtualBox: host-only 192.168.56.0/24)
#
# Testado em: MikroTik CHR RouterOS 7.24.7 (VirtualBox)
# Uso: rode UMA vez num CHR zerado.
#   scp R1-MATRIZ.rsc admin@192.168.56.11:/
#   /import file-name=R1-MATRIZ.rsc verbose=yes
# Para recomeçar do zero: /system reset-configuration no-defaults=yes
# =====================================================================

/system identity set name=R1-MATRIZ
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]

# --- Interfaces (o comentário vira o ifAlias que aparece no Zabbix) ---
/interface ethernet
set [find default-name=ether1] comment="LAN MATRIZ"
set [find default-name=ether2] comment="WAN MPLS -> R3-FILIAL"
set [find default-name=ether3] comment="GERENCIA"
/interface bridge add name=loopback0 comment="loopback / router-id"

# --- Endereços ---
/ip address
add address=10.0.0.1/32 interface=loopback0 comment="loopback"
add address=10.10.10.2/24 interface=ether1 comment="LAN MATRIZ"
add address=10.30.30.1/30 interface=ether2 comment="WAN MPLS"
:if ([:len [/ip address find address="192.168.56.11/24"]] = 0) do={
  /ip address add address=192.168.56.11/24 interface=ether3 comment="GERENCIA"
}

# --- VRRP: gateway virtual 10.10.10.1 da LAN (R1 = MASTER, prioridade 200) ---
/interface vrrp add name=vrrp-lan interface=ether1 vrid=10 priority=200 interval=1s comment="gateway LAN matriz"
/ip address add address=10.10.10.1/32 interface=vrrp-lan comment="VIP gateway"

# --- OSPF (área 0) ---
/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.1
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template
add area=backbone interfaces=loopback0 passive comment="loopback"
add area=backbone interfaces=ether1 comment="LAN matriz"
# Timers padrão (hello 10s / dead 40s) de propósito: o Teste 1 mede isso.
add area=backbone interfaces=ether2 type=ptp cost=10 comment="MPLS principal"

# --- SNMP para o Zabbix (só aceita o 10.10.10.10) ---
/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Matriz"

# --- Syslog para o Zabbix ---
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.1
/system logging
add topics=info action=noc
add topics=warning action=noc
add topics=error action=noc
add topics=critical action=noc

:put "R1-MATRIZ configurado. Confira: /routing ospf neighbor print  e  /interface vrrp print"
