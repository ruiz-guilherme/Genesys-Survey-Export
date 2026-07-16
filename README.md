# Genesys Survey Export

Ferramenta em PowerShell para exportar respostas individuais de pesquisas de satisfação (Customer Surveys) do Genesys Cloud CX, usando as APIs de Analytics e Quality.

## Características

- ✅ Exportação automática de surveys com divisão em chunks de 4 horas
- ✅ Menu interativo para seleção de período (Hoje, Ontem, Dia Customizado)
- ✅ Geração de CSV em dois locais: pasta Output e Área de Trabalho
- ✅ Suporte a múltiplas perguntas e respostas por survey
- ✅ Logs detalhados de execução
- ✅ Cache de nomes de agentes e filas
- ✅ Tratamento automático de acentuação

## Estrutura

```text
Genesys Survey Export/
│
├── Config.ps1
├── Export-Surveys_V2.1.ps1
├── Menu.ps1
├── Executar-Survey.bat
├── Output/
├── Logs/
└── README.md
```

## Pré-requisitos

- Windows com PowerShell 5.x ou superior
- Credenciais OAuth Client Credentials válidas no Genesys Cloud
- Acesso à região da API (ex.: `https://api.sae1.pure.cloud`)

## Configuração

### 1. Editar `Config.ps1`

Configure as credenciais e endpoints:

```powershell
$Global:GenesysConfig = [ordered]@{
    # Credenciais OAuth
    ClientId       = "seu-client-id"
    ClientSecret   = "seu-client-secret"

    # Endpoints da API
    RegionApiBase  = "https://api.sae1.pure.cloud"
    AuthBase       = "https://login.sae1.pure.cloud"

    # Intervalo de datas (padrão)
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
```

## Execução

### Opção 1: Menu Interativo (Recomendado)

Clique 2x no arquivo `Executar-Survey.bat`:

1. Selecione o período:
   - **1) Hoje** - Exporta surveys de hoje
   - **2) Ontem** - Exporta surveys de ontem
   - **3) Dia customizado** - Digite a data no formato `yyyy-MM-dd`

2. O script executa automaticamente com intervalo de 4 horas

### Opção 2: PowerShell Direto

```powershell
cd ".\Genesys Survey Export"
.\Export-Surveys_V2.1.ps1
```

O script irá:

1. Ler configurações de `Config.ps1`
2. Autenticar via OAuth Client Credentials
3. Dividir o período em chunks de 4 horas
4. Para cada chunk:
   - Buscar conversas via `/api/v2/analytics/conversations/details/query`
   - Para cada conversa, buscar surveys via `/api/v2/quality/conversations/{conversationId}/surveys`
   - Extrair perguntas, respostas e metadados
5. Gerar CSV consolidado em dois locais:
   - `Output/Survey_YYYY-MM-DD.csv`
   - `C:\Users|$$usuario]\Desktop\Survey_YYYY-MM-DD.csv`

## Saída

### Arquivo CSV

Nome: `Survey_YYYY-MM-DD.csv`

Colunas:

- **Date** - Data da resposta (yyyy-MM-dd)
- **ConversationId** - ID da conversa
- **SurveyId** - ID da survey
- **Queue** - Nome da fila
- **Agent** - Nome do agente
- **ANI** - Número do cliente
- **DNIS** - Número discado
- **Pergunta** - Texto da pergunta
- **Resposta** - Texto da resposta selecionada
- **Valor** - Valor numérico da resposta (ex: 0, 1, 5)
- **QuestionScore** - Score da pergunta individual
- **TotalSurveyScore** - Score total da survey

### Logs

Arquivo: `Logs/Export-Surveys_YYYY-MM-DD.log`

Contém informações detalhadas de execução, erros e debug.

## Uso no Excel

Abra o CSV no Excel e utilize Tabelas Dinâmicas para análises como:

- **Distribuição de notas**: Quantas respostas 0, 1, 2, 3, 4, 5?
- **Por fila**: Qual fila recebeu mais notas baixas?
- **Por agente**: Qual agente teve melhor desempenho?
- **Por pergunta**: Qual pergunta teve mais respostas negativas?

Exemplo de Tabela Dinâmica:

- Linhas: `Pergunta`
- Colunas: `Valor`
- Valores: Contar de `SurveyId`

## Divisão em Chunks

O script divide cada dia em **6 períodos de 4 horas** para contornar limitações de paginação da API:

- 00:00 - 04:00
- 04:00 - 08:00
- 08:00 - 12:00
- 12:00 - 16:00
- 16:00 - 20:00
- 20:00 - 24:00

Isso garante que nenhuma survey seja perdida, mesmo com alto volume de dados.

## Troubleshooting

### Erro: "Arquivo de configuracao nao encontrado"

- Verifique se `Config.ps1` está na mesma pasta que `Export-Surveys_V2.1.ps1`
- Certifique-se de que o arquivo não foi movido ou renomeado

### Erro: "Falha na autenticacao OAuth"

- Verifique `ClientId` e `ClientSecret` em `Config.ps1`
- Confirme que as credenciais estão válidas no Genesys Cloud
- Verifique se `AuthBase` está correto para sua região

### Nenhuma survey encontrada

- Verifique se há surveys concluídas no período selecionado
- Confirme que o `IntervalMode` está correto
- Verifique os logs em `Logs/Export-Surveys_YYYY-MM-DD.log`

### CSV não aparece na Área de Trabalho

- Verifique se o caminho da Área de Trabalho está acessível
- Confirme que há permissão de escrita no Desktop
- Verifique os logs para mensagens de erro

## Logs

Os logs são salvos em `Logs/Export-Surveys_YYYY-MM-DD.log` com informações:

- Autenticação OAuth
- Intervalos processados
- Conversas encontradas por chunk
- Surveys processadas
- Erros e exceções
- Arquivos gerados

Nível de log configurável em `Config.ps1`:

- `"Info"` - Mensagens principais
- `"Debug"` - Detalhes adicionais
- `"Error"` - Apenas erros

## Performance

- **Tempo típico**: 2-5 minutos por dia (dependendo do volume)
- **Limite de API**: 100 conversas por página (configurável em `PageSize`)
- **Chunks**: 4 horas cada (6 chunks por dia)

## Segurança

⚠️ **Importante**:

- Nunca compartilhe `Config.ps1` com credenciais
- Use variáveis de ambiente ou gerenciador de secrets em produção
- Revise os logs regularmente para atividades suspeitas

## ⚠️ Importante - Configuração

Este repositório **não contém credenciais**. Você precisa:

1. Copiar `Config.example.ps1` para `Config.ps1`
2. Adicionar suas credenciais OAuth
3. Consultar [SETUP.md](SETUP.md) para detalhes

Veja `.gitignore` para arquivos ignorados por segurança.
