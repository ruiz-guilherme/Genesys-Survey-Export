# Setup - Configuração Inicial

## 1. Clonar o repositório

```bash
git clone https://github.com/seu-usuario/Genesys-Survey-Export.git
cd Genesys-Survey-Export
```

## 2. Configurar credenciais

1. Copie `Config.example.ps1` para `Config.ps1`:

   ```powershell
   Copy-Item Config.example.ps1 Config.ps1
   ```

2. Edite `Config.ps1` com suas credenciais:
   - `ClientId` - Obtenha no Genesys Cloud
   - `ClientSecret` - Obtenha no Genesys Cloud
   - `RegionApiBase` - Sua região (ex: sae1, us-east-1)
   - `AuthBase` - Endpoint de autenticação

## 3. Executar

Clique 2x em `Executar-Survey.bat` ou execute:

```powershell
.\Export-Surveys_V2.1.ps1
```

## 4. Obter Credenciais OAuth

No Genesys Cloud:

1. Admin → Integrations → OAuth
2. Create Client Credentials
3. Copie `Client ID` e `Client Secret`
4. Cole em `Config.ps1`

⚠️ **Nunca compartilhe suas credenciais!**
