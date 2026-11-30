# Short link to the real installer: https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1
# Windows PowerShell 5.1 defaults to older TLS versions that GitHub rejects.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
& ([scriptblock]::Create((Invoke-RestMethod -UseBasicParsing 'https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1' -ErrorAction Stop))) -Agent codex
