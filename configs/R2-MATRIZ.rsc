# =====================================================================
# R2-MATRIZ  ·  roteador BACKUP da matriz + ponta da VPN  ·  CHR RouterOS 7
# ---------------------------------------------------------------------
# ether1 = LAN MATRIZ  (VirtualBox: rede interna "lan-matriz")
# ether2 = INTERNET    (VirtualBox: rede interna "internet")  203.0.113.0/24
# ether3 = GERENCIA    (VirtualBox: host-only 192.168.56.0/24)
# wg-vpn = túnel WireGuard até o R3-FILIAL (caminho de backup)
#
# Testado em: MikroTik CHR RouterOS 7.24.7 (VirtualBox)
# Uso: rode UMA vez num CHR zerado.
#   scp R2-MATRIZ.rsc admin@192.168.56.12:/
#   /import file-name=R2-MATRIZ.rsc verbose=yes
# Depois, adicione o peer WireGuard (comando no fim deste arquivo).
# =====================================================================

/system identity set name=R2-MATRIZ
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]

/interface ethernet
set [find default-name=ether1] comment="LAN MATRIZ"
set [find default-name=ether2] comment="INTERNET (simulada)"
set [find default-name=ether3] comment="GERENCIA"
/interface bridge add name=loopback0 comment="loopback / router-id"
/interface wireguard add name=wg-vpn listen-port=13231 mtu=1420 comment="VPN backup -> R3-FILIAL"

/ip address
add address=10.0.0.2/32 interface=loopback0 comment="loopback"
add address=10.10.10.3/24 interface=ether1 comment="LAN MATRIZ"
add address=203.0.113.1/24 interface=ether2 comment="INTERNET"
add address=10.255.255.1/30 interface=wg-vpn comment="TUNEL VPN"
:if ([:len [/ip address find address="192.168.56.12/24"]] = 0) do={
  /ip address add address=192.168.56.12/24 interface=ether3 comment="GERENCIA"
}

# --- VRRP: mesmo VRID e mesmo VIP do R1, prioridade menor = BACKUP ---
/interface vrrp add name=vrrp-lan interface=ether1 vrid=10 priority=100 interval=1s comment="gateway LAN matriz"
/ip address add address=10.10.10.1/32 interface=vrrp-lan comment="VIP gateway"

# --- OSPF: a VPN tem custo 100, então só é usada se o MPLS (custo 10) cair ---
/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.2
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template
add area=backbone interfaces=loopback0 passive comment="loopback"
add area=backbone interfaces=ether1 comment="LAN matriz"
add area=backbone interfaces=wg-vpn type=ptp cost=100 comment="VPN backup"

/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Matriz"

/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.2
/system logging
add topics=info action=noc
add topics=warning action=noc
add topics=error action=noc
add topics=critical action=noc

:put "R2-MATRIZ configurado."
:put "1) Copie a public-key abaixo e use no R3-FILIAL:"
/interface wireguard print proplist=name,public-key
:put "2) Com a chave do R3 em maos, rode aqui:"
:put "/interface wireguard peers add interface=wg-vpn public-key=\"CHAVE_PUBLICA_DO_R3\" endpoint-address=203.0.113.2 endpoint-port=13231 allowed-address=0.0.0.0/0 persistent-keepalive=10s"
