param(
   # Quando o repositorio for PUBLICO, use -MascararConta para nao expor saldo/equity reais.
   [switch]$MascararConta
)

$ErrorActionPreference = 'Stop'

# ==== Configuracao ====
$MQL5 = 'C:\Users\fabia\AppData\Roaming\MetaQuotes\Terminal\0A509A325471F5C180C55A7585ABD80D\MQL5'
$REPO = Join-Path $MQL5 'REPO_MAPO_19DEZ26'
$FEED = Join-Path $MQL5 'Files\BROADCAST_FEED.json'
$TPL  = Join-Path $MQL5 'Files\BROADCAST_MATRIOSHKA_V2.html'
$DOCS = Join-Path $REPO 'docs'

# ==== 1. Build do index.html com feed embutido ====
if (-not (Test-Path -LiteralPath $FEED)) { throw "Feed nao encontrado: $FEED" }
if (-not (Test-Path -LiteralPath $TPL))  { throw "Template nao encontrado: $TPL" }

New-Item -ItemType Directory -Force -Path $DOCS | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $DOCS 'feed') | Out-Null

$j = $null
for ($i = 1; $i -le 20; $i++) {
   # O EA regrava o arquivo a cada segundo; durante a escrita o arquivo pode ficar vazio por milissegundos.
   try {
      $raw = Get-Content -LiteralPath $FEED -Raw -Encoding UTF8
      if ($raw -and $raw.Trim().Length -gt 100) {
         $teste = $raw | ConvertFrom-Json
         if ($teste.layers) { $j = $raw.Trim(); break }
      }
   } catch { }
   Start-Sleep -Milliseconds 250
}
if (-not $j) { throw 'Nao foi possivel ler um feed valido de BROADCAST_FEED.json (arquivo vazio ou em escrita).' }

# Mascara dados da conta quando solicitado (repositorio publico).
if ($MascararConta) {
   $obj = $j | ConvertFrom-Json
   foreach ($k in @('balance','equity','floating_pl','margin_free')) {
      if ($obj.PSObject.Properties.Name -contains $k) { $obj.$k = 0 }
   }
   $obj | Add-Member -NotePropertyName conta_mascarada -NotePropertyValue $true -Force
   $j = ($obj | ConvertTo-Json -Depth 12 -Compress)
   Write-Output 'FEED MASCARADO (saldo/equity zerados para publicacao publica)'
}

$h = Get-Content -LiteralPath $TPL -Raw -Encoding UTF8

if ($h -notmatch [regex]::Escape('/*__FEED__*/')) { throw 'Marcador /*__FEED__*/ ausente no template.' }

# snapshot embutido (funciona ao abrir o arquivo, sem servidor)
$out = $h.Replace('/*__FEED__*/', 'window.__FEED__ = ' + $j + ';')
Set-Content -LiteralPath (Join-Path $DOCS 'index.html') -Value $out -Encoding UTF8 -NoNewline

# feed cru, para quem quiser consumir via fetch em servidor (mesmo conteudo publicado)
Set-Content -LiteralPath (Join-Path $DOCS 'feed\feed.json') -Value $j -Encoding UTF8 -NoNewline

Write-Output ("BUILD OK -> " + (Join-Path $DOCS 'index.html') + " (" + (Get-Item (Join-Path $DOCS 'index.html')).Length + " bytes)")

# ==== 2. Sincroniza fontes MQL5 para o repo ====
$map = @{
   'Experts'   = 'mql5\Experts'
   'Indicators'= 'mql5\Indicators'
   'Scripts'   = 'mql5\Scripts'
   'Include'   = 'mql5\Include'
   'Presets'   = 'mql5\Presets'
}
foreach ($k in $map.Keys) {
   $src = Join-Path $MQL5 $k
   $dst = Join-Path $REPO $map[$k]
   if (Test-Path -LiteralPath $src) {
      New-Item -ItemType Directory -Force -Path $dst | Out-Null
      Copy-Item -Path (Join-Path $src '*.mq5') -Destination $dst -Force -ErrorAction SilentlyContinue
      Copy-Item -Path (Join-Path $src '*.mqh') -Destination $dst -Force -ErrorAction SilentlyContinue
      Copy-Item -Path (Join-Path $src '*.set') -Destination $dst -Force -ErrorAction SilentlyContinue
   }
}
Write-Output 'FONTES SINCRONIZADAS'

# ==== 3. Commit/push se o git existir ====
$gitExe = $null
$gc = Get-Command git -ErrorAction SilentlyContinue
if ($gc) { $gitExe = $gc.Source }
if (-not $gitExe) {
   # Nome do comando pode nao estar no PATH desta sessao; tenta os caminhos padrao do Git for Windows.
   foreach ($cand in @('C:\Program Files\Git\cmd\git.exe', 'C:\Program Files (x86)\Git\cmd\git.exe', "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")) {
      if (Test-Path -LiteralPath $cand) { $gitExe = $cand; break }
   }
}
if ($gitExe) {
   Push-Location $REPO
   try {
      if (-not (Test-Path -LiteralPath (Join-Path $REPO '.git'))) {
         & $gitExe init | Out-Null
         & $gitExe branch -M main
      }
      & $gitExe add -A
      $msg = 'snapshot ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
      & $gitExe commit -m $msg 2>$null | Out-Null
      $remote = & $gitExe remote 2>$null
      if ($remote) { & $gitExe push origin main }
      else { Write-Output 'Sem remote configurado. Rode: git remote add origin <URL_DO_SEU_REPO>' }
   } finally { Pop-Location }
} else {
   Write-Output 'Git nao instalado. Instale Git for Windows ou use GitHub Desktop para enviar a pasta REPO_MAPO_19DEZ26.'
}
