# 05 · Winbox

O Winbox é o programa gráfico de administração do RouterOS. Tudo o que foi configurado pelo terminal aparece em janelas, e durante os testes dá para ver a rede mudando de caminho ao vivo.

[← 04 · Configuração dos roteadores](04-configuracao-roteadores.md) · [README](../README.md) · Próximo: [06 · Testes e resultados →](06-testes-e-resultados.md)

---

## 1. Conectar

1. Abra o Winbox e vá na aba **Neighbors**: os roteadores aparecem pela rede de gerência (descoberta MNDP).
2. Se a lista estiver vazia, digite o IP em **Connect To**: `192.168.56.11`, `.12` ou `.13`.
3. Usuário `admin` + a senha definida no primeiro boot → **Connect**.
4. Abra o Winbox uma vez para cada roteador e deixe as janelas lado a lado.

> Se os roteadores não aparecerem em Neighbors, rode em cada um:
> `/ip neighbor discovery-settings set discover-interface-list=all`

### Elementos da janela

| Elemento | Para que serve |
|---|---|
| Barra de título | Mostra usuário, IP, identidade e modelo: `admin@192.168.56.11 (R1-MATRIZ) CHR ...` |
| Menu da esquerda | Os menus do RouterOS (Interfaces, IP, Routing, System...) |
| **Safe Mode** | Se a conexão cair enquanto ele está ligado, o roteador **desfaz** as mudanças feitas. Útil ao mexer em algo que pode cortar o seu acesso. |
| Aviso verde "RouterOS 7.25.2 available" | Há atualização disponível. **Não atualize antes de uma demonstração.** |
| Rodapé | Identidade, IP, arquitetura, versão, CPU, memória, uptime e hora do roteador |
| Flags (primeira coluna) | Letras de estado: `R` running, `M` master, `B` backup, `D` dinâmico, `X` desativado |

---

## 2. As três telas mais importantes

### OSPF: os vizinhos

**Routing → OSPF → aba Neighbors**

![Vizinhos OSPF nos três roteadores, todos em Full](img/prints/10-winbox-ospf-vizinhos-3-roteadores.png)

| Roteador | Vizinhos | Estado |
|---|---|---|
| R1 (esquerda) | 10.30.30.2 (R3 pelo MPLS) e 10.10.10.3 (R2 pela LAN) | Full |
| R2 (centro) | 10.255.255.2 (R3 pela VPN) e 10.10.10.2 (R1 pela LAN) | Full |
| R3 (direita) | 10.255.255.1 (R2 pela VPN) e 10.30.30.1 (R1 pelo MPLS) | Full |

Ler esta tela é ler a topologia: o triângulo R1–R2–R3 está completo e **a VPN está de pé** (R2 e R3 são vizinhos pelo túnel). No R3, a janela de cima mostra o peer do WireGuard (`peer1`, interface `wg-vpn`), e a de baixo mostra as interfaces `loopback0` (Bridge) e `wg-vpn` (WireGuard).

A coluna **State Changes** conta quantas vezes a vizinhança mudou de estado. Ela sobe a cada teste de falha.

### VRRP: quem é o gateway

**Interfaces → aba VRRP**

![VRRP com R1 Master e R2 Backup](img/prints/11-winbox-vrrp-r1-master-r2-backup.png)

| Roteador | Flags | Prioridade | Leitura |
|---|---|---|---|
| R1 (esquerda) | **RM** | 200 | Running + Master: R1 responde pelo 10.10.10.1 |
| R2 (direita) | **B** | 100 | Backup: pronto para assumir |

Com duplo clique em `vrrp-lan`, a janela de detalhes mostra o **MAC virtual** e um selo com o estado atual:

| Antes (R2 Backup) | Depois de desligar o R1 (R2 Master) |
|---|---|
| ![R2 em Backup](img/prints/50-teste3-r2-backup-antes.png) | ![R2 em Master](img/prints/51-teste3-r2-master-depois.png) |

O MAC `00:00:5E:00:01:0A` é o mesmo nas duas telas: o gateway mudou de roteador, mas para os hosts nada mudou.

### Interfaces: link e tráfego

**Interfaces → aba Interface**

![ether2 com link up e 0 bps durante a falha silenciosa](img/prints/31-teste1b-ether2-up-sem-trafego.png)

Esta tela, capturada durante a falha silenciosa (Teste 1B), mostra o problema que o lab investiga: a `ether2` (WAN MPLS) continua com a flag **R** (running, link *up*), mas com **Tx 0 bps**. Para quem olha só o estado da interface, está tudo verde.

Repare também na interface **`lo`** (tipo Loopback), que o RouterOS 7 cria sozinho. É por isso que a loopback do lab se chama `loopback0`.

---

## 3. Mapa: onde ver cada parte do lab

| O que você quer ver | Menu | O que olhar |
|---|---|---|
| Interfaces e tráfego ao vivo | **Interfaces** | Colunas Tx/Rx de `ether1`, `ether2`, `wg-vpn`; comentários de cada porta |
| Gráfico de uma interface | **Interfaces** → duplo clique → aba **Traffic** | Tráfego em tempo real (ótimo durante o failover) |
| Quem é o gateway | **Interfaces** → aba **VRRP** | Flags `RM` ou `B`, prioridade, VRID 10 |
| Detalhe do VRRP | Duplo clique em `vrrp-lan` | MAC virtual, selo MASTER/BACKUP, aba VRRP com prioridade e intervalo |
| Túnel da VPN | **WireGuard** → aba **Peers** | Endpoint, *last handshake*, bytes Rx/Tx |
| Chave pública | **WireGuard** → duplo clique em `wg-vpn` | Campo *Public Key* (para cadastrar no outro lado) |
| Endereços IP | **IP → Addresses** | Todos os IPs, incluindo o VIP 10.10.10.1/32 |
| Tabela de rotas | **IP → Routes** | Rota 10.20.20.0/24, gateway e flag `o` (aprendida por OSPF) |
| Vizinhos OSPF | **Routing → OSPF** → aba **Neighbors** | Estado Full, endereço e contador de mudanças |
| Custos e timers | **Routing → OSPF** → aba **Interface Templates** | Custo 10 ou 100, tipo ptp, hello e dead |
| Mapa do OSPF | **Routing → OSPF** → aba **LSA** | Os anúncios de cada roteador (a LSDB) |
| SNMP | **IP → SNMP** → **Communities** | `noc-lab` liberada só para 10.10.10.10 |
| Eventos ao vivo | **Log** | "ether2 link down", mudanças do OSPF e do VRRP |
| Destino do syslog | **System → Logging** → abas Rules e Actions | Action `noc` → 10.10.10.10:514 |
| Ping e traceroute | **Tools → Ping** / **Tools → Traceroute** | Testes sem abrir o terminal |
| Quem fala com quem | **Tools → Torch** | Fluxos por interface, ao vivo |
| Linha de comando | **New Terminal** | O mesmo terminal do SSH |
| Configuração inteira | New Terminal → `/export` | Tudo em texto, pronto para documentar |

---

## 4. Fazendo os testes pelo Winbox

O Winbox serviu de "painel de controle" nos testes:

| Ação | Como |
|---|---|
| Rodar o ping de medição | **New Terminal** no R1 ou no R3 |
| "Puxar o cabo" sem o VirtualBox | **Interfaces** → selecionar `ether2` → **Disable** (e **Enable** para voltar) |
| Ver o R3 perdendo o vizinho | Deixar **Routing → OSPF → Neighbors** aberto no R3 |
| Ver o R2 virando Master | Deixar **Interfaces → VRRP** aberto no R2 |
| Provocar a falha silenciosa | Um segundo **New Terminal** no R1 com [`simular-falha-operadora.rsc`](../scripts/simular-falha-operadora.rsc) |

> [!TIP]
> Desativar a `ether2` pelo Winbox tem o mesmo efeito, para o teste, que puxar o cabo: o R1 derruba o link e o R3, do outro lado, não percebe nada físico.

---

[← 04 · Configuração dos roteadores](04-configuracao-roteadores.md) · [README](../README.md) · Próximo: [06 · Testes e resultados →](06-testes-e-resultados.md)
