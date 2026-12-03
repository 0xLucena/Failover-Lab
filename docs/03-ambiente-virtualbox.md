# 03 · Ambiente no VirtualBox

Como as máquinas virtuais e as redes virtuais foram montadas, do download ao primeiro acesso por SSH.

[← 02 · Topologia](02-topologia.md) · [README](../README.md) · Próximo: [04 · Configuração dos roteadores →](04-configuracao-roteadores.md)

---

## 1. O que foi usado

| Item | Detalhe |
|---|---|
| Host | Windows · AMD Ryzen 5 4600G · 16 GB de RAM · SSD de 1 TB |
| Hypervisor | Oracle VirtualBox 7 |
| Roteadores | MikroTik **CHR 7.24.7**, imagem `.vdi` (51 MB descompactada) |
| Administração | Winbox 4 e o cliente SSH do Windows |
| RAM usada | 3 × 512 MB = 1,5 GB para os roteadores |

### Por que o MikroTik CHR

- **Gratuito para lab:** a licença *free* não expira. O único limite é **1 Mbps de upload por interface**, que sobra para pings e testes de convergência.
- **Leve:** 512 MB de RAM por roteador.
- **Sem instalação:** o `.vdi` já é um disco pronto. É só anexar a uma VM.
- **RouterOS completo:** OSPF, VRRP, WireGuard, SNMP, firewall e Winbox, iguais aos de um roteador físico MikroTik.

---

## 2. Preparar o Windows

O VirtualBox precisa da virtualização de hardware do processador só para ele.

1. **Virtualização na BIOS:** nos processadores AMD, a opção se chama **SVM Mode**. Para conferir sem entrar na BIOS, abra o Gerenciador de Tarefas → Desempenho → CPU e procure **"Virtualização: Habilitado"**.
2. **Desativar o Hyper-V:** em "Ativar ou desativar recursos do Windows", desmarque **Hyper-V** e **Plataforma de Máquina Virtual**, e reinicie.

> [!WARNING]
> Com o Hyper-V ativo, o VirtualBox roda num modo de compatibilidade muito mais lento (aparece uma tartaruga verde no canto da janela da VM). Isso pode distorcer as medições de tempo.

---

## 3. Downloads e pasta do lab

| Arquivo | Onde |
|---|---|
| VirtualBox (Windows hosts) | [virtualbox.org/wiki/Downloads](https://www.virtualbox.org/wiki/Downloads) |
| CHR · "VDI image" · versão 7 Stable | [mikrotik.com/download](https://mikrotik.com/download), seção *Cloud Hosted Router* |
| Winbox | Mesma página da MikroTik, seção *Winbox* |

Tudo fica numa pasta só, `C:\Lab`:

![Pasta C:\Lab com o disco do CHR](img/prints/01-virtualbox-pasta-lab.png)

> [!TIP]
> Não mova o `.vdi` depois de criar a VM: o VirtualBox guarda o caminho do disco.

---

## 4. Redes do VirtualBox

O lab usa dois tipos de rede do VirtualBox:

| Tipo | Para que serve no lab | Comportamento |
|---|---|---|
| **Rede interna** | Os "cabos" entre roteadores | Só as VMs com o mesmo nome de rede interna se enxergam. O Windows não participa. |
| **Host-only** | Gerência | Liga as VMs ao próprio PC (192.168.56.1). Sem acesso à internet. |

### Rede host-only (gerência)

Em **Arquivo → Ferramentas → Gerenciador de Rede → Redes Exclusivas de Hospedeiro**, deve existir um adaptador com o prefixo `192.168.56.1/24`:

![Rede host-only 192.168.56.1/24](img/prints/02-virtualbox-rede-host-only.png)

O servidor DHCP habilitado não atrapalha: ele distribui do `.100` em diante, e os roteadores usam IPs fixos (`.11`, `.12`, `.13`).

### Redes internas (os cabos)

As redes internas não precisam ser criadas antes. Basta **digitar o mesmo nome** nas placas que devem ficar ligadas:

| Nome da rede interna | Quem está ligado nela | Papel |
|---|---|---|
| `lan-matriz` | R1 ether1, R2 ether1 | LAN da matriz |
| `lan-filial` | R3 ether1 | LAN da filial |
| `wan-mpls` | R1 ether2, R3 ether2 | Link MPLS |
| `internet` | R2 ether2, R3 ether3 | Internet simulada |

> [!IMPORTANT]
> Um erro de digitação no nome cria uma rede nova e vira um "cabo solto". Use sempre minúsculas e hífen, exatamente como na tabela.

---

## 5. Criar o roteador modelo (R1)

Clique em **Novo** e preencha:

| Campo | Valor |
|---|---|
| Nome | `R1-MATRIZ` |
| Imagem ISO | (em branco) |
| Tipo / Versão | Linux / **Other Linux (64-bit)** |
| Memória | **512 MB** |
| CPUs | 1 |
| EFI | **desmarcado** (o CHR dá boot por BIOS) |
| Disco | **"Utilizar um disco rígido virtual existente"** → `C:\Lab\chr-7.24.7.vdi` |

![Assistente com o disco existente do CHR selecionado](img/prints/03-virtualbox-disco-existente.png)

> [!WARNING]
> O padrão do assistente é **"Create a New Virtual Hard Disk"**. Se ficar assim, a VM nasce com um disco vazio, sem RouterOS. O disco certo aparece como `chr-7.24.7.vdi (Normal, 128,00 MB)`.

---

## 6. Clonar R2 e R3

**Antes de ligar o R1 pela primeira vez**, clone-o duas vezes: botão direito → **Clonar** → **clone completo** → política **"gerar novos endereços MAC para todas as placas de rede"**.

| Por que clonar antes de ligar | Por que gerar novos MACs |
|---|---|
| Cada clone recebe uma cópia do disco ainda "zerada" | Três roteadores com o mesmo MAC na mesma rede causariam conflito |

Cada clone ganha o próprio disco (por exemplo, `R3-FILIAL-disk1.vdi`):

![Clone R3-FILIAL com disco próprio](img/prints/04-virtualbox-clone-r3.png)

> [!NOTE]
> Repare que a seção **Rede** desse print está vazia. As placas de rede precisam ser configuradas em cada VM depois da clonagem (próximo passo).

---

## 7. Placas de rede de cada VM

Em **Configurações → Rede** de cada VM:

| VM | Adaptador 1 | Adaptador 2 | Adaptador 3 | Adaptador 4 |
|---|---|---|---|---|
| R1-MATRIZ | Rede interna `lan-matriz` | Rede interna `wan-mpls` | Host-only | — |
| R2-MATRIZ | Rede interna `lan-matriz` | Rede interna `internet` | Host-only | — |
| R3-FILIAL | Rede interna `lan-filial` | Rede interna `wan-mpls` | Rede interna `internet` | Host-only |

### Modo promíscuo: o detalhe que faz o VRRP funcionar

Em **todas as placas de rede interna**, abra **Avançado** e coloque **Modo Promíscuo: Permitir Tudo**.

Por padrão, a placa virtual só aceita quadros endereçados ao próprio MAC. O VRRP usa um **MAC virtual** (`00:00:5E:00:01:0A`) que não é o MAC de nenhuma placa. Sem o modo promíscuo, o tráfego para o gateway virtual é descartado, R1 e R2 não se escutam, e **os dois viram Master**.

### Adaptador do VirtualBox → interface do RouterOS

O CHR numera as interfaces na ordem dos adaptadores:

| Adaptador | Interface no RouterOS |
|---|---|
| Adaptador 1 | `ether1` |
| Adaptador 2 | `ether2` |
| Adaptador 3 | `ether3` |
| Adaptador 4 | `ether4` |

É por isso que a gerência é `ether3` no R1 e no R2, mas `ether4` no R3 (que tem uma placa a mais).

---

## 8. Primeiro boot e IP de gerência

Em cada roteador:

1. Ligue a VM e espere `MikroTik Login:`.
2. Usuário `admin`, senha **vazia** (só Enter).
3. Se perguntar sobre a licença, responda `n`.
4. Defina uma senha nova (use a mesma nos três para facilitar o lab).
5. Configure o IP de gerência:

| Roteador | Comando |
|---|---|
| R1 | `/ip address add address=192.168.56.11/24 interface=ether3` |
| R2 | `/ip address add address=192.168.56.12/24 interface=ether3` |
| R3 | `/ip address add address=192.168.56.13/24 interface=ether4` |

Um erro comum aqui é esquecer o verbo `add`:

![Erro expected command name no console](img/prints/05-console-erro-expected-command.png)

O comando `/ip address=...` está incompleto. A estrutura certa é **menu** (`/ip address`) + **ação** (`add`) + **parâmetros** (`address=...`).

> [!TIP]
> No console do VirtualBox, a barra `/` pode sair errada no teclado ABNT2. A barra do **teclado numérico** sempre funciona. O **Ctrl da direita** solta o mouse da janela da VM.

---

## 9. Acesso pelo Windows

Depois do IP de gerência, o console do VirtualBox não é mais necessário.

**Teste de conectividade** (Prompt do Windows):

```
ping 192.168.56.11
ping 192.168.56.12
ping 192.168.56.13
```

**SSH** (permite colar comandos com o botão direito):

```
ssh admin@192.168.56.11
```

Na primeira conexão, responda `yes` para aceitar a chave do roteador.

**Winbox:** veja [05 · Winbox](05-winbox.md).

---

## 10. VMs sem janela e comandos do VBoxManage

As VMs podem rodar **sem janela** (modo *headless*), por exemplo depois de fechar a janela escolhendo "continuar rodando em segundo plano". Nesse caso, a pré-visualização fica preta e o botão principal vira **Exibir**:

![VMs rodando sem janela](img/prints/06-virtualbox-vms-sem-janela.png)

Sem a janela, o menu **Dispositivos → Rede** não aparece. Há três alternativas:

| Objetivo | Como fazer |
|---|---|
| Abrir a janela da VM | Selecionar a VM e clicar em **Exibir** |
| "Puxar o cabo" do adaptador 2 | `VBoxManage controlvm "R1-MATRIZ" setlinkstate2 off` (e `on` para religar) |
| Desligar à força (queda de energia) | `VBoxManage controlvm "R1-MATRIZ" poweroff` |
| Desativar a interface pelo roteador | Winbox → Interfaces → `ether2` → **Disable** |

O `VBoxManage` fica em `"C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"`.

---

## 11. Snapshots

Tire um **snapshot** de cada roteador em três momentos: depois do IP de gerência, depois da configuração completa e depois dos testes. Para voltar, use VirtualBox → VM → **Snapshots** → Restaurar.

---

[← 02 · Topologia](02-topologia.md) · [README](../README.md) · Próximo: [04 · Configuração dos roteadores →](04-configuracao-roteadores.md)
