# Menu.ps1
Clear-Host

Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "     EXPORTADOR DE SURVEYS - GENESYS CLOUD" -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Selecione o periodo para exportacao:" -ForegroundColor Yellow
Write-Host ""
Write-Host "  1) Hoje" -ForegroundColor Green
Write-Host "  2) Ontem" -ForegroundColor Green
Write-Host "  3) Dia customizado (especificar data)" -ForegroundColor Green
Write-Host ""

$periodChoice = Read-Host "Digite sua opcao (1-3)"

$configPath = ".\Config.ps1"
$configContent = Get-Content $configPath -Raw

switch ($periodChoice) {
    "1" { 
        Write-Host ""
        Write-Host "Periodo selecionado: Hoje" -ForegroundColor Green
        $configContent = $configContent -replace 'IntervalMode\s*=\s*"[^"]*"', 'IntervalMode   = "Today"'
    }
    "2" { 
        Write-Host ""
        Write-Host "Periodo selecionado: Ontem" -ForegroundColor Green
        $configContent = $configContent -replace 'IntervalMode\s*=\s*"[^"]*"', 'IntervalMode   = "Yesterday"'
    }
    "3" { 
        Write-Host ""
        $dataInput = Read-Host "Digite a data (formato: yyyy-MM-dd, ex: 2026-07-16)"
        Write-Host "Periodo selecionado: $dataInput" -ForegroundColor Green
        $configContent = $configContent -replace 'IntervalMode\s*=\s*"[^"]*"', 'IntervalMode   = "Custom"'
        $configContent = $configContent -replace 'StartDate\s*=\s*"[^"]*"', "StartDate      = `"$dataInput`""
        $configContent = $configContent -replace 'EndDate\s*=\s*"[^"]*"', "EndDate        = `"$dataInput`""
    }
    default { 
        Write-Host ""
        Write-Host "Opcao invalida. Usando padrao: Ontem" -ForegroundColor Red
        $configContent = $configContent -replace 'IntervalMode\s*=\s*"[^"]*"', 'IntervalMode   = "Yesterday"'
    }
}

# Salvar config atualizado
Set-Content -Path $configPath -Value $configContent -Encoding UTF8

Write-Host ""
Write-Host "Iniciando exportacao..." -ForegroundColor Cyan
Write-Host ""

# Executar o script principal
$scriptPath = Join-Path $PSScriptRoot "Export-Surveys_V2.1.ps1"
& $scriptPath

Write-Host ""
Write-Host "Exportacao concluida!" -ForegroundColor Green
Write-Host "Pressione qualquer tecla para fechar..." -ForegroundColor Yellow
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")