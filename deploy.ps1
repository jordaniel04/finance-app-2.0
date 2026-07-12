# Construye y despliega la app a Firebase Hosting usando las variables de .env
# Uso: .\deploy.ps1

$envFile = Join-Path $PSScriptRoot ".env"
if (-not (Test-Path $envFile)) {
    Write-Error "No se encontró .env. Copia .env.example como .env y completa los valores."
    exit 1
}

$vars = @{}
Get-Content $envFile | ForEach-Object {
    if ($_ -match '^\s*#' -or $_ -match '^\s*$') { return }
    $parts = $_ -split '=', 2
    $vars[$parts[0].Trim()] = $parts[1].Trim()
}

foreach ($key in @('USER_EMAIL_1', 'USER_EMAIL_2', 'GEMINI_API_KEY')) {
    if (-not $vars.ContainsKey($key) -or [string]::IsNullOrWhiteSpace($vars[$key])) {
        Write-Error "Falta la variable '$key' en .env"
        exit 1
    }
}

Write-Host "Construyendo build web con variables de .env..."
flutter build web `
    --no-tree-shake-icons `
    --dart-define=USER_EMAIL_1=$($vars['USER_EMAIL_1']) `
    --dart-define=USER_EMAIL_2=$($vars['USER_EMAIL_2']) `
    --dart-define=GEMINI_API_KEY=$($vars['GEMINI_API_KEY'])

if ($LASTEXITCODE -ne 0) {
    Write-Error "flutter build web falló."
    exit 1
}

Write-Host "Desplegando a Firebase Hosting..."
firebase deploy --only hosting
