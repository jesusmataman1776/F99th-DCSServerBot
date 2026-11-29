$ErrorActionPreference = 'Stop'

$ProcessName = 'SRS-Server-Commandline'
$Port = 5002
$Config = 'C:\Users\YOUR_WINDOWS_USER\Saved Games\DCS.dcs_serverrelease\Config\SRS.cfg'

$Processes = @(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue)
$Faults = @()
$Warnings = @()

Write-Output "================================"
Write-Output "F99th SRS SYSTEM HEALTH REPORT"
Write-Output "================================"
Write-Output "Node: $env:COMPUTERNAME"
Write-Output "Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

# Process inspection
if ($Processes.Count -eq 0) {
    Write-Output "Process: STOPPED"
    $Faults += 'SRS process not running'
}
else {
    Write-Output "Process: RUNNING"
    Write-Output "Instances: $($Processes.Count)"

    foreach ($P in $Processes) {
        $Uptime = (Get-Date) - $P.StartTime
        $RAM = [math]::Round($P.WorkingSet64 / 1MB, 1)

        Write-Output "PID: $($P.Id)"
        Write-Output "RAM: $RAM MB"
        Write-Output "Uptime: $($Uptime.ToString('dd\.hh\:mm\:ss'))"

        # CPU utilization
        $CPU1 = $P.TotalProcessorTime.TotalSeconds
        $Timer = [Diagnostics.Stopwatch]::StartNew()
        Start-Sleep -Seconds 1
        $P.Refresh()
        $CPU2 = $P.TotalProcessorTime.TotalSeconds
        $CPU = [math]::Round(
            (($CPU2 - $CPU1) / $Timer.Elapsed.TotalSeconds) *
            100 / [Environment]::ProcessorCount, 2
        )
        Write-Output "CPU: $CPU%"
    }
}

# Duplicate process inspection
if ($Processes.Count -gt 1) {
    $Faults += 'Multiple SRS processes detected'
    Write-Output "Duplicate processes: DETECTED"
}
else {
    Write-Output "Duplicate processes: NONE"
}

# TCP port inspection
$PIDs = @($Processes | ForEach-Object { $_.Id })

$TCP = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Where-Object { $_.OwningProcess -in $PIDs })

if ($TCP.Count -gt 0) {
    Write-Output "TCP $Port : LISTENING"
}
else {
    Write-Output "TCP $Port : FAIL"
    $Faults += 'SRS TCP listener not detected'
}

# TCP connectivity inspection
$TCPTest = Test-NetConnection -ComputerName 127.0.0.1 `
    -Port $Port -InformationLevel Quiet -WarningAction SilentlyContinue

if ($TCPTest) {
    Write-Output "Local TCP connection: PASS"
}
else {
    Write-Output "Local TCP connection: FAIL"
    $Faults += 'Local TCP connection failed'
}

# UDP port inspection
$UDP = @(Get-NetUDPEndpoint -LocalPort $Port -ErrorAction SilentlyContinue |
    Where-Object { $_.OwningProcess -in $PIDs })

if ($UDP.Count -gt 0) {
    Write-Output "UDP $Port : BOUND"
}
else {
    Write-Output "UDP $Port : FAIL"
    $Faults += 'SRS UDP endpoint not detected'
}

# Configuration inspection
if (Test-Path -LiteralPath $Config -PathType Leaf) {
    Write-Output "Config file: FOUND"
}
else {
    Write-Output "Config file: MISSING"
    $Faults += 'Configuration file missing'
}

if ($Processes.Count -gt 0) {
    $CIM = @(Get-CimInstance Win32_Process |
        Where-Object { $_.ProcessId -in $PIDs })

    $ConfigMatch = @($CIM | Where-Object {
        $_.CommandLine -and
        $_.CommandLine.Replace('/', '\').Contains($Config)
    })

    if ($ConfigMatch.Count -eq $Processes.Count) {
        Write-Output "Startup config path: MATCH"
    }
    else {
        Write-Output "Startup config path: NOT VERIFIED"
        $Warnings += 'Verify SRS startup arguments'
    }
}

# Final health assessment
Write-Output "--------------------------------"

if ($Faults.Count -gt 0) {
    Write-Output "STATUS: UNSERVICEABLE"
    $Faults | ForEach-Object { Write-Output "FAULT: $_" }
}
elseif ($Warnings.Count -gt 0) {
    Write-Output "STATUS: DEGRADED"
}
else {
    Write-Output "STATUS: LOCAL CHECKS PASS"
}

$Warnings | ForEach-Object { Write-Output "WARNING: $_" }

Write-Output "External connectivity: NOT TESTED"
Write-Output "Radio communication: NOT TESTED"
Write-Output "================================"