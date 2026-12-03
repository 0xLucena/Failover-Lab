# 06 · Testes e resultados

Cinco falhas provocadas de propósito, medidas com ping a cada 100 ms. Cada teste tem o procedimento, os prints reais e a explicação do resultado.

[← 05 · Winbox](05-winbox.md) · [README](../README.md) · Próximo: [07 · Como replicar →](07-como-replicar.md)

---

## Resumo

| # | Falha | Timers OSPF | Pacotes perdidos | Tempo sem resposta |
|---|---|---|---|---|
| 1 | Link MPLS cai do lado do R1 | padrão (10 s / 40 s) | 11 de 600 | **1,1 s** |
| 1B | Falha silenciosa da operadora no MPLS | padrão (10 s / 40 s) | 319 de 900 | **31,9 s** |
| 2 | Falha silenciosa da operadora no MPLS | ajustado (1 s / 4 s) | 44 de 900 | **4,4 s** |
| 3 | R1 desligado à força | ajustado | 34 de 600 | **3,4 s** |
| 4 | R1 volta a funcionar | ajustado | 0 de 900 | **0 s** |

![Gráfico dos resultados](img/resultados.svg)

---

## Metodologia

### Como a queda foi medida

Um ping contínuo a cada **100 ms**. Cada pacote sem resposta representa 0,1 s de rede fora do ar:

```
tempo sem resposta = (pacotes enviados − pacotes recebidos) × 0,1 s
```

No fim, o RouterOS mostra o resumo: `sent=600 received=589 packet-loss=1%` → 11 perdidos → **1,1 s**.

### De onde saiu o ping

| Testes | Comando | Por quê |
|---|---|---|
| 1, 1B e 2 (falhas no MPLS) | No **R1**: `/ping 10.20.20.1 src-address=10.10.10.2 interval=100ms count=600` | O `src-address` faz o ping sair "da LAN da matriz", como se fosse um computador de lá. A resposta do R3 precisa voltar para 10.10.10.0/24, então os **dois sentidos** do caminho são testados. |
| 3 e 4 (R1 morre e volta) | No **R3**: `/ping 10.10.10.1 interval=100ms count=600` | O alvo é o **gateway virtual**. Para ele continuar respondendo, o VRRP precisa mover o VIP e o OSPF precisa achar o caminho novo. O teste mede os dois juntos. |

Nos testes mais longos, foi usado `count=900` (90 s), para caber a falha inteira e a recuperação.

### Ferramentas de apoio

| Objetivo | Como |
|---|---|
| Ver o caminho antes e depois | `/tool traceroute 10.20.20.1 src-address=10.10.10.2` no R1 |
| Ver a vizinhança caindo | Winbox do R3 em **Routing → OSPF → Neighbors** |
| Ver o VRRP trocando | Winbox do R2 em **Interfaces → VRRP** |

---

## Teste 1 · Link MPLS cai do lado do R1

**Pergunta:** se o cabo do MPLS cair no roteador da matriz, quanto tempo a filial fica fora?

### Procedimento

1. Traceroute para registrar o caminho normal.
2. Ping de 60 s no R1.
3. Uns 5 s depois, "puxar o cabo" do adaptador 2 do R1 (VirtualBox → Dispositivos → Rede → desmarcar *Conectar Adaptador de Rede 2*).
4. Traceroute de novo depois do failover.
5. Religar o cabo e esperar o vizinho voltar a Full.

### Antes: o caminho normal

![Traceroute antes: 1 salto, direto pelo MPLS](img/prints/20-teste1-traceroute-antes.png)

Um salto só: o R1 entrega direto ao `10.20.20.1` pelo MPLS.

### Durante: o ping

![Ping durante a falha: timeouts, no route to host e volta com TTL 63](img/prints/21-teste1-ping-durante-falha.png)

| Sequência | Status | O que estava acontecendo |
|---|---|---|
| 0 a 239 | Resposta, TTL 64 | Tráfego pelo MPLS |
| 240 a 245 | `timeout` (6 pacotes) | Pacotes já enviados pelo MPLS no momento em que o cabo caiu |
| 246 a 250 | `no route to host` (5 pacotes) | O R1 apagou a rota do MPLS e ainda estava calculando a nova |
| 251 em diante | Resposta, **TTL 63** | Tráfego pela VPN. O TTL caiu 1 porque há **um roteador a mais** no caminho (o R2) |

![Resumo do ping: 600 enviados, 589 recebidos](img/prints/22-teste1-ping-resumo.png)

**Resultado: 11 pacotes perdidos = 1,1 s.**

### Depois: o caminho novo

![Traceroute depois: passa pelo R2](img/prints/23-teste1-traceroute-depois.png)

Agora são dois saltos: `10.10.10.3` (R2) e depois `10.20.20.1`. O R1 continua sendo o gateway, mas entrega o tráfego ao R2, que leva pela VPN.

### Do lado do R3

| Logo depois da falha | Depois de religar o cabo |
|---|---|
| ![R3 só com o vizinho da VPN](img/prints/24-teste1-r3-vizinho-mpls-caiu.png) | ![R3 com os dois vizinhos de volta](img/prints/25-teste1-r3-vizinhos-restabelecidos.png) |

O R3 ficou só com o vizinho da VPN (`10.255.255.1`). Depois que o cabo voltou, o vizinho do MPLS (`10.30.30.1`) retornou a Full.

### Por que foi tão rápido

A previsão inicial era de até 40 s, porque o R3 não sente a queda física do cabo do outro lado. Mas o resultado foi 1,1 s, por causa de dois mecanismos:

1. O **R1 detectou o link down na hora** e gerou um LSA novo, sem o MPLS.
2. Esse LSA chegou ao R3 **pelo caminho que sobrou** (LAN → R2 → VPN). No SPF, o OSPF só usa um enlace se as **duas pontas** o anunciam. Como o R1 parou de anunciar, o R3 descartou o MPLS imediatamente, mesmo com a vizinhança ainda listada.

Ou seja: quando **um dos lados percebe a falha**, o OSPF converge em cerca de 1 segundo.

---

## Teste 1B · Falha silenciosa da operadora (timers padrão)

**Pergunta:** e se a falha acontecer **dentro da operadora**, sem que nenhum dos roteadores veja o link cair?

### Como a falha foi simulada

O firewall do R1 passa a descartar **todo** o tráfego da `ether2`, sem derrubar a interface ([`scripts/simular-falha-operadora.rsc`](../scripts/simular-falha-operadora.rsc)):

```
/ip firewall raw add chain=prerouting in-interface=ether2 action=drop comment="FALHA-OPERADORA"
/ip firewall raw add chain=output out-interface=ether2 action=drop comment="FALHA-OPERADORA"
/ip firewall filter add chain=forward out-interface=ether2 action=drop comment="FALHA-OPERADORA"
```

| Regra | O que bloqueia |
|---|---|
| `raw prerouting in-interface=ether2` | Tudo que chega do MPLS, inclusive os hellos do R3 |
| `raw output out-interface=ether2` | Tudo que o próprio R1 gera para o MPLS, inclusive os hellos dele e o ping de teste |
| `filter forward out-interface=ether2` | O tráfego de passagem que sairia pelo MPLS |

Para desfazer: [`scripts/remover-falha-operadora.rsc`](../scripts/remover-falha-operadora.rsc).

### Procedimento

1. Dois terminais no R1.
2. Terminal 1: `/ping 10.20.20.1 src-address=10.10.10.2 interval=100ms count=900`
3. Terminal 2, uns 5 s depois: as três regras acima.
4. No fim do ping, remover a falha e esperar o vizinho voltar a Full.

### Resultado

![Resumo do ping: 900 enviados, 581 recebidos](img/prints/30-teste1b-ping-resumo.png)

**319 pacotes perdidos = 31,9 s.**

![ether2 continua up, com 0 bps](img/prints/31-teste1b-ether2-up-sem-trafego.png)

A `ether2` continuou com a flag **R** (running) o tempo todo, com **Tx 0 bps**. Link *up*, tráfego morto.

### Por que foram 32 s

- Nenhum dos dois roteadores viu a interface cair, então **ninguém anunciou nada**.
- O R1 e o R3 continuaram usando o MPLS e jogando o tráfego no vazio, nos dois sentidos.
- A falha só foi descoberta quando o **dead interval** (40 s sem hellos) venceu.
- O último hello tinha chegado alguns segundos antes da falha (eles chegam a cada 10 s). Por isso o tempo medido ficou entre 30 e 40 s.

Este é o cenário mais perigoso e mais comum num circuito real: a porta do roteador está ligada ao equipamento da operadora, que continua de pé, enquanto o problema está no meio do caminho.

---

## Teste 2 · Mesma falha, OSPF ajustado

**Pergunta:** quanto o ajuste dos timers melhora a falha silenciosa?

### Procedimento

1. Remover a falha do Teste 1B e esperar Full.
2. Ajustar os timers para **hello 1 s / dead 4 s** no MPLS (R1 e R3) e na LAN da matriz (R1 e R2), com [`scripts/ajustar-timers-ospf.rsc`](../scripts/ajustar-timers-ospf.rsc).
3. Esperar todos os vizinhos voltarem a Full.
4. Repetir exatamente o Teste 1B.

### Resultado

![Resumo do ping: 900 enviados, 856 recebidos](img/prints/40-teste2-ping-resumo.png)

**44 pacotes perdidos = 4,4 s**, contra 31,9 s do Teste 1B.

| | Teste 1B | Teste 2 |
|---|---|---|
| Hello / dead | 10 s / 40 s | 1 s / 4 s |
| Tempo sem resposta | 31,9 s | 4,4 s |
| Melhoria | — | **7 vezes mais rápido** (86% menos tempo fora) |

O tempo medido ficou próximo do novo dead interval (4 s), mais a fração de segundo de propagação e cálculo.

---

## Teste 3 · R1 desligado à força

**Pergunta:** se o roteador principal morrer inteiro (queda de energia, travamento), a rede se recupera sozinha?

### Procedimento

1. Winbox do R2 em **Interfaces → VRRP**, mostrando **B**.
2. No R3: `/ping 10.10.10.1 interval=100ms count=600`
3. Uns 5 s depois: VirtualBox → R1 → **Fechar → Desligar** (desligamento forçado).
4. Observar o R2 trocar de **B** para **RM**.

### Resultado

| Antes: R2 em Backup | Depois: R2 em Master |
|---|---|
| ![R2 Backup](img/prints/50-teste3-r2-backup-antes.png) | ![R2 Master](img/prints/51-teste3-r2-master-depois.png) |

![Resumo do ping: 600 enviados, 566 recebidos](img/prints/52-teste3-ping-resumo.png)

**34 pacotes perdidos = 3,4 s.**

### O que aconteceu

Dois mecanismos agiram ao mesmo tempo:

| Mecanismo | O que fez | Tempo |
|---|---|---|
| VRRP | O R2 parou de ouvir os anúncios do R1 e assumiu o VIP 10.10.10.1 e o MAC 00:00:5E:00:01:0A | Master Down Interval ≈ 3,6 s (prioridade 100) |
| OSPF | O R3 e o R2 declararam o R1 morto pelo dead interval ajustado e passaram a usar a VPN | até 4 s |

O detalhe para destacar: o **MAC é o mesmo** nas duas telas. O gateway mudou de roteador, mas os hosts da matriz nem perceberam.

---

## Teste 4 · R1 volta

**Pergunta:** quando o roteador principal volta, a rede sofre uma segunda queda?

### Procedimento

1. No R3: `/ping 10.10.10.1 interval=100ms count=900` (o boot do R1 leva de 20 a 30 s).
2. Uns 5 s depois, ligar o R1.
3. Observar o R2 voltar de **RM** para **B**.

### Resultado

| Antes: R2 em Master | Depois: R2 de volta a Backup |
|---|---|
| ![R2 Master](img/prints/60-teste4-r2-master-antes.png) | ![R2 Backup](img/prints/61-teste4-r2-backup-depois.png) |

![Resumo do ping: 900 enviados, 900 recebidos](img/prints/62-teste4-ping-resumo.png)

**900 de 900 respondidos: nenhuma perda.**

O R1 subiu, reformou as vizinhanças OSPF e, pela **preempção** do VRRP, retomou o papel de Master. O tráfego voltou para o MPLS sem nenhum pacote perdido.

> [!NOTE]
> Em redes reais, a preempção às vezes causa uma perda curta: o roteador principal pode retomar o gateway antes de terminar de aprender as rotas. Neste teste isso não aconteceu. Se acontecer, a solução é usar `preemption-mode=no` ou atrasar a preempção.

---

## Conclusões

1. **O failover funcionou sozinho em todos os cenários**, sem nenhuma intervenção manual.
2. **Quando um lado detecta a falha, o OSPF converge em cerca de 1 s.** O LSA novo chega pelo caminho de reserva e a checagem bidirecional do SPF descarta o enlace na hora.
3. **A falha silenciosa é o pior caso:** com timers padrão, 32 s fora do ar com a interface "verde". Monitorar só o status da porta não basta.
4. **Ajustar hello e dead reduziu esse tempo em 7 vezes** (31,9 s → 4,4 s). O BFD reduziria ainda mais.
5. **O VRRP é transparente para os hosts:** mesmo IP, mesmo MAC, troca em cerca de 3 s e volta sem perda.

---

## Limitações do lab

| Limitação | Impacto |
|---|---|
| Tudo roda num único PC virtualizado | Os tempos são próximos dos reais, mas podem variar com a carga da máquina |
| O "MPLS" é um enlace direto, sem rótulos | O lab representa o lado do cliente, não o backbone da operadora |
| A falha silenciosa foi simulada por firewall | Reproduz o efeito (link up, nada passa), não a causa real |
| CHR com licença free (1 Mbps por interface) | Suficiente para ping e OSPF; não serve para testes de capacidade |
| Uma medição por teste | Para um estudo formal, o ideal é repetir cada teste várias vezes e usar a média |

---

[← 05 · Winbox](05-winbox.md) · [README](../README.md) · Próximo: [07 · Como replicar →](07-como-replicar.md)
