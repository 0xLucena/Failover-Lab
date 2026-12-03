# 04 · Configuração dos roteadores

A configuração completa de R1, R2 e R3, bloco a bloco, com o que cada comando faz e por quê.

[← 03 · Ambiente no VirtualBox](03-ambiente-virtualbox.md) · [README](../README.md) · Próximo: [05 · Winbox →](05-winbox.md)

---

## Como ler os comandos do RouterOS

Todo comando tem três partes:

```
/ip address   add   address=10.10.10.2/24 interface=ether1
└── menu ──┘  └ação┘ └────────── parâmetros ──────────┘
```

| Elemento | Exemplo | Significado |
|---|---|---|
| Menu | `/routing ospf interface-template` | Onde a configuração mora (como uma pasta) |
| Ação | `add`, `set`, `remove`, `print` | Criar, alterar, apagar, listar |
| Parâmetro | `cost=10` | Valor de uma propriedade |
| `[find ...]` | `[find default-name=ether1]` | Seleciona itens por uma propriedade, em vez do número da linha |
| `comment="..."` | `comment="MPLS principal"` | Texto livre. No lab, os comentários também servem para achar itens depois (`[find comment=...]`) |

> [!TIP]
> A tecla **Tab** completa comandos. Digite `/ip add` + Tab e o RouterOS completa para `/ip address`.

### Duas formas de aplicar

1. **Bloco a bloco (recomendado para aprender):** cole cada bloco abaixo no terminal (SSH ou Winbox → New Terminal) e confira o resultado.
2. **Arquivo inteiro:** copie o `.rsc` da pasta [`configs/`](../configs) para o roteador e importe:

```
scp configs\R1-MATRIZ.rsc admin@192.168.56.11:/
```

```
/import file-name=R1-MATRIZ.rsc verbose=yes
```

> [!IMPORTANT]
> Cole sempre no roteador certo. O prompt mostra o nome (`[admin@R1-MATRIZ] >`) depois do primeiro bloco. Antes dele, todos aparecem como `MikroTik`.

---

## R1-MATRIZ

O roteador principal da matriz: gateway Master e ponta do MPLS.

### Bloco 1 · Identidade e interfaces

```
/system identity set name=R1-MATRIZ
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]
/interface ethernet set [find default-name=ether1] comment="LAN MATRIZ"
/interface ethernet set [find default-name=ether2] comment="WAN MPLS -> R3-FILIAL"
/interface ethernet set [find default-name=ether3] comment="GERENCIA"
```

| Comando | O que faz | Por quê |
|---|---|---|
| `/system identity set name=R1-MATRIZ` | Dá nome ao roteador | Aparece no prompt, no Winbox e no SNMP. Evita colar no roteador errado. |
| `/system clock set time-zone-name=...` | Fuso horário de São Paulo | Logs com o horário certo para comparar eventos |
| `/ip dhcp-client remove [find]` | Remove o cliente DHCP de fábrica | O CHR vem pedindo IP por DHCP na `ether1`; aqui todos os IPs são fixos |
| `/interface ethernet set ... comment=` | Descreve cada porta | O comentário aparece no Winbox e vira o *ifAlias* no SNMP |

### Bloco 2 · Loopback e endereços

```
/interface bridge add name=loopback0 comment="loopback / router-id"
/ip address add address=10.0.0.1/32 interface=loopback0
/ip address add address=10.10.10.2/24 interface=ether1
/ip address add address=10.30.30.1/30 interface=ether2
```

| Comando | O que faz | Por quê |
|---|---|---|
| `/interface bridge add name=loopback0` | Cria uma bridge vazia | No RouterOS, uma bridge sem portas funciona como loopback: nunca cai |
| `10.0.0.1/32` na `loopback0` | IP da loopback | Vira o Router-ID do OSPF e o endereço de monitoramento |
| `10.10.10.2/24` na `ether1` | IP real do R1 na LAN da matriz | Diferente do VIP (.1): o VRRP exige IP real e IP virtual distintos |
| `10.30.30.1/30` na `ether2` | Ponta do R1 no MPLS | Enlace ponto a ponto com o R3 (.2) |

### Bloco 3 · VRRP

```
/interface vrrp add name=vrrp-lan interface=ether1 vrid=10 priority=200 interval=1s
/ip address add address=10.10.10.1/32 interface=vrrp-lan
```

| Parâmetro | Valor | Significado |
|---|---|---|
| `interface=ether1` | LAN da matriz | Onde o VRRP roda |
| `vrid=10` | 10 | Número do grupo. R2 precisa usar o mesmo. Define o MAC virtual `...:01:0A`. |
| `priority=200` | 200 | Maior que a do R2 (100) → R1 é o Master |
| `interval=1s` | 1 s | Frequência dos anúncios "estou vivo" |
| `10.10.10.1/32` na `vrrp-lan` | VIP | O gateway dos hosts. Sempre `/32` na interface VRRP. |

**Conferir:** `/interface vrrp print` deve mostrar as flags **RM** (Running + Master).

### Bloco 4 · OSPF

```
/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.1
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template add area=backbone interfaces=loopback0 passive comment="loopback"
/routing ospf interface-template add area=backbone interfaces=ether1 comment="LAN matriz"
/routing ospf interface-template add area=backbone interfaces=ether2 type=ptp cost=10 comment="MPLS principal"
```

| Comando | O que faz | Por quê |
|---|---|---|
| `instance ... version=2 router-id=10.0.0.1` | Cria o processo OSPFv2 (IPv4) | Router-ID fixo = IP da loopback |
| `area ... area-id=0.0.0.0` | Cria a área 0 (backbone) | Toda rede OSPF tem ao menos a área 0 |
| `interface-template ... loopback0 passive` | Anuncia a loopback sem procurar vizinhos | Não existe vizinho numa loopback |
| `interface-template ... ether1` | OSPF na LAN da matriz | Forma vizinhança com o R2 |
| `interface-template ... ether2 type=ptp cost=10` | OSPF no MPLS | Ponto a ponto, custo baixo = caminho preferido |

> No RouterOS 7, o OSPF é ativado por **interface-template**: cada template diz em quais interfaces o OSPF roda e com quais parâmetros. Os timers ficaram no padrão (10 s / 40 s) de propósito, para o Teste 1B.

### Bloco 5 · SNMP e syslog (preparação para monitoramento)

```
/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Matriz"
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.1
/system logging add topics=info action=noc
/system logging add topics=warning action=noc
/system logging add topics=error action=noc
/system logging add topics=critical action=noc
```

| Comando | O que faz |
|---|---|
| `/snmp community set ... name=noc-lab addresses=10.10.10.10/32` | Troca a community `public` de fábrica por `noc-lab` e só aceita consultas do servidor de monitoramento |
| `/snmp set enabled=yes ...` | Liga o SNMP |
| `/system logging action add ... target=remote` | Cria um destino de log remoto (syslog UDP 514), com origem na loopback |
| `/system logging add topics=... action=noc` | Envia os logs de nível info, warning, error e critical para esse destino |

> [!NOTE]
> No RouterOS 7.24, o parâmetro `bsd-syslog=yes` **não existe mais** (dá `bad parameter`). O formato padrão funciona com qualquer servidor syslog. Veja [08 · Problemas e soluções](08-troubleshooting.md).

---

## R2-MATRIZ

O roteador de reserva da matriz e a ponta da VPN. As diferenças em relação ao R1 estão destacadas.

### Bloco 1 · Identidade

```
/system identity set name=R2-MATRIZ
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]
/interface ethernet set [find default-name=ether1] comment="LAN MATRIZ"
/interface ethernet set [find default-name=ether2] comment="INTERNET (simulada)"
/interface ethernet set [find default-name=ether3] comment="GERENCIA"
```

A `ether2` do R2 vai para a **internet**, não para o MPLS.

### Bloco 2 · Loopback, túnel WireGuard e endereços

```
/interface bridge add name=loopback0 comment="loopback / router-id"
/interface wireguard add name=wg-vpn listen-port=13231 mtu=1420 comment="VPN backup -> R3-FILIAL"
/ip address add address=10.0.0.2/32 interface=loopback0
/ip address add address=10.10.10.3/24 interface=ether1
/ip address add address=203.0.113.1/24 interface=ether2
/ip address add address=10.255.255.1/30 interface=wg-vpn
```

| Comando | O que faz | Por quê |
|---|---|---|
| `/interface wireguard add name=wg-vpn listen-port=13231 mtu=1420` | Cria a interface do túnel | Gera automaticamente o par de chaves. Escuta em UDP 13231. |
| `203.0.113.1/24` na `ether2` | IP "público" do R2 | É o endpoint que o R3 vai usar para alcançar o túnel |
| `10.255.255.1/30` na `wg-vpn` | IP dentro do túnel | Onde o OSPF vai formar vizinhança com o R3 |

### Bloco 3 · VRRP (Backup)

```
/interface vrrp add name=vrrp-lan interface=ether1 vrid=10 priority=100 interval=1s
/ip address add address=10.10.10.1/32 interface=vrrp-lan
```

Mesmo `vrid` e mesmo VIP do R1, mas **`priority=100`**: o R2 fica de Backup. O R2 também recebe o VIP `10.10.10.1/32`, que só fica ativo quando ele vira Master.

**Conferir:** `/interface vrrp print` deve mostrar a flag **B** (Backup). Se o R2 também mostrar **M**, veja o [modo promíscuo](03-ambiente-virtualbox.md#modo-promíscuo-o-detalhe-que-faz-o-vrrp-funcionar).

### Bloco 4 · OSPF

```
/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.2
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template add area=backbone interfaces=loopback0 passive comment="loopback"
/routing ospf interface-template add area=backbone interfaces=ether1 comment="LAN matriz"
/routing ospf interface-template add area=backbone interfaces=wg-vpn type=ptp cost=100 comment="VPN backup"
```

| Diferença | Por quê |
|---|---|
| `wg-vpn type=ptp` | O OSPF sobre WireGuard precisa ser ponto a ponto no RouterOS |
| `cost=100` | Bem maior que o MPLS (10): a VPN só carrega tráfego se o MPLS sumir |
| `ether2` (internet) **fora** do OSPF | A internet é só o transporte do túnel (underlay) |

### Bloco 5 · SNMP e syslog

```
/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Matriz"
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.2
/system logging add topics=info action=noc
/system logging add topics=warning action=noc
/system logging add topics=error action=noc
/system logging add topics=critical action=noc
```

Igual ao R1, com `src-address=10.0.0.2` (a loopback do R2).

---

## R3-FILIAL

O roteador da filial, com os dois uplinks: MPLS e internet.

### Bloco 1 · Identidade

```
/system identity set name=R3-FILIAL
/system clock set time-zone-name=America/Sao_Paulo
/ip dhcp-client remove [find]
/interface ethernet set [find default-name=ether1] comment="LAN FILIAL"
/interface ethernet set [find default-name=ether2] comment="WAN MPLS -> R1-MATRIZ"
/interface ethernet set [find default-name=ether3] comment="INTERNET (simulada)"
/interface ethernet set [find default-name=ether4] comment="GERENCIA"
```

O R3 tem **4 interfaces**: LAN, MPLS, internet e gerência.

### Bloco 2 · Loopback, túnel e endereços

```
/interface bridge add name=loopback0 comment="loopback / router-id"
/interface wireguard add name=wg-vpn listen-port=13231 mtu=1420 comment="VPN backup -> R2-MATRIZ"
/ip address add address=10.0.0.3/32 interface=loopback0
/ip address add address=10.20.20.1/24 interface=ether1
/ip address add address=10.30.30.2/30 interface=ether2
/ip address add address=203.0.113.2/24 interface=ether3
/ip address add address=10.255.255.2/30 interface=wg-vpn
```

### Bloco 3 · OSPF

```
/routing ospf instance add name=ospf-lab version=2 router-id=10.0.0.3
/routing ospf area add name=backbone area-id=0.0.0.0 instance=ospf-lab
/routing ospf interface-template add area=backbone interfaces=loopback0 passive comment="loopback"
/routing ospf interface-template add area=backbone interfaces=ether1 passive comment="LAN filial"
/routing ospf interface-template add area=backbone interfaces=ether2 type=ptp cost=10 comment="MPLS principal"
/routing ospf interface-template add area=backbone interfaces=wg-vpn type=ptp cost=100 comment="VPN backup"
```

| Template | Por quê |
|---|---|
| `ether1 passive` | A LAN da filial é anunciada (o R1 e o R2 precisam saber chegar nela), mas não há roteador OSPF ali |
| `ether2 ... cost=10` | Mesmo custo e mesmo tipo do lado do R1: os dois lados precisam combinar |
| `wg-vpn ... cost=100` | Mesmo custo e mesmo tipo do lado do R2 |

O R3 não tem VRRP: a filial tem um roteador só.

### Bloco 4 · SNMP e syslog

```
/snmp community set [find default=yes] name=noc-lab addresses=10.10.10.10/32
/snmp set enabled=yes contact="NOC lab" location="Filial"
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.3
/system logging add topics=info action=noc
/system logging add topics=warning action=noc
/system logging add topics=error action=noc
/system logging add topics=critical action=noc
```

---

## Troca de chaves do WireGuard

O túnel só sobe quando cada lado conhece a **chave pública** do outro.

### 1. Ler a chave pública de cada lado

No R2 e no R3:

```
/interface wireguard print
```

Copie o valor de `public-key`. No Winbox: **WireGuard** → duplo clique em `wg-vpn` → campo *Public Key*.

### 2. Cadastrar o peer

No **R2**, com a chave pública do **R3**:

```
/interface wireguard peers add interface=wg-vpn public-key="CHAVE_PUBLICA_DO_R3" endpoint-address=203.0.113.2 endpoint-port=13231 allowed-address=0.0.0.0/0 persistent-keepalive=10s
```

No **R3**, com a chave pública do **R2**:

```
/interface wireguard peers add interface=wg-vpn public-key="CHAVE_PUBLICA_DO_R2" endpoint-address=203.0.113.1 endpoint-port=13231 allowed-address=0.0.0.0/0 persistent-keepalive=10s
```

| Parâmetro | Significado |
|---|---|
| `public-key` | A chave pública **do outro lado** |
| `endpoint-address` / `endpoint-port` | Onde o outro lado está na "internet" |
| `allowed-address=0.0.0.0/0` | Qualquer destino pode passar pelo túnel, inclusive o multicast do OSPF (224.0.0.5) e as redes aprendidas |
| `persistent-keepalive=10s` | Mantém o túnel ativo mesmo sem tráfego |

> [!CAUTION]
> Nunca publique chaves **privadas**. As chaves deste lab são geradas na hora por cada roteador e não fazem parte do repositório. Os arquivos `.rsc` usam marcadores (`CHAVE_PUBLICA_DO_R3`).

---

## Ajuste de timers (depois do Teste 1B)

Para o Teste 2, os timers do OSPF foram reduzidos para **hello 1 s / dead 4 s** no MPLS e na LAN da matriz. Use [`scripts/ajustar-timers-ospf.rsc`](../scripts/ajustar-timers-ospf.rsc) ou cole:

```
/routing ospf interface-template set [find comment="MPLS principal"] hello-interval=1s dead-interval=4s
/routing ospf interface-template set [find comment="LAN matriz"] hello-interval=1s dead-interval=4s
```

| Onde aplicar | Link afetado |
|---|---|
| R1 e R3 | MPLS (`comment="MPLS principal"`) |
| R1 e R2 | LAN da matriz (`comment="LAN matriz"`), necessário para o Teste 3 |

> [!IMPORTANT]
> Hello e dead precisam ser **iguais nas duas pontas**. Enquanto só um lado mudou, a vizinhança cai. Aplique nos dois roteadores do link, um logo depois do outro, e espere voltar a Full.

Para voltar ao padrão: [`scripts/timers-ospf-padrao.rsc`](../scripts/timers-ospf-padrao.rsc).

---

## Verificação final

| Onde | Comando | Resultado esperado |
|---|---|---|
| R1, R2, R3 | `/routing ospf neighbor print` | **2 vizinhos em Full** em cada roteador |
| R1 e R2 | `/interface vrrp print` | R1 com **RM** (Master), R2 com **B** (Backup) |
| R2 e R3 | `/interface wireguard peers print` | `last-handshake` de poucos segundos |
| R2 | `/ping 10.255.255.2` | Resposta pelo túnel |
| R1 | `/ip route print where dst-address=10.20.20.0/24` | Rota via **10.30.30.2** (MPLS), flag `o` (OSPF) |
| R2 | `/ip route print where dst-address=10.20.20.0/24` | Rota via **10.10.10.2** (pelo R1), não pela VPN |
| R1 | `/tool traceroute 10.20.20.1 src-address=10.10.10.2` | Um salto só: `10.20.20.1` |
| Qualquer | `/export` | A configuração completa do roteador |

Vizinhos esperados:

| Roteador | Vizinho 1 | Vizinho 2 |
|---|---|---|
| R1 | 10.10.10.3 (R2, pela LAN) | 10.30.30.2 (R3, pelo MPLS) |
| R2 | 10.10.10.2 (R1, pela LAN) | 10.255.255.2 (R3, pela VPN) |
| R3 | 10.30.30.1 (R1, pelo MPLS) | 10.255.255.1 (R2, pela VPN) |

---

[← 03 · Ambiente no VirtualBox](03-ambiente-virtualbox.md) · [README](../README.md) · Próximo: [05 · Winbox →](05-winbox.md)
