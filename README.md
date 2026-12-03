# Lab de Redes: failover Matriz x Filial com OSPF, VRRP, MPLS e VPN WireGuard

![RouterOS](https://img.shields.io/badge/MikroTik_CHR-RouterOS_7.24.7-293239)
![VirtualBox](https://img.shields.io/badge/VirtualBox-7.x-183A61)
![OSPF](https://img.shields.io/badge/OSPFv2-%C3%A1rea_0-1f6feb)
![VRRP](https://img.shields.io/badge/VRRP-v3-0b4f9c)
![WireGuard](https://img.shields.io/badge/VPN-WireGuard-7c3aed)

Laboratório completo de redundância de rede corporativa. Uma **matriz** com dois roteadores e gateway redundante (VRRP) se conecta a uma **filial** por dois caminhos: um **link MPLS** principal e uma **VPN WireGuard** de reserva pela internet. O **OSPF** decide o caminho sozinho.

O objetivo não foi só configurar, mas **provocar falhas e medir quanto tempo a rede leva para se recuperar**.

![Topologia do lab](docs/img/topologia.svg)

---

## O que este lab prova

| # | Falha provocada | Tempo sem resposta | O que aconteceu |
|---|---|---|---|
| 1 | Link MPLS cai do lado da matriz (R1) | **1,1 s** | O R1 percebe a queda na hora, avisa a rede pelo OSPF e o tráfego vai para a VPN. |
| 1B | **Falha silenciosa** da operadora, OSPF com timers padrão | **31,9 s** | Os dois lados continuam com link "up", mas nada passa. Só o *dead interval* (40 s) resolve. |
| 2 | A mesma falha silenciosa, com OSPF ajustado (hello 1 s, dead 4 s) | **4,4 s** | Mesma falha, **7 vezes mais rápida**, ajustando só dois parâmetros. |
| 3 | Roteador principal (R1) desligado à força | **3,4 s** | O R2 assume o gateway pelo VRRP (mesmo IP e mesmo MAC) e o OSPF leva a rota para a VPN. |
| 4 | R1 volta a funcionar | **0 s** | O R1 retoma o gateway (preempção) sem perder nenhum pacote. |

![Resultados dos testes](docs/img/resultados.svg)

### As três lições principais

1. **Link "up" não significa link funcionando.** Na falha silenciosa da operadora, a interface continua verde no monitoramento, mas o tráfego está morto. Só o protocolo de roteamento percebe, e no tempo dele.
2. **Os timers padrão do OSPF são lentos para WAN.** Com hello 10 s e dead 40 s, a filial ficou 32 s fora. Com 1 s e 4 s, ficou 4 s. O próximo passo seria o BFD, que detecta em frações de segundo.
3. **O VRRP é invisível para quem usa a rede.** O gateway mudou de roteador, mas o IP (10.10.10.1) e o MAC (00:00:5E:00:01:0A) continuaram os mesmos. Nenhum computador precisou ser reconfigurado.

---

## Documentação

Leia na ordem para entender o projeto do zero:

| Documento | Conteúdo |
|---|---|
| [01 · Conceitos](docs/01-conceitos.md) | VRRP, OSPF, MPLS, WireGuard, loopback, custo, timers e convergência, explicados do básico |
| [02 · Topologia](docs/02-topologia.md) | O mapa completo: enlaces, uplinks, endereçamento, decisões de projeto e caminhos do tráfego |
| [03 · Ambiente no VirtualBox](docs/03-ambiente-virtualbox.md) | As VMs, as redes virtuais, o modo promíscuo e o primeiro acesso aos roteadores |
| [04 · Configuração dos roteadores](docs/04-configuracao-roteadores.md) | R1, R2 e R3 bloco a bloco, com o significado de cada comando |
| [05 · Winbox](docs/05-winbox.md) | Onde ver cada parte do lab na interface gráfica, com prints |
| [06 · Testes e resultados](docs/06-testes-e-resultados.md) | Metodologia, os 5 testes com prints e a análise de cada resultado |
| [07 · Como replicar](docs/07-como-replicar.md) | Checklist do zero ao lab funcionando |
| [08 · Problemas e soluções](docs/08-troubleshooting.md) | Os erros que apareceram na montagem e como foram resolvidos |

---

## Estrutura do repositório

```
.
├── README.md                        ← você está aqui
├── configs/                         ← configuração completa de cada roteador (importável)
│   ├── R1-MATRIZ.rsc
│   ├── R2-MATRIZ.rsc
│   └── R3-FILIAL.rsc
├── scripts/                         ← scripts usados nos testes
│   ├── ajustar-timers-ospf.rsc      ← hello 1s / dead 4s
│   ├── timers-ospf-padrao.rsc       ← volta para 10s / 40s
│   ├── simular-falha-operadora.rsc  ← falha silenciosa no MPLS (R1)
│   └── remover-falha-operadora.rsc
└── docs/
    ├── 01-conceitos.md ... 08-troubleshooting.md
    └── img/
        ├── topologia.svg / topologia.png
        ├── fluxos.svg
        ├── resultados.svg
        └── prints/                  ← capturas de tela reais do lab
```

---

## Ambiente utilizado

| Item | Valor |
|---|---|
| Host | PC Windows · Ryzen 5 4600G · 16 GB RAM · SSD |
| Virtualização | Oracle VirtualBox 7 |
| Roteadores | 3 × MikroTik CHR (Cloud Hosted Router) RouterOS **7.24.7**, licença free, 512 MB RAM cada |
| Gerência | Winbox 4 e SSH (Prompt do Windows) |
| Protocolos | OSPFv2 (área 0), VRRPv3, WireGuard, SNMPv2c e syslog (preparados para monitoramento) |

> [!NOTE]
> O "MPLS" deste lab é **simulado**: é um enlace ponto a ponto /30 que representa o circuito que uma operadora entregaria. Não há rótulos MPLS configurados nos roteadores, exatamente como acontece do lado do cliente num serviço MPLS L3VPN. A explicação completa está em [01 · Conceitos](docs/01-conceitos.md#mpls).

---

## Início rápido

1. Instale o VirtualBox e baixe o CHR em formato `.vdi` ([mikrotik.com/download](https://mikrotik.com/download)).
2. Crie 3 VMs com as redes da [tabela de adaptadores](docs/03-ambiente-virtualbox.md#7-placas-de-rede-de-cada-vm).
3. Dê o IP de gerência a cada roteador pelo console.
4. Importe `configs/R1-MATRIZ.rsc`, `R2-MATRIZ.rsc` e `R3-FILIAL.rsc` e troque as chaves do WireGuard.
5. Rode os testes de [06 · Testes e resultados](docs/06-testes-e-resultados.md).

O passo a passo completo, com tempo estimado de cada etapa, está em [07 · Como replicar](docs/07-como-replicar.md).

---

## Próximos passos

- [ ] **Monitoramento no Zabbix:** os roteadores já enviam SNMP e syslog para `10.10.10.10`. Falta subir o servidor e criar alertas de link e de perda.
- [ ] **BFD no OSPF** (`use-bfd=yes`) para detectar falhas em menos de 1 s.
- [ ] **IPsec ou GRE sobre IPsec** como alternativa ao WireGuard, para comparar.
- [ ] **Avaliar `preemption-mode=no`** no VRRP para evitar uma segunda troca de gateway quando o R1 volta.
- [ ] Repetir o lab com equipamentos Huawei (VRP) ou Cisco para comparar comandos.

---

## Aviso

Tudo roda em redes internas do VirtualBox, isoladas da rede real. A "internet" do lab usa `203.0.113.0/24`, faixa reservada para documentação ([RFC 5737](https://www.rfc-editor.org/rfc/rfc5737)). Testes de failover em equipamentos de produção só devem ser feitos em janela de manutenção aprovada.

**Autor:** _seu nome_ · _seu LinkedIn_
