# =====================================================================
# R3-FILIAL  ·  roteador da filial  ·  MikroTik CHR RouterOS 7
# ---------------------------------------------------------------------
# ether1 = LAN FILIAL  (VirtualBox: rede interna "lan-filial")
# ether2 = WAN MPLS    (VirtualBox: rede interna "wan-mpls")   -> R1
# ether3 = INTERNET    (VirtualBox: rede interna "internet")   203.0.113.0/24
# ether4 = GERENCIA    (VirtualBox: host-only 192.168.56.0/24)
# wg-vpn = túnel WireGuard até o R2-MATRIZ (caminho de backup)
#
# Testado em: MikroTik CHR RouterOS 7.24.7 (VirtualBox)
# Uso: rode UMA vez num CHR zerado.
#   scp R3-FILIAL.rsc admin@192.168.56.13:/
#   /import file-name=R3-FILIAL.rsc verbose=yes
# Depois, adicione o peer WireGuard (comando no fim deste arquivo).
# =====================================================================

/system identity set name=R3-FILIAL
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]

/interface ethernet
set [find default-name=ether1] comment="LAN FILIAL"
set [find default-name=ether2] comment="WAN MPLS -> R1-MATRIZ"
set [find default-name=ether3] comment="INTERNET (simulada)"
set [find default-name=ether4] comment="GERENCIA"
/interface bridge add name=loopback0 comment="loopback / router-id"
/interface wireguard add name=wg-vpn listen-port=13231 mtu=1420 comment="VPN backup -> R2-MATRIZ"

/ip address
add address=10.0.0.3/32 interface=loopback0 comment="loopback"
add address=10.20.20.1/24 interface=ether1 comment="LAN FILIAL"
add address=10.30.30.2/30 interface=ether2 comment="WAN MPLS"
add address=203.0.113.2/24 interface=ether3 comment="INTERNET"
add address=10.255.255.2/30 interface=wg-vpn comment="TUNEL VPN"
:if ([:len [/ip address find address="192.168.56.13/24"]] = 0) do={
  /ip address add address=192.168.56.13/24 interface=ether4 comment="GERENCIA"
}

/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.3
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template
add area=backbone interfaces=loopback0 passive comment="loopback"
add area=backbone interfaces=ether1 passive comment="LAN filial"
# Timers padrão (hello 10s / dead 40s) de propósito: o Teste 1 mede isso.
add area=backbone interfaces=ether2 type=ptp cost=10 comment="MPLS principal"
add area=backbone interfaces=wg-vpn type=ptp cost=100 comment="VPN backup"

/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Filial"

/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.3
/system logging
add topics=info action=noc
add topics=warning action=noc
add topics=error action=noc
add topics=critical action=noc

:put "R3-FILIAL configurado."
:put "1) Copie a public-key abaixo e use no R2-MATRIZ:"
/interface wireguard print proplist=name,public-key
:put "2) Com a chave do R2 em maos, rode aqui:"
:put "/interface wireguard peers add interface=wg-vpn public-key=\"CHAVE_PUBLICA_DO_R2\" endpoint-address=203.0.113.1 endpoint-port=13231 allowed-address=0.0.0.0/0 persistent-keepalive=10s"
