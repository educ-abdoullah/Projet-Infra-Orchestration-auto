[CmdletBinding()]
param(
    [ValidateSet('Prepare', 'Start', 'Status', 'Stop')]
    [string]$Action = 'Prepare',
    [switch]$DagTechnique,
    [switch]$Integration,
    [string]$MiroirTerraform
)

$ErrorActionPreference = 'Stop'
$codePath = Split-Path -Parent $PSScriptRoot
$previousTerraformEnvironment = @{}

function Invoke-Outil {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Executable a échoué (code $LASTEXITCODE)." }
}

function Protect-Secret {
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force
    $acl = [IO.FileSystemAclExtensions]::GetAccessControl(
        $item, [Security.AccessControl.AccessControlSections]::Access
    )
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($rule in $acl.GetAccessRules($true, $false, [Security.Principal.SecurityIdentifier])) {
        $acl.RemoveAccessRuleAll($rule)
    }
    foreach ($identity in @(
        [Security.Principal.WindowsIdentity]::GetCurrent().User
        [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
    )) {
        $rule = [Security.AccessControl.FileSystemAccessRule]::new($identity, 'FullControl', 'Allow')
        $acl.SetAccessRule($rule)
    }
    [IO.FileSystemAclExtensions]::SetAccessControl($item, $acl)
}

function New-Secret {
    param([switch]$Fernet)
    $entropy = [byte[]]::new(32)
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($entropy) } finally { $random.Dispose() }
    if ($Fernet) { return [Convert]::ToBase64String($entropy).Replace('+', '-').Replace('/', '_') }
    return [BitConverter]::ToString($entropy).Replace('-', '').ToLowerInvariant()
}

function Initialize-LocalFiles {
    foreach ($directory in '.secrets', '.runtime/prometheus', 'airflow/dags', 'data/generated', 'data/staging') {
        [IO.Directory]::CreateDirectory((Join-Path $codePath $directory)) | Out-Null
    }
    Protect-Secret '.secrets'

    if (-not (Test-Path -LiteralPath '.env')) {
        New-Item -ItemType File -Path '.env' | Out-Null
        Protect-Secret '.env'
        $envLines = foreach ($line in Get-Content -LiteralPath '.env.example') {
            if ($line -match '^([A-Z_]*(PASSWORD|SECRET|KEY))=$') {
                $name = $Matches[1]
                $value = New-Secret -Fernet:($name -eq 'AIRFLOW__CORE__FERNET_KEY')
                "$name=$value"
            } else { $line }
        }
        [IO.File]::WriteAllLines((Join-Path $codePath '.env'), [string[]]$envLines)
    }
    Protect-Secret '.env'

    $bootstrap = @'
# TEMPORAIRE — LOT 1. Les fichiers définitifs viennent du binôme.
global:
  scrape_interval: 5s
  evaluation_interval: 5s
scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
  - job_name: postgres
    static_configs:
      - targets: ['postgres-exporter:9187']
'@
    [IO.File]::WriteAllText((Join-Path $codePath '.runtime/prometheus/prometheus.yml'), $bootstrap)

    if ($DagTechnique -and -not (Test-Path -LiteralPath 'airflow/dags/lot1_smoke.py')) {
        $dag = @'
"""DAG technique temporaire, généré localement pour le LOT 1."""
import logging
import time
from datetime import datetime, timezone

from airflow.sdk import dag, task


@dag(dag_id="lot1_smoke", schedule=None, start_date=datetime(2026, 1, 1, tzinfo=timezone.utc))
def controle_infrastructure():
    @task
    def verifier():
        time.sleep(8)
        logging.getLogger(__name__).info("LOT1_SMOKE_OK")

    verifier.override(task_id="verification_a")()
    verifier.override(task_id="verification_b")()


controle_infrastructure()
'@
        [IO.File]::WriteAllText((Join-Path $codePath 'airflow/dags/lot1_smoke.py'), $dag)
    }
}

function Read-LocalSettings {
    if (-not (Test-Path -LiteralPath '.env' -PathType Leaf)) {
        throw 'Fichier .env absent. Lancer preparer.ps1 -Action Prepare.'
    }
    $settings = @{}
    foreach ($line in Get-Content -LiteralPath '.env') {
        if ($line -match '^\s*(#.*)?$') { continue }
        if ($line -notmatch '^([A-Z_][A-Z0-9_]*)=([a-zA-Z0-9_=-]+)$') {
            throw 'Format .env invalide. Utiliser NOM=valeur sans espace ni guillemets.'
        }
        $name = $Matches[1]
        if ($settings.ContainsKey($name)) { throw "Variable .env dupliquée : $name." }
        $settings[$name] = $Matches[2]
    }
    foreach ($line in Get-Content -LiteralPath '.env.example') {
        if ($line -match '^([A-Z_][A-Z0-9_]*)=') {
            $name = $Matches[1]
            if (-not $settings.ContainsKey($name)) { throw "Variable .env manquante : $name." }
            $processValue = [Environment]::GetEnvironmentVariable($name, 'Process')
            if ($processValue -and $processValue -cne $settings[$name]) {
                throw "Variable de session $name en conflit avec .env."
            }
        }
    }
    if ($settings.AIRFLOW_DB_PASSWORD -notmatch '^[A-Za-z0-9_-]+$') {
        throw 'AIRFLOW_DB_PASSWORD doit être utilisable dans un DSN PostgreSQL.'
    }
    foreach ($name in 'AIRFLOW_HOST_PORT', 'PROMETHEUS_HOST_PORT', 'API_HOST_PORT', 'GRAFANA_HOST_PORT') {
        $port = 0
        if (-not [int]::TryParse($settings[$name], [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
            throw "Port invalide : $name."
        }
    }
    return $settings
}

function Assert-AvailablePorts {
    param([hashtable]$Settings)
    $prefix = $Settings.PROJECT_PREFIX
    $publications = @{
        AIRFLOW_HOST_PORT = "$prefix-airflow-apiserver-1"
        PROMETHEUS_HOST_PORT = "$prefix-prometheus"
    }
    if ($Integration) {
        $publications.API_HOST_PORT = "$prefix-api-1"
        $publications.GRAFANA_HOST_PORT = "$prefix-grafana-1"
    }
    $listeners = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    $ports = @{}
    foreach ($name in $publications.Keys) {
        $port = [int]$Settings[$name]
        if ($ports.ContainsKey($port)) { throw "Port $port configuré pour deux interfaces." }
        $ports[$port] = $name
        if ($listeners.Port -contains $port) {
            $owners = @(Invoke-Outil docker @('ps', '--filter', "publish=$port", '--format', '{{.Names}}'))
            if ($owners.Count -ne 1 -or $owners[0] -ne $publications[$name]) {
                throw "Le port $port ($name) est déjà occupé hors du projet."
            }
        }
    }
}

function Get-SupervisionContainers {
    if (Test-Path -LiteralPath 'terraform/terraform.tfstate') {
        $outputs = Invoke-Outil terraform @('-chdir=terraform', 'output', '-json') | ConvertFrom-Json
        if ($outputs.conteneurs_supervision) {
            $outputs.conteneurs_supervision.value.prometheus
            $outputs.conteneurs_supervision.value.postgres_exporter
        }
    }
}

Push-Location $codePath
try {
    if ($Action -in 'Prepare', 'Start') { Initialize-LocalFiles }
    $settings = Read-LocalSettings
    if ($Action -in 'Prepare', 'Start') {
        $passwordFile = Join-Path $codePath '.secrets/postgres_exporter.pass'
        if (-not (Test-Path -LiteralPath $passwordFile)) {
            New-Item -ItemType File -Path $passwordFile | Out-Null
            Protect-Secret $passwordFile
            [IO.File]::WriteAllText($passwordFile, $settings.VENTES_EXPORTER_PASSWORD)
        }
        Protect-Secret $passwordFile
        if ([IO.File]::ReadAllText($passwordFile) -cne $settings.VENTES_EXPORTER_PASSWORD) {
            throw "Le secret de l'exporter diffère du .env. Effectuer une rotation coordonnée."
        }
    }

    $engine = Invoke-Outil docker @('info', '--format', '{{.OSType}} {{.MemTotal}}')
    $engineParts = "$engine".Split(' ')
    if ($engineParts[0] -ne 'linux' -or [long]$engineParts[1] -lt 4GB) {
        throw 'Le moteur Docker doit exécuter des conteneurs Linux et disposer de 4 Gio.'
    }
    $context = Invoke-Outil docker @('context', 'show')
    $endpoint = Invoke-Outil docker @('context', 'inspect', $context, '--format', '{{.Endpoints.docker.Host}}')
    if ($endpoint -notlike 'npipe:*' -or ($env:DOCKER_HOST -and $env:DOCKER_HOST -ne $endpoint)) {
        throw 'Sélectionner un contexte Docker Desktop Windows local.'
    }
    $compose = @('compose')
    if ($Integration) { $compose += @('--profile', 'integration') }

    switch ($Action) {
        'Prepare' {
            Assert-AvailablePorts $settings
            Invoke-Outil docker ($compose + @('config', '--quiet'))
            Write-Output 'Préparation locale et validation Compose terminées.'
        }
        'Start' {
            Assert-AvailablePorts $settings
            if ($Integration) {
                foreach ($file in 'api/Dockerfile', 'monitoring/prometheus/prometheus.yml', 'monitoring/grafana/provisioning') {
                    if (-not (Test-Path -LiteralPath $file)) { throw "Composant d'intégration absent : $file." }
                }
            }
            Invoke-Outil docker ($compose + @('config', '--quiet'))
            $terraformSettings = @{
                docker_host = $endpoint
                project_prefix = $settings.PROJECT_PREFIX
                prometheus_host_port = $settings.PROMETHEUS_HOST_PORT
                ventes_db_host = $settings.VENTES_DB_HOST
                ventes_db_port = $settings.VENTES_DB_PORT
                ventes_db_name = $settings.VENTES_DB_NAME
                ventes_exporter_user = $settings.VENTES_EXPORTER_USER
            }
            foreach ($name in $terraformSettings.Keys) {
                $variable = "TF_VAR_$name"
                $previousTerraformEnvironment[$variable] = [Environment]::GetEnvironmentVariable($variable, 'Process')
                [Environment]::SetEnvironmentVariable($variable, $terraformSettings[$name], 'Process')
            }

            $init = @('-chdir=terraform', 'init', '-input=false', '-no-color')
            if ($MiroirTerraform) { $init += "-plugin-dir=$MiroirTerraform" }
            Invoke-Outil terraform $init
            Invoke-Outil terraform @('-chdir=terraform', 'fmt', '-check')
            Invoke-Outil terraform @('-chdir=terraform', 'validate', '-no-color')

            foreach ($name in @(Get-SupervisionContainers)) {
                $nameFilter = 'name=^/{0}$' -f [regex]::Escape($name)
                $existing = @(Invoke-Outil docker @('ps', '-a', '--filter', $nameFilter, '--format', '{{.Status}}'))
                if ($existing -match '^(Exited|Created)') { Invoke-Outil docker @('start', $name) }
            }

            $plan = Join-Path $codePath '.runtime/start.tfplan'
            Invoke-Outil terraform @('-chdir=terraform', 'plan', '-input=false', '-no-color', "-out=$plan")
            $planned = Invoke-Outil terraform @('-chdir=terraform', 'show', '-json', $plan) | ConvertFrom-Json
            $removals = @($planned.resource_changes | Where-Object { $_.change.actions -contains 'delete' })
            if ($removals.Count) { throw 'Le plan prévoit des suppressions ou remplacements. Vérifier le plan séparément.' }
            Invoke-Outil terraform @('-chdir=terraform', 'apply', '-input=false', '-no-color', $plan)
            Invoke-Outil terraform @('-chdir=terraform', 'output', '-no-color')
            Invoke-Outil terraform @('-chdir=terraform', 'state', 'list')
            Invoke-Outil docker ($compose + @('up', '-d', '--wait', '--wait-timeout', '240'))
            Invoke-Outil docker ($compose + @('ps', '-a'))
        }
        'Status' {
            Invoke-Outil docker ($compose + @('ps', '-a'))
            foreach ($name in @(Get-SupervisionContainers)) {
                Invoke-Outil docker @('inspect', '--format', '{{.Name}} {{.State.Status}} {{.RestartCount}}', $name)
            }
        }
        'Stop' {
            Invoke-Outil docker (@('compose', '--profile', 'integration', 'stop'))
            foreach ($name in @(Get-SupervisionContainers)) {
                Invoke-Outil docker @('stop', $name)
            }
        }
    }
} finally {
    foreach ($variable in $previousTerraformEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($variable, $previousTerraformEnvironment[$variable], 'Process')
    }
    Pop-Location
}
