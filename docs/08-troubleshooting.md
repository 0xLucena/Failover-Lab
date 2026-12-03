# 08 · Problemas e soluções

Os erros que apareceram de verdade durante a montagem deste lab, e como cada um foi resolvido. No fim, uma tabela com outros problemas comuns.

[← 07 · Como replicar](07-como-replicar.md) · [README](../README.md)

---

## Problemas encontrados na montagem

### 1. VM criada com disco vazio

**Sintoma:** o assistente de "Nova VM" do VirtualBox estava com **"Create a New Virtual Hard Disk"** selecionado.

**Causa:** esse é o padrão do assistente. A VM nasceria com um disco de 8 GB vazio, sem RouterOS.

**Solução:** marcar **"Utilizar um disco rígido virtual existente"** e escolher o `chr-7.24.7.vdi`. O disco certo aparece como `(Normal, 128,00 MB)`.

![Disco existente selecionado](img/prints/03-virtualbox-disco-existente.png)

---

### 2. Clones sem placas de rede

**Sintoma:** depois de clonar, a seção **Rede** do R3 estava vazia.

![Clone sem placas de rede](img/prints/04-virtualbox-clone-r3.png)

**Causa:** as placas não estavam configuradas no momento da clonagem. Além disso, R2 e R3 precisam de redes diferentes das do R1, então teriam de ser ajustadas de qualquer forma.

**Solução:** configurar as placas de cada VM individualmente, conforme a [tabela de adaptadores](03-ambiente-virtualbox.md#7-placas-de-rede-de-cada-vm).

---

### 3. `expected command name`

**Sintoma:**

![Erro expected command name](img/prints/05-console-erro-expected-command.png)

**Causa:** faltou a **ação** do comando. Foi digitado `/ip address=192.168.56.11/24 ...`.

**Solução:** `/ip address add address=192.168.56.11/24 interface=ether3`. A palavra `address` aparece duas vezes: a primeira é o menu (`/ip address`), a segunda é o parâmetro (`address=`).

---

### 4. `bad parameter bsd-syslog`

**Sintoma:**

```
[admin@R1-MATRIZ] > /system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.1 bsd-syslog=yes
bad parameter bsd-syslog (line 1 column 121)
[admin@R1-MATRIZ] > /system logging add topics=info action=noc
input does not match any value of action
```

**Causa:** o parâmetro `bsd-syslog` existia em versões antigas do RouterOS, mas **não existe no 7.24**. Como a action `noc` não foi criada, as regras de log seguintes também falharam (`input does not match any value of action`).

**Solução:** criar a action sem o parâmetro (o formato padrão funciona com qualquer servidor syslog) e depois as regras:

```
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.1
/system logging add topics=info action=noc
```

> **Lição:** quando um comando falha, os seguintes que dependem dele também falham. Leia o **primeiro** erro.

---

### 5. Configuração colada no roteador errado

**Sintoma:** o bloco de SNMP e syslog do **R2** foi colado no **R1**.

**Impacto:** a action de syslog ficou com `src-address=10.0.0.2`, um IP que não existe no R1. O syslog não sairia. O SNMP em si era idêntico, sem impacto.

**Solução:** apagar e recriar a parte de log com os valores do R1:

```
/system logging remove [find action=noc]
/system logging action remove [find name=noc]
/system logging action add name=noc target=remote remote=10.10.10.10 remote-port=514 src-address=10.0.0.1
/system logging add topics=info action=noc
/system logging add topics=warning action=noc
/system logging add topics=error action=noc
/system logging add topics=critical action=noc
```

> **Prevenção:** o **Bloco 1** de cada roteador muda o nome do prompt (`[admin@R1-MATRIZ] >`). Confira o prompt antes de colar cada bloco.

---

### 6. Conflito com a interface `lo`

**Sintoma (evitado no projeto):** o RouterOS 7 já tem uma interface de sistema chamada **`lo`** (aparece em Interfaces, tipo Loopback).

![Interface lo de sistema ao lado da loopback0](img/prints/31-teste1b-ether2-up-sem-trafego.png)

**Causa:** criar uma bridge com o nome `lo` entraria em conflito com ela.

**Solução:** a loopback do lab se chama **`loopback0`**.

---

### 7. Menu "Dispositivos → Rede" não aparece

**Sintoma:** não era possível "puxar o cabo" pelo VirtualBox: as VMs estavam rodando sem janela.

![VMs sem janela no VirtualBox](img/prints/06-virtualbox-vms-sem-janela.png)

**Causa:** as VMs estavam em modo *headless*. O menu Dispositivos só existe dentro da janela da VM.

**Solução** (qualquer uma):

| Opção | Como |
|---|---|
| Abrir a janela | Selecionar a VM → **Exibir** |
| Linha de comando | `"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" controlvm "R1-MATRIZ" setlinkstate2 off` |
| Pelo roteador | Winbox → Interfaces → `ether2` → **Disable** |

---

### 8. Previsão errada no Teste 1 (e o que ela ensinou)

**O esperado:** ao puxar o cabo do R1, o R3 levaria até 40 s (o dead interval) para perceber.

**O medido:** 1,1 s.

**O motivo:** o R1 percebeu o link cair e espalhou um LSA novo pelo caminho de reserva. Como o OSPF só usa enlaces anunciados pelas duas pontas, o R3 descartou o MPLS na hora. O cenário de 40 s só acontece quando **nenhum** dos lados percebe a falha, e por isso foi criado o Teste 1B (falha silenciosa).

> **Lição:** testar de verdade vale mais do que a teoria. O resultado inesperado levou ao teste mais interessante do lab.

---

## Outros problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| R1 e R2 os dois com **M** no VRRP | As placas não estão em modo promíscuo, ou o nome da rede interna difere | Modo promíscuo **Permitir tudo**; conferir `lan-matriz` nas duas VMs |
| R1 e R2 sem vizinhança OSPF | Mesma causa acima | Mesma solução |
| Vizinhança OSPF pela VPN não sobe | Chaves trocadas errado, falta `type=ptp` ou o `allowed-address` não inclui 224.0.0.5 | `/interface wireguard peers print` deve mostrar `last-handshake`; conferir `type=ptp` e `allowed-address=0.0.0.0/0` |
| Vizinhança cai depois de ajustar os timers | Hello/dead diferentes nas duas pontas | Aplicar o mesmo ajuste nos dois roteadores do link |
| `failure: already have such address` | O bloco já tinha sido colado | Seguir para o próximo bloco |
| Windows não pinga 192.168.56.11 | IP de gerência na interface errada, ou adaptador não é host-only | `/interface print` e conferir a ordem dos adaptadores |
| VMs muito lentas, tartaruga verde | Hyper-V ativo no Windows | Desativar Hyper-V e Plataforma de Máquina Virtual, e reiniciar |
| Barra `/` sai errada no console | Layout de teclado do console | Usar a barra do teclado numérico, ou trabalhar por SSH |
| Roteadores não aparecem em Neighbors no Winbox | Descoberta limitada a algumas interfaces | `/ip neighbor discovery-settings set discover-interface-list=all`, ou conectar pelo IP |
| Aviso "RouterOS 7.25.2 available" | Há atualização | Não atualizar antes de testes ou demonstrações |

---

[← 07 · Como replicar](07-como-replicar.md) · [README](../README.md)
