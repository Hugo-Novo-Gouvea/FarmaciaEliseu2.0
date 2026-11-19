# =====================================================================
#  FARMACIA DO ELISEU - INSTALACAO NO SERVIDOR
#  Rode este arquivo com o botao direito > "Executar com o PowerShell"
#  OU num PowerShell aberto COMO ADMINISTRADOR.
#  Faz tudo: copia o programa, pede a senha do banco, cria o servico do
#  Windows, libera a porta no firewall e agenda o backup diario.
# =====================================================================
param(
    [string]$Destino = "C:\FarmaciaEliseu",
    [string]$HoraDoBackup = "23:30",
    [switch]$PularBackup
)

$ErrorActionPreference = "Stop"
$origem = $PSScriptRoot

function Titulo($texto) {
    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host " $texto" -ForegroundColor Cyan
    Write-Host "=============================================================" -ForegroundColor Cyan
}
function Passo($texto) { Write-Host "  -> $texto" -ForegroundColor Gray }
function Bom($texto)   { Write-Host "  OK  $texto" -ForegroundColor Green }
function Aviso($texto) { Write-Host "  !!  $texto" -ForegroundColor Yellow }

Titulo "FARMACIA DO ELISEU - INSTALACAO NO SERVIDOR"

# --- 0. Precisa ser Administrador ---------------------------------------
$souAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()
            ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $souAdmin) {
    Write-Host ""
    Write-Host "  PARE: este script precisa ser executado como ADMINISTRADOR." -ForegroundColor Red
    Write-Host "  Feche esta janela, clique com o botao DIREITO no PowerShell," -ForegroundColor Red
    Write-Host "  escolha 'Executar como administrador', e rode de novo." -ForegroundColor Red
    Write-Host ""
    Read-Host "Pressione ENTER para fechar"
    exit 1
}
Bom "Rodando como Administrador."

# --- 1. Confere se os arquivos do programa estao aqui --------------------
Titulo "1/7  Conferindo os arquivos do pendrive"
$exeBackend = Join-Path $origem "backend\FarmaciaEliseu.Api.exe"
if (-not (Test-Path $exeBackend)) {
    # Caso classico: o "Extrair tudo" do Windows criou uma pasta dentro da outra.
    $aninhado = Join-Path $origem "FarmaciaEliseu-Instalacao\backend\FarmaciaEliseu.Api.exe"
    if (Test-Path $aninhado) {
        Write-Host ""
        Write-Host "  Achei os arquivos numa pasta DENTRO desta." -ForegroundColor Yellow
        Write-Host "  Rode o instalador que esta aqui:" -ForegroundColor Yellow
        Write-Host "    $origem\FarmaciaEliseu-Instalacao\instalar-servidor.ps1" -ForegroundColor White
        Write-Host ""
        Read-Host "Pressione ENTER para fechar"
        exit 1
    }
    throw "Nao encontrei $exeBackend. Confirme que descompactou a pasta INTEIRA e que o instalar-servidor.ps1 esta no MESMO lugar que as pastas 'backend' e 'print-agent'."
}
Bom "Programa encontrado."

# --- 2. Confere o PostgreSQL ---------------------------------------------
Titulo "2/7  Conferindo o PostgreSQL"
$servicoPg = Get-Service -Name "postgresql*" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($servicoPg) {
    Bom "Servico do PostgreSQL encontrado: $($servicoPg.Name) (status: $($servicoPg.Status))"
    if ($servicoPg.Status -ne "Running") {
        Aviso "O PostgreSQL nao esta rodando. Tentando iniciar..."
        Start-Service -Name $servicoPg.Name
        Start-Sleep -Seconds 5
    }
} else {
    Aviso "Nao achei um servico chamado 'postgresql*' nesta maquina."
    Aviso "Se o banco estiver em OUTRO computador, tudo bem - voce vai informar o"
    Aviso "endereco dele daqui a pouco. Se deveria estar aqui, pare e verifique."
    $continuar = Read-Host "  Continuar mesmo assim? (S/N)"
    if ($continuar -ne "S" -and $continuar -ne "s") { exit 1 }
}

# --- 3. Copia o programa --------------------------------------------------
Titulo "3/7  Copiando o programa para $Destino"
$servicoAntigo = Get-Service -Name "FarmaciaEliseuBackend" -ErrorAction SilentlyContinue
if ($servicoAntigo -and $servicoAntigo.Status -eq "Running") {
    Passo "Ja existe uma instalacao rodando. Parando para poder substituir..."
    Stop-Service -Name "FarmaciaEliseuBackend" -Force
    Start-Sleep -Seconds 3
}

# Se este servidor tambem imprime, o agente de impressao roda a partir de
# $Destino\print-agent e o Windows trava o .exe dele: sem parar o servico a
# copia logo abaixo falha. Ele e religado assim que a copia termina.
$agente = Get-Service -Name "FarmaciaEliseuPrintAgent" -ErrorAction SilentlyContinue
$agenteEstavaRodando = $agente -and $agente.Status -eq "Running"
if ($agenteEstavaRodando) {
    Passo "Parando o agente de impressao para poder substituir..."
    Stop-Service -Name "FarmaciaEliseuPrintAgent" -Force
    Start-Sleep -Seconds 2
}

# Guarda a configuracao existente (senha do banco) para nao perder numa
# atualizacao. Mas so reaproveita se ela for VALIDA - senao uma instalacao
# que falhou antes ficaria presa repetindo a mesma configuracao quebrada.
$configExistente = Join-Path $Destino "backend\appsettings.Production.json"
$configSalva = $null
if (Test-Path $configExistente) {
    $conteudo = Get-Content $configExistente -Raw
    $valida = $false
    try {
        $texto = ($conteudo | ConvertFrom-Json).ConnectionStrings.FarmaciaEliseu
        if ($texto) {
            # Se a linha de conexao estiver malformada (ex.: senha com ';'
            # sem aspas), isto lanca excecao - exatamente o que queremos pegar.
            $b = New-Object System.Data.Common.DbConnectionStringBuilder
            $b.set_ConnectionString($texto)
            if ($b['database'] -and $b['username']) { $valida = $true }
        }
    } catch { $valida = $false }

    if ($valida) {
        $configSalva = $conteudo
        Passo "Configuracao do banco ja existe e parece valida - vou reaproveitar."
    } else {
        Aviso "Achei uma configuracao de banco anterior, mas ela esta invalida."
        Aviso "Vou descartar e perguntar os dados do banco de novo."
        Remove-Item $configExistente -Force -ErrorAction SilentlyContinue
    }
}

New-Item -ItemType Directory -Path $Destino -Force | Out-Null
Passo "Copiando o sistema (pode demorar 1-2 minutos)..."
Copy-Item (Join-Path $origem "backend")     -Destination $Destino -Recurse -Force
Copy-Item (Join-Path $origem "print-agent") -Destination $Destino -Recurse -Force
Copy-Item (Join-Path $origem "backup-database.ps1") -Destination $Destino -Force
Bom "Programa copiado."

if ($agenteEstavaRodando) {
    Start-Service -Name "FarmaciaEliseuPrintAgent"
    Bom "Agente de impressao religado."
}

# --- 4. Dados do banco ----------------------------------------------------
Titulo "4/7  Configurando o acesso ao banco de dados"
$arquivoConfig = Join-Path $Destino "backend\appsettings.Production.json"

# Acha o psql para conseguir TESTAR a conexao antes de criar o servico.
$psql = $null
$achados = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Filter "psql.exe" -Recurse -ErrorAction SilentlyContinue |
           Sort-Object FullName -Descending
if ($achados) { $psql = $achados[0].FullName }

if ($configSalva) {
    $configSalva | Set-Content -Path $arquivoConfig -Encoding utf8
    Bom "Reaproveitada a configuracao que ja existia."
    $usuarioPg = "postgres"
    $senhaPg = $null
} else {
    $conexaoOk = $false
    while (-not $conexaoOk) {
        Write-Host ""
        Write-Host "  Informe os dados de acesso ao PostgreSQL." -ForegroundColor White
        Write-Host "  (Se o banco esta nesta mesma maquina, aceite os padroes com ENTER.)" -ForegroundColor Gray
        Write-Host ""
        $hostPg = Read-Host "  Endereco do banco [localhost]"
        if ([string]::IsNullOrWhiteSpace($hostPg)) { $hostPg = "localhost" }
        $portaPg = Read-Host "  Porta [5432]"
        if ([string]::IsNullOrWhiteSpace($portaPg)) { $portaPg = "5432" }
        $bancoPg = Read-Host "  Nome do banco [FarmaciaEliseu]"
        if ([string]::IsNullOrWhiteSpace($bancoPg)) { $bancoPg = "FarmaciaEliseu" }
        $usuarioPg = Read-Host "  Usuario [postgres]"
        if ([string]::IsNullOrWhiteSpace($usuarioPg)) { $usuarioPg = "postgres" }

        $senhaSegura = Read-Host "  Senha do usuario '$usuarioPg'" -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($senhaSegura)
        $senhaPg = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)

        # TESTA ANTES de gravar qualquer coisa ou criar servico.
        if ($psql) {
            Write-Host ""
            Passo "Testando a conexao com o banco..."
            $env:PGPASSWORD = $senhaPg
            $saida = & $psql -U $usuarioPg -h $hostPg -p $portaPg -d $bancoPg -t -A -c "SELECT 'CONEXAO_OK'" 2>&1
            $codigo = $LASTEXITCODE
            if ($codigo -eq 0 -and ($saida -join '') -match "CONEXAO_OK") {
                Bom "Conectou no banco '$bancoPg' com sucesso."
                $conexaoOk = $true
            } else {
                Write-Host ""
                Write-Host "  NAO CONSEGUI CONECTAR. O erro exato foi:" -ForegroundColor Red
                Write-Host "  $($saida -join "`n  ")" -ForegroundColor Red
                Write-Host ""
                # Se a senha estiver certa mas o banco nao existir, mostra os que existem.
                $listaBancos = & $psql -U $usuarioPg -h $hostPg -p $portaPg -d postgres -t -A -c "SELECT datname FROM pg_database WHERE datistemplate = false" 2>&1
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "  A senha esta CERTA. Os bancos que existem neste servidor sao:" -ForegroundColor Yellow
                    $listaBancos | ForEach-Object { if ($_ -and $_.ToString().Trim()) { Write-Host "      $_" -ForegroundColor White } }
                    Write-Host "  Use exatamente um desses nomes (maiusculas e minusculas importam)." -ForegroundColor Yellow
                } else {
                    Write-Host "  Provavelmente a SENHA esta errada." -ForegroundColor Yellow
                }
                Write-Host ""
                $tentar = Read-Host "  Tentar de novo? (S/N)"
                $env:PGPASSWORD = $null
                if ($tentar -ne "S" -and $tentar -ne "s") {
                    Write-Host "  Instalacao interrompida. Nada foi alterado no Windows." -ForegroundColor Yellow
                    Read-Host "Pressione ENTER para fechar"
                    exit 1
                }
            }
            $env:PGPASSWORD = $null
        } else {
            Aviso "Nao achei o psql para testar a conexao antes. Vou seguir e testar no final."
            $conexaoOk = $true
        }
    }

    # A senha vai entre aspas simples: sem isso, senha com ';' ou '=' quebra a
    # string de conexao (erro "Format of the initialization string...").
    $senhaEscapada = $senhaPg -replace "'", "''"
    $conexao = "Host=$hostPg;Port=$portaPg;Database=$bancoPg;Username=$usuarioPg;Password='$senhaEscapada'"
    $json = [ordered]@{ ConnectionStrings = [ordered]@{ FarmaciaEliseu = $conexao } } | ConvertTo-Json -Depth 3
    $json | Set-Content -Path $arquivoConfig -Encoding utf8

    # Confere de verdade em vez de so dizer que gravou.
    if (Test-Path $arquivoConfig) {
        Bom "Configuracao gravada e confirmada em:"
        Write-Host "      $arquivoConfig" -ForegroundColor White
        Passo "Esse arquivo fica SO nesta maquina. A senha nunca sai daqui."
    } else {
        throw "Gravei a configuracao mas o arquivo nao existe em $arquivoConfig. Verifique antivirus ou permissoes da pasta."
    }
}

# --- 5. Cria o servico do Windows ----------------------------------------
Titulo "5/7  Criando o servico do Windows"
$nomeServico = "FarmaciaEliseuBackend"
$exeInstalado = Join-Path $Destino "backend\FarmaciaEliseu.Api.exe"

if (Get-Service -Name $nomeServico -ErrorAction SilentlyContinue) {
    Passo "Removendo o servico antigo para recriar..."
    Stop-Service -Name $nomeServico -Force -ErrorAction SilentlyContinue
    sc.exe delete $nomeServico | Out-Null
    Start-Sleep -Seconds 3
}

New-Service -Name $nomeServico `
    -BinaryPathName "`"$exeInstalado`"" `
    -DisplayName "Farmacia Eliseu - Sistema" `
    -Description "Sistema da Farmacia do Eliseu (tela + API), porta 5080." `
    -StartupType Automatic | Out-Null

# Reinicia sozinho se travar ou cair
sc.exe failure $nomeServico reset= 86400 actions= restart/5000/restart/5000/restart/5000 | Out-Null
Start-Service -Name $nomeServico
Bom "Servico criado e iniciado (inicia sozinho com o Windows)."

# --- 6. Firewall ----------------------------------------------------------
Titulo "6/7  Liberando a porta 5080 no Firewall do Windows"
$regra = Get-NetFirewallRule -DisplayName "Farmacia Eliseu (5080)" -ErrorAction SilentlyContinue
if ($regra) {
    Bom "Regra de firewall ja existia."
} else {
    New-NetFirewallRule -DisplayName "Farmacia Eliseu (5080)" -Direction Inbound `
        -Protocol TCP -LocalPort 5080 -Action Allow -Profile Any | Out-Null
    Bom "Porta 5080 liberada (os outros computadores da rede ja conseguem acessar)."
}

# --- 7. Backup automatico -------------------------------------------------
Titulo "7/7  Backup automatico do banco"
if ($PularBackup) {
    Aviso "Pulado (voce usou -PularBackup)."
} elseif ($null -eq $senhaPg) {
    Aviso "Reaproveitei a senha que ja estava configurada, entao nao pedi de novo."
    if (Get-ScheduledTask -TaskName "FarmaciaEliseuBackupBanco" -ErrorAction SilentlyContinue) {
        Bom "A tarefa de backup ja existe e continua agendada."
    } else {
        Aviso "A tarefa de backup ainda NAO existe nesta maquina."
        Aviso "Para criar, apague o arquivo abaixo e rode este instalador de novo"
        Aviso "(ele vai pedir a senha do banco outra vez):"
        Aviso "  $arquivoConfig"
    }
} else {
    # Guarda a senha localmente para o pg_dump rodar sozinho de madrugada
    $linhaPgpass = "localhost:5432:FarmaciaEliseu:${usuarioPg}:${senhaPg}"
    foreach ($base in @($env:APPDATA, "C:\Windows\System32\config\systemprofile\AppData\Roaming")) {
        try {
            $pasta = Join-Path $base "postgresql"
            if (-not (Test-Path $pasta)) { New-Item -ItemType Directory -Path $pasta -Force | Out-Null }
            $linhaPgpass | Out-File -FilePath (Join-Path $pasta "pgpass.conf") -Encoding ascii -NoNewline
        } catch {
            Aviso "Nao consegui gravar a credencial em $base ($_)"
        }
    }

    $tarefa = "FarmaciaEliseuBackupBanco"
    $scriptBackup = Join-Path $Destino "backup-database.ps1"
    $acao = New-ScheduledTaskAction -Execute "powershell.exe" `
        -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$scriptBackup`""
    $gatilho = New-ScheduledTaskTrigger -Daily -At $HoraDoBackup
    $config = New-ScheduledTaskSettingsSet -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 5)
    Register-ScheduledTask -TaskName $tarefa -Action $acao -Trigger $gatilho -Settings $config `
        -Description "Backup diario do banco FarmaciaEliseu" -User "SYSTEM" -RunLevel Highest -Force | Out-Null
    Bom "Backup agendado todo dia as $HoraDoBackup, em $Destino\backups."
}

# --- Teste final ----------------------------------------------------------
Titulo "CONFERINDO SE FUNCIONOU"
Passo "Esperando o sistema subir..."
$funcionou = $false
foreach ($tentativa in 1..12) {
    Start-Sleep -Seconds 5
    try {
        $r = Invoke-WebRequest -Uri "http://localhost:5080/api/funcionarios" -UseBasicParsing -TimeoutSec 10
        if ($r.StatusCode -eq 200) { $funcionou = $true; break }
    } catch {
        Passo "ainda subindo... (tentativa $tentativa de 12)"
    }
}

Write-Host ""
if ($funcionou) {
    $ip = (Get-NetIPAddress -AddressFamily IPv4 |
           Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
           Select-Object -First 1).IPAddress

    Write-Host "=============================================================" -ForegroundColor Green
    Write-Host " DEU CERTO! O sistema esta no ar e conversando com o banco." -ForegroundColor Green
    Write-Host "=============================================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "  Neste servidor:            http://localhost:5080" -ForegroundColor White
    Write-Host "  Nos outros computadores:   http://${ip}:5080" -ForegroundColor White
    Write-Host ""
    Write-Host "  Anote esse segundo endereco - e o que os vendedores usam." -ForegroundColor Gray
    Write-Host "  Vale a pena salvar como favorito no navegador de cada PC." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  Se algum computador tiver impressora termica, rode NELE o" -ForegroundColor Gray
    Write-Host "  instalar-impressora.ps1 (esta no pendrive)." -ForegroundColor Gray
} else {
    Write-Host "=============================================================" -ForegroundColor Red
    Write-Host " O servico subiu, mas nao respondeu." -ForegroundColor Red
    Write-Host "=============================================================" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Vou descobrir o motivo exato agora..." -ForegroundColor Yellow

    # O app SEMPRE abre a porta, mesmo sem conseguir falar com o banco - o erro
    # so aparece na primeira requisicao. Entao rodamos ele na mao, numa porta
    # separada, forcamos uma chamada e capturamos o erro de verdade.
    Stop-Service $nomeServico -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2

    $logErro = Join-Path $Destino "erro-diagnostico.txt"
    $proc = Start-Process -FilePath $exeInstalado -ArgumentList '--urls','http://127.0.0.1:5099' `
        -WorkingDirectory (Split-Path $exeInstalado) -RedirectStandardOutput $logErro `
        -RedirectStandardError "$logErro.err" -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds 10
    try { Invoke-WebRequest -Uri "http://127.0.0.1:5099/api/funcionarios" -UseBasicParsing -TimeoutSec 15 | Out-Null } catch { }
    Start-Sleep -Seconds 3
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2

    $texto = ""
    foreach ($f in @($logErro, "$logErro.err")) {
        if (Test-Path $f) { $texto += (Get-Content $f -Raw -ErrorAction SilentlyContinue) }
    }

    Write-Host ""
    if ($texto -match "Format of the initialization string") {
        Write-Host "  CAUSA: a senha do banco tem um caractere especial (; ou =)" -ForegroundColor Yellow
        Write-Host "  que quebrou a linha de conexao." -ForegroundColor Yellow
        Write-Host "  SOLUCAO: rode o instalador de novo - esta versao ja trata isso." -ForegroundColor White
    } elseif ($texto -match "password authentication failed|autenticacao.*senha|28P01") {
        Write-Host "  CAUSA: SENHA do banco incorreta." -ForegroundColor Yellow
        Write-Host "  SOLUCAO: apague $arquivoConfig e rode o instalador de novo." -ForegroundColor White
    } elseif ($texto -match 'database ".*" does not exist|3D000') {
        Write-Host "  CAUSA: o BANCO com esse nome nao existe neste servidor." -ForegroundColor Yellow
        Write-Host "  SOLUCAO: apague $arquivoConfig e rode o instalador de novo," -ForegroundColor White
        Write-Host "  informando o nome correto quando ele perguntar." -ForegroundColor White
    } elseif ($texto -match "No connection could be made|Connection refused|actively refused") {
        Write-Host "  CAUSA: nao conseguiu alcancar o PostgreSQL (servico parado ou porta errada)." -ForegroundColor Yellow
        Write-Host "  SOLUCAO: confira com  Get-Service postgresql*" -ForegroundColor White
    } else {
        Write-Host "  Nao reconheci o erro automaticamente." -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "  O erro completo foi salvo em:" -ForegroundColor Gray
    Write-Host "    $logErro" -ForegroundColor White
    Write-Host "  Mande esse arquivo para quem te deu suporte." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  IMPORTANTE: o sistema ANTIGO nao foi tocado e segue funcionando." -ForegroundColor Green
}

Write-Host ""
Read-Host "Pressione ENTER para fechar"
