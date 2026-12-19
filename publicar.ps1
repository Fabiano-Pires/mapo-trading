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

$j = (Get-Content -LiteralPath $FEED -Raw -Encoding UTF8).Trim()
$h = Get-Content -LiteralPath $TPL -Raw -Encoding UTF8

if ($h -notmatch [regex]::Escape('/*__FEED__*/')) { throw 'Marcador /*__FEED__*/ ausente no template.' }

# snapshot embutido (funciona ao abrir o arquivo, sem servidor)
$out = $h.Replace('/*__FEED__*/', 'window.__FEED__ = ' + $j + ';')
Set-Content -LiteralPath (Join-Path $DOCS 'index.html') -Value $out -Encoding UTF8 -NoNewline

# feed cru, para quem quiser consumir via fetch em servidor
Copy-Item -LiteralPath $FEED -Destination (Join-Path $DOCS 'feed\feed.json') -Force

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
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) {
   Push-Location $REPO
   try {
      if (-not (Test-Path -LiteralPath (Join-Path $REPO '.git'))) {
         git init | Out-Null
         git branch -M main
      }
      git add -A
      $msg = 'snapshot ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
      git commit -m $msg 2>$null | Out-Null
      $remote = git remote 2>$null
      if ($remote) { git push origin main }
      else { Write-Output 'Sem remote configurado. Rode: git remote add origin <URL_DO_SEU_REPO>' }
   } finally { Pop-Location }
} else {
   Write-Output 'Git nao instalado. Instale Git for Windows ou use GitHub Desktop para enviar a pasta REPO_MAPO_19DEZ26.'
}
