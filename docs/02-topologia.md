# 02 · Topologia

O mapa completo do lab: quem se liga com quem, por qual interface, com qual endereço e por quê.

[← 01 · Conceitos](01-conceitos.md) · [README](../README.md) · Próximo: [03 · Ambiente no VirtualBox →](03-ambiente-virtualbox.md)

---

## Mapa geral

![Topologia completa do lab](img/topologia.svg)

> Versão em alta resolução para slides: [`img/topologia.png`](img/topologia.png)

A rede tem dois sites e dois caminhos entre eles:

- **Matriz:** dois roteadores, R1 e R2, dividem o gateway `10.10.10.1` por VRRP. O R1 é o principal.
- **Filial:** um roteador, R3, é o gateway `10.20.20.1` da LAN da filial.
- **Caminho principal:** o link MPLS entre R1 e R3 (custo OSPF 10).
- **Caminho de reserva:** um túnel WireGuard entre R2 e R3, por cima da internet (custo OSPF 100).
- **Gerência:** uma rede separada (host-only) liga o PC a todos os roteadores, fora do caminho do tráfego.

---

## Visão em camadas

É mais fácil entender a topologia olhando uma camada de cada vez.

| Camada | O que existe | Onde ver |
|---|---|---|
| **Física (virtual)** | 4 redes internas do VirtualBox (`lan-matriz`, `lan-filial`, `wan-mpls`, `internet`) + 1 rede host-only | [Enlaces](#enlaces-físicos-e-uplinks) |
| **IP** | 2 LANs /24, 1 enlace MPLS /30, 1 rede "internet" /24, 1 túnel /30, 3 loopbacks /32 | [Plano de endereçamento](#plano-de-endereçamento) |
| **Redundância de gateway** | VRRP VRID 10 entre R1 e R2 | [VRRP](#vrrp) |
| **Roteamento** | OSPF área 0 nos 3 roteadores | [OSPF](#ospf) |
| **Overlay** | Túnel WireGuard `wg-vpn` entre R2 e R3 | [VPN](#vpn-wireguard) |
| **Gerência** | Rede host-only 192.168.56.0/24, fora do OSPF | [Gerência](#gerência-fora-de-banda) |

---

## Enlaces físicos e uplinks

Cada "cabo" do lab é uma **rede interna do VirtualBox**: todas as placas configuradas com o mesmo nome de rede interna ficam ligadas como num switch.

| Enlace | Ponta A | Ponta B | Rede interna (VirtualBox) | Sub-rede | Função | Custo OSPF |
|---|---|---|---|---|---|---|
| LAN da matriz | R1 `ether1` (.2) | R2 `ether1` (.3) | `lan-matriz` | 10.10.10.0/24 | LAN dos usuários + vizinhança R1↔R2 + VRRP | 10 |
| LAN da filial | R3 `ether1` (.1) | hosts da filial | `lan-filial` | 10.20.20.0/24 | LAN dos usuários da filial | 10 (passiva) |
| **Uplink MPLS** | R1 `ether2` (.1) | R3 `ether2` (.2) | `wan-mpls` | 10.30.30.0/30 | **Caminho principal** matriz ↔ filial | **10** |
| **Uplink internet** | R2 `ether2` (.1) | R3 `ether3` (.2) | `internet` | 203.0.113.0/24 | Transporte (underlay) da VPN | fora do OSPF |
| **Túnel VPN** | R2 `wg-vpn` (.1) | R3 `wg-vpn` (.2) | sobre `internet` | 10.255.255.0/30 | **Caminho de reserva** | **100** |
| Gerência | R1 `ether3`, R2 `ether3`, R3 `ether4` | PC Windows | host-only (vboxnet0) | 192.168.56.0/24 | Administração (Winbox, SSH) | fora do OSPF |

> [!NOTE]
> A interface `internet` (203.0.113.0/24) **não** está no OSPF. Ela só transporta os pacotes do túnel. Quem está no OSPF é a interface do túnel, `wg-vpn`. Essa separação entre *underlay* e *overlay* é o que acontece numa VPN real pela internet.

---

## Plano de endereçamento

| Equipamento | Interface | Comentário no roteador | Endereço | Observação |
|---|---|---|---|---|
| R1-MATRIZ | `ether1` | LAN MATRIZ | 10.10.10.2/24 | Membro do VRRP |
| R1-MATRIZ | `vrrp-lan` | — | 10.10.10.1/32 | VIP (ativo enquanto R1 for Master) |
| R1-MATRIZ | `ether2` | WAN MPLS -> R3-FILIAL | 10.30.30.1/30 | |
| R1-MATRIZ | `ether3` | GERENCIA | 192.168.56.11/24 | |
| R1-MATRIZ | `loopback0` | loopback / router-id | 10.0.0.1/32 | Router-ID OSPF |
| R2-MATRIZ | `ether1` | LAN MATRIZ | 10.10.10.3/24 | Membro do VRRP |
| R2-MATRIZ | `vrrp-lan` | — | 10.10.10.1/32 | VIP (ativo se R2 virar Master) |
| R2-MATRIZ | `ether2` | INTERNET (simulada) | 203.0.113.1/24 | Underlay da VPN |
| R2-MATRIZ | `ether3` | GERENCIA | 192.168.56.12/24 | |
| R2-MATRIZ | `wg-vpn` | VPN backup -> R3-FILIAL | 10.255.255.1/30 | Porta UDP 13231 |
| R2-MATRIZ | `loopback0` | loopback / router-id | 10.0.0.2/32 | Router-ID OSPF |
| R3-FILIAL | `ether1` | LAN FILIAL | 10.20.20.1/24 | Gateway da filial |
| R3-FILIAL | `ether2` | WAN MPLS -> R1-MATRIZ | 10.30.30.2/30 | |
| R3-FILIAL | `ether3` | INTERNET (simulada) | 203.0.113.2/24 | Underlay da VPN |
| R3-FILIAL | `ether4` | GERENCIA | 192.168.56.13/24 | |
| R3-FILIAL | `wg-vpn` | VPN backup -> R2-MATRIZ | 10.255.255.2/30 | Porta UDP 13231 |
| R3-FILIAL | `loopback0` | loopback / router-id | 10.0.0.3/32 | Router-ID OSPF |
| PC Windows | host-only | — | 192.168.56.1/24 | Winbox e SSH |
| Reservado | — | — | 10.10.10.10 | Servidor de monitoramento (próxima fase) |

### Lógica do plano

| Faixa | Uso | Regra |
|---|---|---|
| `10.0.0.0/24` | Loopbacks | O último octeto é o número do roteador |
| `10.10.10.0/24` | LAN matriz | `.1` = VIP, `.2` = R1, `.3` = R2 |
| `10.20.20.0/24` | LAN filial | `.1` = R3 |
| `10.30.30.0/30` | MPLS | `.1` = matriz, `.2` = filial |
| `10.255.255.0/30` | Túnel VPN | `.1` = matriz, `.2` = filial |
| `203.0.113.0/24` | "Internet" | Faixa de documentação (RFC 5737): não colide com nenhum IP real |
| `192.168.56.0/24` | Gerência | `.1` = PC, `.1x` = roteador x |

---

## Cada roteador

### R1-MATRIZ: roteador principal

| Item | Valor |
|---|---|
| Papel | Gateway principal da matriz e ponta do MPLS |
| Router-ID | 10.0.0.1 |
| VRRP | VRID 10, prioridade **200** → **Master** |
| Vizinhos OSPF | R2 (pela LAN, `ether1`) e R3 (pelo MPLS, `ether2`) |
| Interfaces OSPF | `loopback0` (passiva), `ether1` (broadcast), `ether2` (ptp, custo 10) |

### R2-MATRIZ: roteador de reserva e ponta da VPN

| Item | Valor |
|---|---|
| Papel | Gateway reserva da matriz e ponta da VPN |
| Router-ID | 10.0.0.2 |
| VRRP | VRID 10, prioridade **100** → **Backup** |
| Vizinhos OSPF | R1 (pela LAN, `ether1`) e R3 (pela VPN, `wg-vpn`) |
| Interfaces OSPF | `loopback0` (passiva), `ether1` (broadcast), `wg-vpn` (ptp, custo 100) |

### R3-FILIAL: roteador da filial

| Item | Valor |
|---|---|
| Papel | Gateway da filial, com os dois uplinks |
| Router-ID | 10.0.0.3 |
| VRRP | Não usa (a filial tem um roteador só) |
| Vizinhos OSPF | R1 (pelo MPLS, `ether2`) e R2 (pela VPN, `wg-vpn`) |
| Interfaces OSPF | `loopback0` e `ether1` (passivas), `ether2` (ptp, custo 10), `wg-vpn` (ptp, custo 100) |

---

## VRRP

| Parâmetro | Valor |
|---|---|
| Interface física | `ether1` de R1 e R2 (LAN da matriz) |
| Interface VRRP | `vrrp-lan` |
| VRID | 10 |
| VIP | 10.10.10.1/32 |
| MAC virtual | 00:00:5E:00:01:0A |
| Versão | 3 |
| Intervalo | 1 s |
| Prioridades | R1 = 200 (Master), R2 = 100 (Backup) |
| Preempção | Sim (padrão) |

---

## OSPF

| Parâmetro | Valor |
|---|---|
| Instância | `ospf-lab`, OSPFv2 |
| Área | `backbone` (0.0.0.0) |
| Vizinhanças | R1↔R2 (LAN), R1↔R3 (MPLS), R2↔R3 (VPN): um triângulo |
| Timers MPLS e LAN matriz | 10 s / 40 s na montagem → **1 s / 4 s** depois do Teste 2 |
| Timers VPN | padrão (10 s / 40 s) |

```mermaid
graph LR
    R1["R1-MATRIZ<br/>10.0.0.1"] -- "LAN matriz · broadcast · custo 10" --- R2["R2-MATRIZ<br/>10.0.0.2"]
    R1 -- "MPLS · ptp · custo 10" --- R3["R3-FILIAL<br/>10.0.0.3"]
    R2 -- "VPN wg-vpn · ptp · custo 100" --- R3
```

Cada roteador tem exatamente **2 vizinhos Full**. Se algum tiver menos, há um enlace com problema.

---

## VPN WireGuard

| Parâmetro | R2-MATRIZ | R3-FILIAL |
|---|---|---|
| Interface | `wg-vpn` | `wg-vpn` |
| IP do túnel | 10.255.255.1/30 | 10.255.255.2/30 |
| Porta UDP local | 13231 | 13231 |
| Endpoint do peer | 203.0.113.2:13231 | 203.0.113.1:13231 |
| Allowed address | 0.0.0.0/0 | 0.0.0.0/0 |
| Keepalive | 10 s | 10 s |
| MTU | 1420 | 1420 |
| OSPF | ptp, custo 100 | ptp, custo 100 |

---

## Caminhos do tráfego

![Caminho do tráfego em cada situação](img/fluxos.svg)

| Situação | Caminho de um host da matriz até a filial | Medido |
|---|---|---|
| Normal | host → VIP (R1) → MPLS → R3 → LAN filial | — |
| MPLS em falha | host → VIP (R1) → R2 (pela LAN) → VPN → R3 → LAN filial | 1,1 s (link cai no R1) · 31,9 s → 4,4 s (falha silenciosa) |
| R1 desligado | host → VIP (agora no R2) → VPN → R3 → LAN filial | 3,4 s |
| R1 volta | volta ao caminho normal | 0 s |

Repare na situação "MPLS em falha": o R1 continua sendo o gateway (o VRRP não troca, porque o R1 está vivo), mas ele passa a encaminhar para o R2. O pacote entra no R1 e sai de novo pela mesma LAN, rumo ao R2. Isso foi confirmado pelo traceroute do Teste 1.

---

## Gerência fora de banda

| Roteador | Interface | IP | Acesso |
|---|---|---|---|
| R1-MATRIZ | `ether3` | 192.168.56.11 | `ssh admin@192.168.56.11` ou Winbox |
| R2-MATRIZ | `ether3` | 192.168.56.12 | `ssh admin@192.168.56.12` ou Winbox |
| R3-FILIAL | `ether4` | 192.168.56.13 | `ssh admin@192.168.56.13` ou Winbox |

Essas interfaces não estão no OSPF. Durante os testes, mesmo com o MPLS fora e o R1 desligado, os outros roteadores continuam acessíveis pelo PC.

---

## Decisões de projeto

| Decisão | Motivo |
|---|---|
| Dois roteadores na matriz | Elimina o ponto único de falha no gateway (o site principal concentra mais usuários) |
| VRRP em vez de HSRP | Padrão aberto, suportado pelo RouterOS e por qualquer fabricante |
| OSPF em vez de rotas estáticas | O failover acontece sozinho, sem script e sem intervenção manual |
| Custo 10 x 100 | Diferença grande e clara: a VPN só entra se o MPLS sumir |
| Tipo `ptp` nos enlaces WAN | Só existem duas pontas: sem eleição de DR, convergência mais simples |
| VPN no R2, MPLS no R1 | Cada uplink num roteador: a queda de um roteador não derruba os dois caminhos |
| Loopbacks `/32` | Identidade estável para o OSPF e para o monitoramento |
| `/30` nos enlaces ponto a ponto | Só os dois IPs necessários |
| 203.0.113.0/24 na "internet" | Faixa de documentação: nunca vai colidir com um IP real |
| Gerência separada | Acesso garantido aos roteadores mesmo com a rede de produção quebrada |
| Interface `loopback0` (não `lo`) | O RouterOS 7 já tem uma interface de sistema chamada `lo` |

---

[← 01 · Conceitos](01-conceitos.md) · [README](../README.md) · Próximo: [03 · Ambiente no VirtualBox →](03-ambiente-virtualbox.md)
