<#
.SYNOPSIS
    Exporta respostas individuais de Surveys do Genesys Cloud para CSV, usando APIs de Analytics e Quality.
    Divide o dia em multiplos periodos para contornar limitacoes de paginacao.

.DESCRIPTION
    Fluxo:
    1. Le configuracoes de Config.ps1
    2. Autentica via OAuth Client Credentials
    3. Divide o intervalo de datas em chunks menores (4 horas)
    4. Para cada chunk, consulta /api/v2/analytics/conversations/details/query
    5. Para cada conversationId, chama /api/v2/quality/conversations/{conversationId}/surveys
    6. Extrai perguntas, respostas, score e metadados
    7. Gera CSV consolidado na pasta Output E na Area de Trabalho

.NOTES
    Nao usa Python/Node/Docker. Apenas PowerShell nativo.
#>

param(
    [string]$ConfigPath = ".\Config.ps1"
)

# -------------------------
# Carregar Configuracao
# -------------------------
if (-not (Test-Path $ConfigPath)) {
    throw "Arquivo de configuracao nao encontrado: $ConfigPath"
}

. $ConfigPath

if (-not $Global:GenesysConfig) {
    throw "Configuracao nao foi carregada corretamente de $ConfigPath."
}

# Determinar a pasta base do script
$scriptRoot = $PSScriptRoot
if (-not $scriptRoot) {
    $scriptRoot = (Get-Location).Path
}

# Resolver caminhos completos para Output e Logs
$fullOutputFolder = Join-Path $scriptRoot $Global:GenesysConfig.OutputFolder
$fullLogsFolder   = Join-Path $scriptRoot $Global:GenesysConfig.LogsFolder

# Obter caminho da Area de Trabalho
$desktopPath = [System.IO.Path]::Combine($env:USERPROFILE, "Desktop")

# Garantir pastas
if (-not (Test-Path $fullOutputFolder)) {
    New-Item -ItemType Directory -Path $fullOutputFolder | Out-Null
}
if (-not (Test-Path $fullLogsFolder)) {
    New-Item -ItemType Directory -Path $fullLogsFolder | Out-Null
}

# Atualizar config para usar caminhos completos
$Global:GenesysConfig.OutputFolder = $fullOutputFolder
$Global:GenesysConfig.LogsFolder   = $fullLogsFolder

# -------------------------
# Utilidades de Logging
# -------------------------
function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "Info"
    )

    $cfg = $Global:GenesysConfig
    if (-not $cfg) { return }

    $logFolder = $cfg.LogsFolder
    if (-not (Test-Path $logFolder)) {
        New-Item -ItemType Directory -Path $logFolder | Out-Null
    }

    $logFile   = Join-Path $logFolder ("Export-Surveys_{0}.log" -f (Get-Date -Format "yyyy-MM-dd"))
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    $allowed = @("Error", "Info", "Debug")
    if ($allowed -notcontains $cfg.LogLevel) {
        $cfg.LogLevel = "Info"
    }

    if ($cfg.LogLevel -eq "Info" -and $Level -eq "Debug") {
        return
    }

    $entry = "[{0}] [{1}] {2}" -f $timestamp, $Level.ToUpper(), $Message
    Add-Content -Path $logFile -Value $entry

    Write-Host $entry
}

Write-Log "Configuracao carregada de $ConfigPath" "Info"
Write-Log "Chunk de horas configurado: 4 horas" "Info"
Write-Log "Area de Trabalho detectada: $desktopPath" "Info"

# -------------------------
# Autenticacao OAuth
# -------------------------
$Global:AccessToken      = $null
$Global:TokenExpiration  = Get-Date

function Get-AccessToken {
    if ($Global:AccessToken -and (Get-Date) -lt $Global:TokenExpiration.AddMinutes(-5)) {
        return $Global:AccessToken
    }

    $cfg = $Global:GenesysConfig

    $tokenUrl = "$($cfg.AuthBase)/oauth/token"
    $body = @{
        grant_type    = "client_credentials"
        client_id     = $cfg.ClientId
        client_secret = $cfg.ClientSecret
    }

    Write-Log "Solicitando novo token OAuth em $tokenUrl" "Info"

    try {
        $response = Invoke-RestMethod -Method Post -Uri $tokenUrl -Body $body -ContentType "application/x-www-form-urlencoded"
    }
    catch {
        Write-Log ("Erro ao obter token OAuth: {0}" -f $_.Exception.Message) "Error"
        throw
    }

    if (-not $response.access_token) {
        Write-Log "Resposta de token nao contem access_token." "Error"
        throw "Falha na autenticacao OAuth."
    }

    $Global:AccessToken = $response.access_token

    $expiresIn = $response.expires_in
    if (-not $expiresIn) { $expiresIn = 3600 }

    $Global:TokenExpiration = (Get-Date).AddSeconds([int]$expiresIn)

    Write-Log "Token OAuth obtido com sucesso. Expira em $($Global:TokenExpiration)." "Info"

    return $Global:AccessToken
}

function Get-AuthHeaders {
    $token = Get-AccessToken
    return @{
        Authorization = "Bearer $token"
    }
}

# -------------------------
# Calculo do intervalo de datas com divisao em chunks de 4 horas
# -------------------------
function Get-DateIntervals {
    $cfg = $Global:GenesysConfig
    $chunkHours = 4

    $start = $null
    $end   = $null

    switch ($cfg.IntervalMode) {
        "Today" {
            $start = (Get-Date).Date
            $end   = (Get-Date).Date.AddDays(1).AddMilliseconds(-1)
        }
        "Yesterday" {
            $start = (Get-Date).Date.AddDays(-1)
            $end   = (Get-Date).Date.AddMilliseconds(-1)
        }
        "LastNDays" {
            $end   = (Get-Date).Date.AddDays(1).AddMilliseconds(-1)
            $start = $end.AddDays(-$cfg.LastNDays)
        }
        "Custom" {
            $start = [datetime]::Parse($cfg.StartDate)
            $end   = [datetime]::Parse($cfg.EndDate).Date.AddDays(1).AddMilliseconds(-1)
        }
        default {
            throw "IntervalMode invalido: $($cfg.IntervalMode)"
        }
    }

    # Dividir em chunks de 4 horas
    $intervals = New-Object System.Collections.Generic.List[object]
    $current = $start

    while ($current -lt $end) {
        $chunkEnd = $current.AddHours($chunkHours)

        # Se o chunk ultrapassa o fim, ajusta para o fim real
        if ($chunkEnd -gt $end) {
            $chunkEnd = $end
        }

        $startUtc = $current.ToUniversalTime().ToString("o")
        $endUtc   = $chunkEnd.ToUniversalTime().ToString("o")

        # Formatar label separadamente
        $labelText = "{0:yyyy-MM-dd HH:mm} a {1:HH:mm}" -f $current, $chunkEnd

        $intervals.Add(@{
            start = $startUtc
            end   = $endUtc
            label = $labelText
        })

        $current = $chunkEnd
    }

    Write-Log "Intervalo dividido em $($intervals.Count) chunk(s) de 4 hora(s):" "Info"
    foreach ($iv in $intervals) {
        Write-Log "  - $($iv.label)" "Info"
    }

    return $intervals
}

# -------------------------
# Consulta de conversas (Analytics)
# -------------------------
function Get-ConversationsInInterval {
    param(
        [string]$StartUtc,
        [string]$EndUtc,
        [string]$Label = ""
    )

    $cfg      = $Global:GenesysConfig
    $baseUrl  = $cfg.RegionApiBase
    $pageSize = $cfg.PageSize

    $uri = "$baseUrl/api/v2/analytics/conversations/details/query"

    $allConversations = New-Object System.Collections.Generic.List[object]
    $cursor = $null
    $page   = 0

    do {
        $page++
        Write-Log "Consultando conversas $Label (Pagina $page)..." "Info"

        $body = @{
            interval = "$StartUtc/$EndUtc"
            paging   = @{
                pageSize = $pageSize
            }
        }

        if ($cursor) {
            $body.paging.cursor = $cursor
        }

        $jsonBody = $body | ConvertTo-Json -Depth 10

        try {
            $response = Invoke-RestMethod -Method Post -Uri $uri -Headers (Get-AuthHeaders) -Body $jsonBody -ContentType "application/json"
        }
        catch {
            Write-Log ("Erro na chamada de Analytics Conversations: {0}" -f $_.Exception.Message) "Error"
            break
        }

        if ($response.conversations) {
            $count = $response.conversations.Count
            Write-Log "Pagina $page retornou $count conversas." "Info"

            foreach ($conv in $response.conversations) {
                $allConversations.Add($conv)
            }
        } else {
            Write-Log "Nenhuma conversa retornada na pagina $page." "Info"
        }

        $cursor = $response.cursor

    } while ($cursor)

    Write-Log "Total de conversas coletadas para $Label : $($allConversations.Count)" "Info"

    return $allConversations
}

# -------------------------
# Obter Surveys por conversa (Quality)
# -------------------------
function Get-SurveysForConversation {
    param(
        [string]$ConversationId
    )

    $cfg     = $Global:GenesysConfig
    $baseUrl = $cfg.RegionApiBase
    $uri     = "$baseUrl/api/v2/quality/conversations/$ConversationId/surveys"

    Write-Log "Consultando surveys para ConversationId=$ConversationId" "Debug"

    try {
        $response = Invoke-RestMethod -Method Get -Uri $uri -Headers (Get-AuthHeaders)
    }
    catch {
        $msg = "Erro ao consultar surveys da conversa {0}: {1}" -f $ConversationId, $_.Exception.Message
        Write-Log $msg "Error"
        return $null
    }

    return $response
}

# -------------------------
# Correcao de textos com acentuacao quebrada
# -------------------------
function Fix-Text {
    param([string]$Text)

    if (-not $Text) { return $Text }

    try {
        $bytes = [System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($Text)
        $fixed = [System.Text.Encoding]::UTF8.GetString($bytes)
        return $fixed
    }
    catch {
        return $Text
    }
}

# -------------------------
# Cache de nomes de usuarios/filas
# -------------------------
$Global:UserNameCache  = @{}
$Global:QueueNameCache = @{}

function Get-AgentNameById {
    param(
        [string]$UserId
    )

    if (-not $UserId) { return $null }

    if ($Global:UserNameCache.ContainsKey($UserId)) {
        return $Global:UserNameCache[$UserId]
    }

    $cfg     = $Global:GenesysConfig
    $baseUrl = $cfg.RegionApiBase
    $uri     = "$baseUrl/api/v2/users/$UserId"

    Write-Log "Buscando nome do agente para UserId=$UserId" "Debug"

    try {
        $response = Invoke-RestMethod -Method Get -Uri $uri -Headers (Get-AuthHeaders)
    }
    catch {
        Write-Log ("Erro ao buscar usuario {0}: {1}" -f $UserId, $_.Exception.Message) "Error"
        return "[userId] $UserId"
    }

    $name = $response.name
    if (-not $name) {
        $name = "[userId] $UserId"
    }

    $Global:UserNameCache[$UserId] = $name
    return $name
}

function Get-QueueNameById {
    param(
        [string]$QueueId
    )

    if (-not $QueueId) { return $null }

    if ($Global:QueueNameCache.ContainsKey($QueueId)) {
        return $Global:QueueNameCache[$QueueId]
    }

    $cfg     = $Global:GenesysConfig
    $baseUrl = $cfg.RegionApiBase
    $uri     = "$baseUrl/api/v2/routing/queues/$QueueId"

    Write-Log "Buscando nome da fila para QueueId=$QueueId" "Debug"

    try {
        $response = Invoke-RestMethod -Method Get -Uri $uri -Headers (Get-AuthHeaders)
    }
    catch {
        Write-Log ("Erro ao buscar fila {0}: {1}" -f $QueueId, $_.Exception.Message) "Error"
        return "[queueId] $QueueId"
    }

    $name = $response.name
    if (-not $name) {
        $name = "[queueId] $QueueId"
    }

    $Global:QueueNameCache[$QueueId] = $name
    return $name
}

# -------------------------
# Extracao de perguntas/respostas da Survey
# -------------------------
function Expand-SurveyAnswers {
    param(
        [object]$SurveyDetail,
        [object]$ConversationDetail
    )

    $results = New-Object System.Collections.Generic.List[object]

    if (-not $SurveyDetail) {
        return $results
    }

    $surveyId         = $SurveyDetail.id
    $totalSurveyScore = $SurveyDetail.answers.totalScore
    $completedDate    = $SurveyDetail.completedDate

    $interactionDateStr = ""
    if ($completedDate) {
        $interactionDateStr = ([datetime]$completedDate).ToString("yyyy-MM-dd")
    }

    $conversationId = $ConversationDetail.conversationId

    # ANI / DNIS
    $ani  = $null
    $dnis = $null

    if ($ConversationDetail.participants) {
        $customerPart = $ConversationDetail.participants |
                        Where-Object { $_.purpose -in @("external","customer") } |
                        Select-Object -First 1

        if ($customerPart -and $customerPart.sessions) {
            $session = $customerPart.sessions |
                       Where-Object { $_.mediaType -eq "voice" } |
                       Select-Object -First 1

            if ($session) {
                $ani  = $session.ani
                $dnis = $session.dnis

                if ($ani)  { $ani  = $ani  -replace '^tel:', '' }
                if ($dnis) { $dnis = $dnis -replace '^tel:', '' }
            }
        }
    }

    # Agente / Fila
    $agentName = $null
    $queueName = $null
    $agentId   = $null
    $queueId   = $null

    if ($SurveyDetail.agent) {
        $agentId = $SurveyDetail.agent.id
    }
    if ($SurveyDetail.queue) {
        $queueId = $SurveyDetail.queue.id
    }

    if ($ConversationDetail.participants) {
        $agentPart = $ConversationDetail.participants |
                     Where-Object { $_.purpose -in @("agent","acd") } |
                     Select-Object -First 1

        if ($agentPart -and $agentPart.sessions) {
            $agentSession = $agentPart.sessions |
                            Where-Object { $_.mediaType -eq "voice" } |
                            Select-Object -First 1
            if ($agentSession) {
                if ($agentSession.queueName) { $queueName = $agentSession.queueName }
                if ($agentSession.queueId)   { $queueId   = $agentSession.queueId }
            }
        }
    }

    if ($agentId) {
        Write-Log "Resolvendo nome do agente a partir da survey, UserId=$agentId" "Debug"
        $agentName = Get-AgentNameById -UserId $agentId
        if ($agentName) { $agentName = Fix-Text $agentName }
    }

    if (-not $queueName -and $queueId) {
        Write-Log "QueueName nao encontrada via Analytics, buscando por QueueId=$queueId" "Debug"
        $queueName = Get-QueueNameById -QueueId $queueId
    }
    if ($queueName) { $queueName = Fix-Text $queueName }

    # Mapear perguntas e opcoes
    $questionMap = @{}
    $answerMap   = @{}

    if ($SurveyDetail.surveyForm -and $SurveyDetail.surveyForm.questionGroups) {
        foreach ($qg in $SurveyDetail.surveyForm.questionGroups) {
            $questionGroupId = $qg.id

            if (-not $qg.questions) { continue }

            foreach ($q in $qg.questions) {
                $questionId   = $q.id
                $questionText = $q.text

                $questionMap[$questionId] = @{
                    questionText    = $questionText
                    questionGroupId = $questionGroupId
                }

                if ($q.answerOptions) {
                    foreach ($opt in $q.answerOptions) {
                        $answerId = $opt.id
                        $answerMap[$answerId] = @{
                            answerText  = $opt.text
                            answerValue = $opt.value
                            questionId  = $questionId
                        }
                    }
                }
            }
        }
    }

    # Expandir respostas
    if ($SurveyDetail.answers -and $SurveyDetail.answers.questionGroupScores) {
        foreach ($qgsScore in $SurveyDetail.answers.questionGroupScores) {
            $questionGroupId = $qgsScore.questionGroupId

            if (-not $qgsScore.questionScores) { continue }

            foreach ($qs in $qgsScore.questionScores) {
                $questionId = $qs.questionId
                $answerId   = $qs.answerId
                $score      = $qs.score

                $questionText = $null
                if ($questionMap.ContainsKey($questionId)) {
                    $questionText = $questionMap[$questionId].questionText
                    $questionText = Fix-Text $questionText
                }

                $answerText  = $null
                $answerValue = $null

                if ($answerMap.ContainsKey($answerId)) {
                    $answerText  = $answerMap[$answerId].answerText
                    $answerText  = Fix-Text $answerText
                    $answerValue = $answerMap[$answerId].answerValue
                }

                $results.Add([PSCustomObject]@{
                    Date             = $interactionDateStr
                    ConversationId   = $conversationId
                    SurveyId         = $surveyId
                    Queue            = $queueName
                    Agent            = $agentName
                    ANI              = $ani
                    DNIS             = $dnis
                    Pergunta         = $questionText
                    Resposta         = $answerText
                    Valor            = $answerValue
                    QuestionScore    = $score
                    TotalSurveyScore = $totalSurveyScore
                })
            }
        }
    }

    return $results
}

# -------------------------
# Main
# -------------------------
Write-Log "Iniciando exportacao de surveys..." "Info"

$cfg = $Global:GenesysConfig

# 1) Obter intervalos divididos em chunks de 4 horas
$intervals = Get-DateIntervals

# 2) Para cada intervalo, buscar conversas e surveys
$allRows = New-Object System.Collections.Generic.List[object]

foreach ($interval in $intervals) {
    Write-Log "Processando intervalo: $($interval.label)" "Info"

    $conversations = Get-ConversationsInInterval -StartUtc $interval.start -EndUtc $interval.end -Label $interval.label

    if ($conversations.Count -eq 0) {
        Write-Log "Nenhuma conversa encontrada neste intervalo." "Info"
        continue
    }

    foreach ($conv in $conversations) {
        $conversationId = $conv.conversationId
        if (-not $conversationId) { continue }

        $survey = Get-SurveysForConversation -ConversationId $conversationId

        if (-not $survey) {
            Write-Log "Nenhuma survey associada a conversa $conversationId." "Debug"
            continue
        }

        $status = $survey.status
        if ($status -and $status -ne "Finished") {
            Write-Log "Survey $($survey.id) da conversa $conversationId nao esta concluida (status=$status). Ignorando." "Debug"
            continue
        }

        $detail = $survey

        $rows = Expand-SurveyAnswers -SurveyDetail $detail -ConversationDetail $conv

        foreach ($r in $rows) {
            $allRows.Add($r)
        }
    }
}

Write-Log "Total de linhas de perguntas/respostas coletadas: $($allRows.Count)" "Info"

if ($allRows.Count -eq 0) {
    Write-Log "Nenhuma resposta de survey encontrada. Encerrando sem gerar CSV." "Info"
    return
}

# 3) Gerar CSV consolidado em dois locais

$todayStr       = (Get-Date).ToString("yyyy-MM-dd")
$outputFileName = "{0}_{1}.csv" -f $cfg.OutputFilePrefix, $todayStr

# Caminho 1: Pasta Output
$outputPath = Join-Path $cfg.OutputFolder $outputFileName

# Caminho 2: Area de Trabalho
$desktopOutputPath = Join-Path $desktopPath $outputFileName

Write-Log "Gerando CSV em: $outputPath" "Info"
Write-Log "Gerando CSV em: $desktopOutputPath" "Info"

try {
    # Gerar CSV na pasta Output
    $allRows | Export-Csv -Path $outputPath -NoTypeInformation -Encoding UTF8
    Write-Log "CSV gerado com sucesso em: $outputPath" "Info"
}
catch {
    Write-Log ("Erro ao gerar CSV na pasta Output: {0}" -f $_.Exception.Message) "Error"
    throw
}

try {
    # Gerar CSV na Area de Trabalho
    $allRows | Export-Csv -Path $desktopOutputPath -NoTypeInformation -Encoding UTF8
    Write-Log "CSV gerado com sucesso em: $desktopOutputPath" "Info"
}
catch {
    Write-Log ("Erro ao gerar CSV na Area de Trabalho: {0}" -f $_.Exception.Message) "Error"
    throw
}

Write-Log "Exportacao concluida. Arquivos gerados:" "Info"
Write-Log "  - $outputPath" "Info"
Write-Log "  - $desktopOutputPath" "Info"
Write-Log "Total de registros no CSV: $($allRows.Count)" "Info"