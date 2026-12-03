# 07 · Como replicar

Checklist do zero ao lab funcionando e testado. Cada etapa aponta para o documento com os detalhes.

[← 06 · Testes e resultados](06-testes-e-resultados.md) · [README](../README.md) · Próximo: [08 · Problemas e soluções →](08-troubleshooting.md)

---

## Requisitos

| Item | Mínimo |
|---|---|
| CPU | 64 bits com virtualização (AMD-V/SVM ou Intel VT-x) ligada |
| RAM | 4 GB livres (3 × 512 MB para os roteadores + folga) |
| Disco | 1 GB |
| Sistema | Windows, Linux ou macOS com VirtualBox 7 |
| Tempo | Cerca de 2 horas na primeira vez |

---

## Etapa 1 · Preparar o PC (15 min)

- [ ] Virtualização ligada na BIOS (SVM nos AMD, VT-x nos Intel)
- [ ] No Windows: Hyper-V e Plataforma de Máquina Virtual **desativados**, e PC reiniciado
- [ ] VirtualBox instalado
- [ ] CHR 7.x baixado em formato **VDI** e descompactado em `C:\Lab`
- [ ] Winbox baixado
- [ ] Este repositório clonado (para ter os arquivos `.rsc`)

Detalhes: [03 · Ambiente, seções 2 e 3](03-ambiente-virtualbox.md#2-preparar-o-windows)

## Etapa 2 · Criar as VMs (20 min)

- [ ] Rede host-only `192.168.56.1/24` existe no VirtualBox
- [ ] VM `R1-MATRIZ`: Other Linux 64-bit, 512 MB, 1 CPU, EFI desligado, disco **existente** = o `.vdi`
- [ ] **Antes de ligar**, clonar duas vezes (clone completo, novos MACs): `R2-MATRIZ` e `R3-FILIAL`
- [ ] Placas de rede configuradas em cada VM:

| VM | Adapt. 1 | Adapt. 2 | Adapt. 3 | Adapt. 4 |
|---|---|---|---|---|
| R1 | interna `lan-matriz` | interna `wan-mpls` | host-only | — |
| R2 | interna `lan-matriz` | interna `internet` | host-only | — |
| R3 | interna `lan-filial` | interna `wan-mpls` | interna `internet` | host-only |

- [ ] **Modo promíscuo "Permitir tudo"** em todas as placas de rede interna

Detalhes: [03 · Ambiente, seções 5 a 7](03-ambiente-virtualbox.md#5-criar-o-roteador-modelo-r1)

## Etapa 3 · Primeiro acesso (15 min)

- [ ] Boot de cada roteador, login `admin` sem senha, senha nova definida
- [ ] IP de gerência:
  - R1: `/ip address add address=192.168.56.11/24 interface=ether3`
  - R2: `/ip address add address=192.168.56.12/24 interface=ether3`
  - R3: `/ip address add address=192.168.56.13/24 interface=ether4`
- [ ] `ping 192.168.56.11`, `.12` e `.13` respondem no Windows
- [ ] `ssh admin@192.168.56.11` funciona
- [ ] Snapshot "gerencia-ok" das 3 VMs

Detalhes: [03 · Ambiente, seções 8 e 9](03-ambiente-virtualbox.md#8-primeiro-boot-e-ip-de-gerência)

## Etapa 4 · Configurar os roteadores (30 min)

Escolha um caminho:

**A) Bloco a bloco (para aprender):** siga [04 · Configuração dos roteadores](04-configuracao-roteadores.md).

**B) Importando os arquivos:**

```
scp configs\R1-MATRIZ.rsc admin@192.168.56.11:/
scp configs\R2-MATRIZ.rsc admin@192.168.56.12:/
scp configs\R3-FILIAL.rsc admin@192.168.56.13:/
```

Em cada roteador, com o arquivo correspondente:

```
/import file-name=R1-MATRIZ.rsc verbose=yes
```

- [ ] R1 configurado: `/interface vrrp print` mostra **RM**
- [ ] R2 configurado: `/interface vrrp print` mostra **B**
- [ ] R3 configurado

## Etapa 5 · VPN (10 min)

- [ ] Chave pública do R2 copiada (`/interface wireguard print`)
- [ ] Chave pública do R3 copiada
- [ ] Peer cadastrado no R2 (com a chave do R3, endpoint 203.0.113.2)
- [ ] Peer cadastrado no R3 (com a chave do R2, endpoint 203.0.113.1)
- [ ] `/ping 10.255.255.2` no R2 responde

Detalhes: [04 · Troca de chaves](04-configuracao-roteadores.md#troca-de-chaves-do-wireguard)

## Etapa 6 · Verificar (10 min)

- [ ] **2 vizinhos Full** em cada roteador (`/routing ospf neighbor print`)
- [ ] R1 com rota para 10.20.20.0/24 via 10.30.30.2
- [ ] Traceroute do R1 (`src-address=10.10.10.2`) com 1 salto só
- [ ] Winbox conectado nos 3 roteadores
- [ ] Snapshot "config-ok" das 3 VMs

Detalhes: [04 · Verificação final](04-configuracao-roteadores.md#verificação-final) e [05 · Winbox](05-winbox.md)

## Etapa 7 · Testar (30 min)

| Ordem | Teste | Timers | Esperado |
|---|---|---|---|
| 1 | Cabo do MPLS no R1 | padrão | ~1 s |
| 2 | Falha silenciosa (`simular-falha-operadora.rsc`) | padrão | 30 a 40 s |
| 3 | Rodar `ajustar-timers-ospf.rsc` nos 3 roteadores | — | vizinhos voltam a Full |
| 4 | Falha silenciosa de novo | ajustado | ~4 s |
| 5 | Desligar o R1 à força | ajustado | ~3 a 4 s |
| 6 | Ligar o R1 | ajustado | ~0 s |

Detalhes: [06 · Testes e resultados](06-testes-e-resultados.md)

---

## Para repetir a demonstração do zero

Para mostrar de novo a comparação 32 s × 4 s:

1. Rode [`scripts/timers-ospf-padrao.rsc`](../scripts/timers-ospf-padrao.rsc) nos 3 roteadores e espere Full.
2. Faça o Teste 1B.
3. Rode [`scripts/ajustar-timers-ospf.rsc`](../scripts/ajustar-timers-ospf.rsc) nos 3 roteadores e espere Full.
4. Faça o Teste 2.

---

[← 06 · Testes e resultados](06-testes-e-resultados.md) · [README](../README.md) · Próximo: [08 · Problemas e soluções →](08-troubleshooting.md)
