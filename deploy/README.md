# Implantação

O sistema chega ao cliente num **pacote no pendrive**. O pacote é
self-contained: o servidor da farmácia não precisa ter .NET nem Node instalados.

## 1. Gerar o pacote (na máquina de desenvolvimento)

```powershell
powershell -ExecutionPolicy Bypass -File deploy\gerar-pacote.ps1
```

O script compila a tela, publica o backend e o agente de impressão
(`win-x64`, self-contained) e junta tudo com os scripts de `instalador/`. O
resultado vai para `PARA-O-PENDRIVE/`, que fica fora do git:

```
PARA-O-PENDRIVE/
  FarmaciaEliseu-Instalacao.zip    <- tudo que vai para o servidor
  LEIA-ME-INSTALACAO.txt           <- passo a passo para quem instala
```

**Gere de novo a cada mudança de código antes de ir ao cliente.** O zip não se
atualiza sozinho, e já foi levada uma versão desatualizada por isso. Para
conferir, a data do `backend\FarmaciaEliseu.Api.dll` dentro do zip tem que
ser a do último build.

A senha do banco nunca entra no pacote: o script remove qualquer
`appsettings.Production.json`.

## 2. Instalar / atualizar (no cliente)

O passo a passo para quem está no balcão é o
[instalador/LEIA-ME-INSTALACAO.txt](instalador/LEIA-ME-INSTALACAO.txt). Resumo:

| Onde | Script (como Administrador) | O que faz |
|---|---|---|
| Servidor (tem o PostgreSQL) | `instalar-servidor.ps1` | Pede e testa os dados do banco, copia para `C:\FarmaciaEliseu`, cria o serviço `FarmaciaEliseuBackend` (porta 5080), libera o firewall e agenda o backup diário (`FarmaciaEliseuBackupBanco`, 23:30). |
| Cada PC com impressora térmica | `instalar-impressora.ps1` | Cria o serviço `FarmaciaEliseuPrintAgent` (porta 9123), que imprime na impressora padrão do Windows. |
| Onde precisar | `desinstalar.ps1` | Remove serviços, tarefa e regra de firewall. Não toca no banco nem nos backups. |

Numa **atualização**, basta rodar o mesmo `instalar-servidor.ps1` com a pasta
nova. Ele para os serviços (inclusive o agente de impressão, se o servidor
também imprimir), troca os arquivos, religa e reaproveita a senha do banco já
configurada.

### Cuidados que já deram problema no cliente

- O banco de produção se chama **`farmaciaEliseu`** (`f` minúsculo). O
  PostgreSQL diferencia maiúsculas.
- Extraia o zip **no disco**, não rode direto do pendrive.
- Ao atualizar, apague a `C:\FarmaciaEliseu-Instalacao` antiga antes de
  extrair a nova: o "Extrair tudo" do Windows só sobrescreve e deixa arquivos
  velhos para trás.
- Nunca apague `C:\FarmaciaEliseu` (sem `-Instalacao`): é o sistema instalado,
  com a configuração do banco e a pasta de backups.

## 3. Conferir se está rodando

```powershell
Get-Service FarmaciaEliseuBackend, FarmaciaEliseuPrintAgent
Get-ScheduledTask FarmaciaEliseuBackupBanco
```

- Sistema: `http://<ip-do-servidor>:5080`
- Agente de impressão (no próprio PC): `http://localhost:9123/status`
- Erros dos serviços: Visualizador de Eventos → Logs do Windows → Aplicativo.
  Se a instalação falhar, o instalador grava o diagnóstico em
  `C:\FarmaciaEliseu\erro-diagnostico.txt`.
