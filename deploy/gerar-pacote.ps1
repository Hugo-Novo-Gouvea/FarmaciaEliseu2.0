# Monta o pacote que vai no pendrive do cliente.
#
# Gera FarmaciaEliseu-Instalacao.zip com tudo dentro (self-contained: o
# servidor do cliente nao precisa ter .NET nem Node instalados) e o
# LEIA-ME ao lado. Rode isto SEMPRE que for levar uma versao nova.
#
#   powershell -ExecutionPolicy Bypass -File deploy\gerar-pacote.ps1
param(
    [string]$Saida = "$PSScriptRoot\..\PARA-O-PENDRIVE"
)

$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $PSScriptRoot
$staging = Join-Path $env:TEMP "FarmaciaEliseu-Pacote"

Write-Host "1/5  Compilando a tela (frontend) ..." -ForegroundColor Cyan
Push-Location "$raiz\frontend"
cmd /c "npm run build" | Out-Null
if ($LASTEXITCODE -ne 0) { Pop-Location; throw "Falha no build do frontend." }
Pop-Location

# A tela compilada vai para dentro do backend: em producao o proprio
# backend serve o site, entao e um servico so na porta 5080.
$wwwroot = "$raiz\backend\FarmaciaEliseu.Api\wwwroot"
Get-ChildItem $wwwroot -Exclude ".gitkeep" | Remove-Item -Recurse -Force
Copy-Item "$raiz\frontend\dist\*" $wwwroot -Recurse -Force

if (Test-Path $staging) { Remove-Item $staging -Recurse -Force }
New-Item -ItemType Directory -Path $staging -Force | Out-Null

Write-Host "2/5  Publicando o backend (self-contained win-x64) ..." -ForegroundColor Cyan
dotnet publish "$raiz\backend\FarmaciaEliseu.Api\FarmaciaEliseu.Api.csproj" `
    -c Release -r win-x64 --self-contained true `
    -o "$staging\backend" --nologo -v q
if ($LASTEXITCODE -ne 0) { throw "Falha ao publicar o backend." }

Write-Host "3/5  Publicando o agente de impressao ..." -ForegroundColor Cyan
dotnet publish "$raiz\print-agent\FarmaciaEliseu.PrintAgent\FarmaciaEliseu.PrintAgent.csproj" `
    -c Release -r win-x64 --self-contained true `
    -o "$staging\print-agent" --nologo -v q
if ($LASTEXITCODE -ne 0) { throw "Falha ao publicar o agente de impressao." }

# A senha real do banco NUNCA entra no pacote: o instalador pergunta e
# grava o appsettings.Production.json na maquina do cliente.
Get-ChildItem $staging -Recurse -Filter "appsettings.Production.json" | Remove-Item -Force

Write-Host "4/5  Juntando os instaladores ..." -ForegroundColor Cyan
Copy-Item "$raiz\deploy\instalador\*" $staging -Force

if (Test-Path $Saida) { Remove-Item $Saida -Recurse -Force }
New-Item -ItemType Directory -Path $Saida -Force | Out-Null

Write-Host "5/5  Compactando ..." -ForegroundColor Cyan
# Compacta o CONTEUDO do staging, nao a pasta: se a pasta entrasse, o
# "Extrair tudo" do Windows criaria C:\...-Instalacao\...-Instalacao\ e
# o caminho do LEIA-ME nao bateria.
$zip = Join-Path $Saida "FarmaciaEliseu-Instalacao.zip"
Compress-Archive -Path "$staging\*" -DestinationPath $zip -CompressionLevel Optimal
Copy-Item "$raiz\deploy\instalador\LEIA-ME-INSTALACAO.txt" $Saida -Force

Remove-Item $staging -Recurse -Force

$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host ""
Write-Host "PRONTO. Copie para o pendrive o conteudo de:" -ForegroundColor Green
Write-Host "    $Saida"
Write-Host ""
Write-Host "    FarmaciaEliseu-Instalacao.zip   ($mb MB)"
Write-Host "    LEIA-ME-INSTALACAO.txt"
