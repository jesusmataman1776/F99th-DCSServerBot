param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('Start','Stop','Restart','Status','Health')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'

$Dashboard = 'C:\F99th\Dashboard'
$App = Join-Path $Dashboard 'app.py'
$Python = 'C:\Users\YOUR_WINDOWS_USER\AppData\Local\Programs\Python\Python314\python.exe'
$Port = 8765
$LogDir = 'C:\F99th\ServerOps\Logs'
$PublicURL = 'https://YOUR-LIVEOPS-HOST.example/'

function Get-LiveOpsProcess {
    Get-CimInstance Win32_Process |
        Where-Object {
            $_.Name -eq 'python.exe' -and
            $_.ExecutablePath -eq $Python -and
            $_.CommandLine -match '(?i)(?:^|[\s"\\])app\.py(?:["\s]|$)' -and
            $_.CommandLine -match '--port\s+8765(?:\s|$)'
        }
}

function Start-LiveOps {
    if (@(Get-LiveOpsProcess).Count -gt 0) {
        Write-Output 'LiveOps is already running.'
        return
    }

    if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
        throw 'Port 8765 is occupied. Startup aborted.'
    }

    if (-not (Test-Path $App -PathType Leaf)) {
        throw 'LiveOps application file missing.'
    }

    if (-not (Test-Path $Python -PathType Leaf)) {
        throw 'Python executable missing.'
    }

    New-Item -ItemType Directory -Path $LogDir -Force |
        Out-Null

    $P = Start-Process `
        -FilePath $Python `
        -WorkingDirectory $Dashboard `
        -ArgumentList '-B -u app.py --port 8765' `
        -RedirectStandardOutput "$LogDir\LiveOps-stdout.log" `
        -RedirectStandardError "$LogDir\LiveOps-stderr.log" `
        -WindowStyle Hidden `
        -PassThru

    Start-Sleep -Seconds 3
    $P.Refresh()

    if ($P.HasExited) {
        throw 'LiveOps startup failed. Inspect the log files.'
    }

    Write-Output "LiveOps process started. PID: $($P.Id)"
    Get-LiveOpsHealth
}

function Stop-LiveOps {
    $Processes = @(Get-LiveOpsProcess)

    if ($Processes.Count -eq 0) {
        Write-Output 'LiveOps is already stopped.'
        return
    }

    if ($Processes.Count -gt 1) {
        throw 'Multiple matching processes. Manual inspection required.'
    }

    foreach ($P in $Processes) {
        Stop-Process -Id $P.ProcessId -Force
        Write-Output "LiveOps process stopped. PID: $($P.ProcessId)"
    }
}

function Get-LiveOpsHealth {
    $Processes = @(Get-LiveOpsProcess)
    $Faults = @()

    Write-Output '================================'
    Write-Output 'F99th LIVEOPS HEALTH REPORT'
    Write-Output '================================'
    Write-Output "Node: $env:COMPUTERNAME"
    Write-Output "Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

    if ($Processes.Count -eq 1) {
        $P = Get-Process -Id $Processes[0].ProcessId
        $RAM = [math]::Round($P.WorkingSet64 / 1MB,1)
        $Uptime = (Get-Date) - $P.StartTime

        Write-Output 'Process: RUNNING'
        Write-Output "PID: $($P.Id)"
        Write-Output "RAM: $RAM MB"
        Write-Output "Uptime: $($Uptime.ToString('dd\.hh\:mm\:ss'))"
    }
    else {
        Write-Output "Process instances: $($Processes.Count)"
        $Faults += 'Incorrect process count'
    }

    $ProcessIDs = @($Processes | ForEach-Object {
        $_.ProcessId
    })

    $Listener = Get-NetTCPConnection `
        -LocalPort $Port -State Listen `
        -ErrorAction SilentlyContinue |
        Where-Object {
            $_.OwningProcess -in $ProcessIDs
        }

    if ($Listener) {
        Write-Output 'TCP 8765: LISTENING'
    }
    else {
        Write-Output 'TCP 8765: FAIL'
        $Faults += 'Dashboard listener unavailable'
    }

    if (Test-Path $App -PathType Leaf) {
        Write-Output 'Application file: FOUND'
    }
    else {
        Write-Output 'Application file: MISSING'
        $Faults += 'Application file missing'
    }

    try {
        $Response = Invoke-WebRequest `
            -Uri 'http://127.0.0.1:8765/' `
            -UseBasicParsing -TimeoutSec 5

        Write-Output "Local HTTP: $($Response.StatusCode)"
    }
    catch {
        Write-Output 'Local HTTP: FAIL'
        $Faults += 'Local website unavailable'
    }

    try {
        $Response = Invoke-WebRequest `
            -Uri $PublicURL `
            -UseBasicParsing -TimeoutSec 10

        Write-Output "Public HTTPS: $($Response.StatusCode)"
    }
    catch {
        Write-Output 'Public HTTPS: FAIL'
        $Faults += 'Public website unavailable from this node'
    }

    Write-Output '--------------------------------'

    if ($Faults.Count -eq 0) {
        Write-Output 'STATUS: WEB CHECKS PASS'
    }
    else {
        Write-Output 'STATUS: FAULT DETECTED'
        $Faults | ForEach-Object {
            Write-Output "FAULT: $_"
        }
    }

    Write-Output 'Live aircraft data: NOT TESTED'
    Write-Output '================================'
}

switch ($Action) {
    'Start'   { Start-LiveOps }
    'Stop'    { Stop-LiveOps }
    'Restart' {
        Stop-LiveOps
        Start-Sleep -Seconds 3
        Start-LiveOps
    }
    'Status'  { Get-LiveOpsHealth }
    'Health'  { Get-LiveOpsHealth }
}