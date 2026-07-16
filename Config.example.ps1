# Config.example.ps1
# COPIE ESTE ARQUIVO PARA Config.ps1 E PREENCHA COM SUAS CREDENCIAIS

$Global:GenesysConfig = [ordered]@{
    # Credenciais OAuth - SUBSTITUA COM SUAS CREDENCIAIS
    ClientId       = "SEU_CLIENT_ID_AQUI"
    ClientSecret   = "SEU_CLIENT_SECRET_AQUI"

    # Endpoints da API
    RegionApiBase  = "https://api.sae1.pure.cloud"
    AuthBase       = "https://login.sae1.pure.cloud"

    # Intervalo de datas
    IntervalMode   = "Yesterday"
    LastNDays      = 1
    StartDate      = "2026-07-16"
    EndDate        = "2026-07-16"

    # Pastas de saída
    OutputFolder   = "Output"
    LogsFolder     = "Logs"

    # Configurações
    OutputFilePrefix = "Survey"
    PageSize       = 100
    LogLevel       = "Info"
}