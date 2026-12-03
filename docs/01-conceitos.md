# 01 · Conceitos

Este documento explica, do básico, cada tecnologia usada no lab e **por que ela está ali**. Se você entender esta página, entende o lab inteiro.

[← Voltar ao README](../README.md) · Próximo: [02 · Topologia →](02-topologia.md)

---

## Sumário

1. [Endereçamento: /24, /30 e /32](#1-endereçamento-24-30-e-32)
2. [Gateway padrão](#2-gateway-padrão)
3. [Loopback e Router-ID](#3-loopback-e-router-id)
4. [VRRP: gateway redundante](#4-vrrp-gateway-redundante)
5. [OSPF: roteamento dinâmico](#5-ospf-roteamento-dinâmico)
6. [MPLS](#mpls)
7. [VPN WireGuard](#7-vpn-wireguard)
8. [Convergência: o que acontece durante uma falha](#8-convergência-o-que-acontece-durante-uma-falha)
9. [Gerência fora de banda, SNMP e syslog](#9-gerência-fora-de-banda-snmp-e-syslog)
10. [Glossário rápido](#10-glossário-rápido)

---

## 1. Endereçamento: /24, /30 e /32

O número depois da barra (a "máscara" em notação CIDR) diz quantos bits do endereço identificam a **rede**. O que sobra identifica os **hosts**.

| Máscara | Endereços | Hosts usáveis | Onde foi usada no lab | Por quê |
|---|---|---|---|---|
| `/24` (255.255.255.0) | 256 | 254 | LANs da matriz e da filial, rede "internet" | Cabe uma rede de escritório inteira |
| `/30` (255.255.255.252) | 4 | 2 | Link MPLS e túnel VPN | Enlace ponto a ponto: só existem duas pontas, então não se desperdiçam IPs |
| `/32` (255.255.255.255) | 1 | 1 | Loopbacks e o IP virtual do VRRP | Identifica um único endereço, que não pertence a nenhum cabo |

Exemplo do MPLS: `10.30.30.0/30` tem os endereços .0 (rede), .1 (R1), .2 (R3) e .3 (broadcast).

---

## 2. Gateway padrão

Um computador só sabe falar diretamente com quem está na mesma rede. Para qualquer outro destino, ele entrega o pacote ao **gateway padrão**, o roteador da sua LAN.

Isso cria um problema: se o gateway é um roteador só e ele morre, a LAN inteira fica sem saída, mesmo que exista outro roteador funcionando ao lado. É esse problema que o VRRP resolve.

---

## 3. Loopback e Router-ID

Uma **loopback** é uma interface virtual, que não depende de cabo nenhum. Por isso ela **nunca cai** enquanto o roteador estiver ligado.

No lab, cada roteador tem uma loopback chamada `loopback0` (no RouterOS, uma *bridge* vazia), com um IP `/32`:

| Roteador | loopback0 |
|---|---|
| R1-MATRIZ | 10.0.0.1/32 |
| R2-MATRIZ | 10.0.0.2/32 |
| R3-FILIAL | 10.0.0.3/32 |

Ela tem dois usos:

- **Router-ID do OSPF.** Cada roteador precisa de uma "identidade" única dentro do OSPF. Usar o IP da loopback deixa essa identidade estável e fácil de reconhecer.
- **Endereço de gerência e monitoramento.** A loopback é anunciada no OSPF, então é alcançável por qualquer caminho que estiver de pé. Se o MPLS cair, o `10.0.0.3` do R3 continua respondendo pela VPN.

> [!NOTE]
> O RouterOS 7 já tem uma interface de sistema chamada `lo`. Por isso a nossa se chama `loopback0`: criar outra interface com o nome `lo` daria erro.

---

## 4. VRRP: gateway redundante

**VRRP** (*Virtual Router Redundancy Protocol*, RFC 5798) faz dois ou mais roteadores dividirem **um único IP de gateway**. Os hosts configuram esse IP como gateway e nunca ficam sabendo qual roteador está respondendo.

### Como funciona

| Conceito | No lab | O que significa |
|---|---|---|
| **VRID** (Virtual Router ID) | `10` | Número do "grupo" VRRP. R1 e R2 precisam usar o mesmo. |
| **IP virtual (VIP)** | `10.10.10.1/32` | O gateway dos hosts. Não pertence fisicamente a nenhum roteador. |
| **MAC virtual** | `00:00:5E:00:01:0A` | MAC fixo derivado do VRID: `00:00:5E:00:01:` + VRID em hexadecimal (10 = `0A`). |
| **Prioridade** | R1 = 200, R2 = 100 | Quem tem a maior prioridade vira **Master**. |
| **Master** | R1 | Responde pelo VIP e pelo MAC virtual. |
| **Backup** | R2 | Fica escutando. Se o Master sumir, assume. |
| **Intervalo de anúncio** | 1 s | O Master avisa "estou vivo" a cada 1 s. |
| **Preempção** | ligada (padrão) | Quando o R1 volta, ele retoma o papel de Master. |

### Quanto tempo o Backup espera

O Backup declara o Master morto depois do *Master Down Interval*:

```
Master Down Interval = 3 × intervalo de anúncio + Skew Time
Skew Time            = ((256 − prioridade) × intervalo) / 256
```

Para o R2 (prioridade 100, intervalo 1 s): `3 × 1 + (156 / 256) ≈ 3,6 s`. Por isso o Teste 3 mediu **3,4 s**.

### Por que o MAC virtual importa

Quando o R2 assume, ele passa a responder pelo **mesmo IP e o mesmo MAC**. Os computadores da LAN não precisam atualizar nada (nem a tabela ARP). Para eles, o gateway simplesmente continuou funcionando.

> [!IMPORTANT]
> No VirtualBox, a placa de rede precisa estar em **modo promíscuo "Permitir tudo"** para aceitar quadros endereçados ao MAC virtual. Sem isso, os dois roteadores não se escutam e **ambos viram Master**.

### Flags no RouterOS

| Flag | Significado |
|---|---|
| `R` | *Running*: a interface VRRP está ativa |
| `M` | *Master*: este roteador é o dono do VIP agora |
| `B` | *Backup*: está de reserva (o Winbox mostra o `B`) |

> **VRRP x HSRP:** o HSRP faz a mesma coisa, mas é proprietário da Cisco. O VRRP é o padrão aberto e funciona entre fabricantes.

---

## 5. OSPF: roteamento dinâmico

**OSPF** (*Open Shortest Path First*, RFC 2328) é um protocolo de roteamento do tipo **link-state**. Cada roteador descreve os seus próprios enlaces para todos os outros. Assim, todos montam o **mesmo mapa da rede** e calculam, cada um, o melhor caminho até cada destino.

### Os pedaços do OSPF

| Conceito | No lab | O que significa |
|---|---|---|
| **Área** | Área 0 (`backbone`) | Agrupamento de roteadores. Redes pequenas usam só a área 0. |
| **Router-ID** | 10.0.0.1, .2, .3 | Identidade única de cada roteador. |
| **Hello** | 10 s (padrão) → 1 s (ajustado) | Mensagem periódica "estou vivo" enviada aos vizinhos. |
| **Dead interval** | 40 s (padrão) → 4 s (ajustado) | Tempo sem hellos até o vizinho ser declarado morto. |
| **Vizinho (neighbor)** | 2 por roteador | Outro roteador OSPF no mesmo enlace. |
| **LSA** (*Link State Advertisement*) | — | O "anúncio" que cada roteador envia descrevendo seus enlaces. |
| **LSDB** | — | O banco com todos os LSAs: é o mapa da rede. |
| **SPF** (algoritmo de Dijkstra) | — | O cálculo do caminho mais curto a partir do mapa. |
| **Custo** | MPLS = 10, VPN = 100 | "Peso" de cada enlace. O caminho com **menor soma** vence. |
| **Interface passiva** | loopbacks e LAN da filial | A rede é anunciada, mas o roteador não procura vizinhos ali. |

### Estados de um vizinho

Até virar **Full**, dois roteadores passam por: `Down → Init → 2-Way → ExStart → Exchange → Loading → Full`. Na prática, olhe só o final: **Full significa que os dois sincronizaram o mapa** e a vizinhança está saudável.

### Como o custo define o caminho

Da matriz (R1) até a LAN da filial:

| Caminho | Soma dos custos | Resultado |
|---|---|---|
| R1 → MPLS → R3 | 10 + 10 (LAN filial) = **20** | Escolhido |
| R1 → LAN → R2 → VPN → R3 | 10 + 100 + 10 = **120** | Reserva |

Enquanto o MPLS existir, a VPN não carrega tráfego. Se o MPLS sumir do mapa, o próximo melhor caminho entra sozinho.

> No RouterOS, o custo padrão de toda interface OSPF é 10. Por isso só a VPN precisou de custo explícito (100). Mesmo assim, o MPLS foi marcado com `cost=10` para deixar a intenção clara.

### Tipos de rede: broadcast x ptp

- **broadcast** (padrão em Ethernet): usado na LAN da matriz, onde R1 e R2 dividem o mesmo segmento. Elege um DR/BDR para organizar a troca de LSAs.
- **ptp** (*point-to-point*): usado no MPLS e na VPN, onde só existem duas pontas. É mais simples e rápido, sem eleição de DR.

### O detalhe que explicou o Teste 1: a checagem bidirecional

No SPF, o OSPF só usa um enlace se **as duas pontas o anunciarem**. Quando o cabo do R1 caiu, o R1 tirou o MPLS do seu LSA e espalhou esse LSA novo pela rota que sobrou (LAN → R2 → VPN → R3). O R3 recebeu, viu que o R1 não anunciava mais o enlace e parou de usar o MPLS, **mesmo com o vizinho ainda aparecendo como Full**. Resultado: 1,1 s, e não 40 s.

---

## MPLS

**MPLS** (*Multiprotocol Label Switching*) é a tecnologia que as operadoras usam dentro da própria rede para encaminhar o tráfego de clientes por **rótulos** (labels), e não por endereço IP. O serviço mais comum vendido às empresas é a **VPN MPLS de camada 3 (L3VPN)**: cada filial recebe um circuito, e todas as filiais da empresa se enxergam de forma privada, isoladas dos outros clientes.

### O que o cliente vê

Do lado do cliente, **o MPLS é só um link IP**. O roteador da empresa (o CE, *Customer Edge*) se liga ao equipamento da operadora (o PE, *Provider Edge*) e troca rotas, normalmente por BGP ou rota estática. Os rótulos ficam todos dentro da operadora.

### Como o lab simula isso

No lab, o "MPLS" é um enlace `/30` direto entre o R1 e o R3 (a rede interna `wan-mpls` do VirtualBox), com custo OSPF 10. **Não há rótulos configurados**, e isso é intencional: o objetivo é estudar o comportamento do cliente quando o circuito da operadora falha.

### Por que existe a "falha silenciosa"

Num circuito real, a porta do roteador do cliente está ligada a um equipamento local da operadora. Se a falha acontece **dentro da operadora** (no backbone, em outro PE), a porta do cliente continua com link *up*. O roteador não tem como saber que o tráfego está morrendo no meio do caminho. Só o protocolo de roteamento percebe, quando os hellos param de chegar. Foi exatamente isso que o Teste 1B simulou.

---

## 7. VPN WireGuard

**WireGuard** é um protocolo de VPN moderno, simples e rápido. Ele cria um **túnel criptografado sobre UDP** entre dois pontos, por cima de qualquer rede, inclusive a internet.

### Os pedaços do WireGuard

| Conceito | No lab | O que significa |
|---|---|---|
| **Interface** | `wg-vpn` | A "placa de rede virtual" do túnel. Tem IP próprio (10.255.255.1 no R2, .2 no R3). |
| **Chave privada** | gerada pelo roteador | Fica só no roteador. Nunca é compartilhada. |
| **Chave pública** | trocada entre R2 e R3 | Identifica o roteador para o outro lado. Cada um cadastra a chave pública do outro. |
| **Peer** | R3 (no R2) e R2 (no R3) | O outro lado do túnel. |
| **Endpoint** | 203.0.113.2 / .1, porta 13231 | Endereço "real" (na internet) onde o peer está. |
| **Allowed address** | `0.0.0.0/0` | Quais destinos podem passar pelo túnel (*cryptokey routing*). |
| **Persistent keepalive** | 10 s | Pacote periódico que mantém o túnel ativo, útil atrás de NAT. |
| **MTU** | 1420 | O túnel adiciona até 80 bytes de cabeçalho; 1500 − 80 = 1420 evita fragmentação. |

### Underlay e overlay

- **Underlay** é a rede por onde o túnel trafega: a rede `internet` (203.0.113.0/24).
- **Overlay** é a rede dentro do túnel: `10.255.255.0/30`, onde o OSPF forma vizinhança.

### OSPF dentro do WireGuard

O WireGuard é um túnel de camada 3, sem broadcast nem multicast "de verdade". Para o OSPF funcionar sobre ele no RouterOS, são necessários dois ajustes:

1. **`type=ptp`** no template OSPF da interface `wg-vpn`.
2. **`allowed-address` que inclua `224.0.0.5`**, o endereço multicast dos hellos do OSPF. O `0.0.0.0/0` cobre isso.

---

## 8. Convergência: o que acontece durante uma falha

**Convergência** é o tempo entre a falha e o momento em que todos os roteadores voltaram a concordar sobre o caminho. Ela tem quatro etapas:

1. **Detecção:** alguém percebe que algo caiu (link down, fim do dead interval, fim do Master Down Interval do VRRP).
2. **Propagação:** o roteador que percebeu espalha um LSA novo.
3. **Cálculo:** cada roteador roda o SPF de novo.
4. **Instalação:** a rota nova entra na tabela de encaminhamento.

No lab, as etapas 2 a 4 levam frações de segundo. **Quase todo o tempo de queda é a detecção.** Por isso os resultados dependem tanto de *como* a falha acontece:

```mermaid
sequenceDiagram
    participant R1 as R1 (matriz)
    participant OP as Operadora MPLS
    participant R3 as R3 (filial)

    Note over R1,R3: Caso A: cabo do R1 cai (Teste 1)
    R1->>R1: ether2 fica down na hora
    R1-->>R3: LSA novo sem o MPLS (via R2 e VPN)
    R3->>R3: SPF descarta o MPLS (checagem bidirecional)
    Note over R1,R3: Rede converge em cerca de 1 s

    Note over R1,R3: Caso B: falha silenciosa dentro da operadora (Teste 1B)
    R1->>OP: hello
    OP--xR3: perdido
    R3->>OP: hello
    OP--xR1: perdido
    Note over R1,R3: ether2 continua UP nos dois lados
    Note over R1,R3: Ninguém anuncia nada até o dead interval vencer
    R3->>R3: dead interval (40 s) vence, vizinho R1 morto
    Note over R1,R3: Rede converge em cerca de 32 s
```

### Como acelerar a detecção

| Técnica | Detecção típica | Observação |
|---|---|---|
| Timers padrão (10 s / 40 s) | até 40 s | Seguro, mas lento para WAN |
| Timers ajustados (1 s / 4 s) | até 4 s | Usado no Teste 2. Exige os mesmos valores nas duas pontas. |
| **BFD** (RFC 5880) | menos de 1 s | Protocolo dedicado a detectar falhas. O OSPF usa o BFD como "alarme". |

> [!WARNING]
> Timers agressivos têm custo: num link instável, eles podem derrubar a vizinhança à toa (*flapping*). O ajuste deve ser feito link a link, considerando a qualidade do circuito.

---

## 9. Gerência fora de banda, SNMP e syslog

- **Gerência fora de banda (out-of-band):** cada roteador tem uma interface só para administração (`ether3` ou `ether4`, na rede host-only `192.168.56.0/24`). Ela não participa do OSPF. Assim, você continua acessando o roteador mesmo quando a rede de produção está quebrada, inclusive durante os testes.
- **SNMP:** protocolo para consultar o estado do equipamento (interfaces, tráfego, CPU). Configurado com a community `noc-lab`, liberada só para `10.10.10.10`.
- **Syslog:** os roteadores enviam seus eventos ("link down", mudanças do OSPF e do VRRP) para um servidor central, `10.10.10.10:514`.

SNMP e syslog ficaram **preparados** para a próxima fase do lab (monitoramento com Zabbix). Eles não interferem nos testes.

---

## 10. Glossário rápido

| Termo | Significado |
|---|---|
| CHR | *Cloud Hosted Router*: o RouterOS da MikroTik para máquina virtual |
| RouterOS | Sistema operacional dos roteadores MikroTik |
| Winbox | Programa gráfico de administração do RouterOS |
| CE / PE | Roteador do cliente (*Customer Edge*) / da operadora (*Provider Edge*) |
| DR / BDR | Roteador designado / designado reserva do OSPF em redes broadcast |
| Failover | Troca automática para o caminho ou equipamento reserva |
| Failback | Volta ao caminho ou equipamento principal |
| Preempção | No VRRP, o roteador de maior prioridade retoma o papel de Master quando volta |
| Flapping | Vizinhança ou link que cai e volta repetidamente |
| TTL | *Time To Live*: diminui 1 a cada roteador. No ping, o TTL caindo de 64 para 63 mostra um salto a mais no caminho |
| Underlay / Overlay | Rede física por baixo do túnel / rede lógica dentro do túnel |
| RFC 5737 | Define faixas reservadas para documentação, como `203.0.113.0/24` |

---

[← Voltar ao README](../README.md) · Próximo: [02 · Topologia →](02-topologia.md)
