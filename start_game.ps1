$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$godot = Get-Command godot, godot4, Godot_v4.3-stable_win64.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $godot) {
    throw 'Godot was not found. Install Godot 4.3+ and add it to PATH.'
}
$backendScript = Join-Path $projectRoot 'start_backend.ps1'
$godotPath = if ($godot.Source) { $godot.Source } else { $godot.FullName }
$backendDir = Join-Path $projectRoot 'backend'
$backendPython = Join-Path $backendDir '.venv\Scripts\python.exe'
& powershell -NoProfile -ExecutionPolicy Bypass -File $backendScript -InstallOnly
$expectedBackendVersion = 'wechat-import-v1'
$backendProcess = $null
$ownsBackendProcess = $false
try {
	$existingHealth = $null
	try {
		$existingHealth = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/health' -TimeoutSec 2
	} catch {
		$existingHealth = $null
	}
	if ($existingHealth) {
		if ($existingHealth.backend_version -ne $expectedBackendVersion) {
			throw "Port 8000 is occupied by an outdated game backend. Close it and start the game again. Expected $expectedBackendVersion, received '$($existingHealth.backend_version)'."
		}
		$health = $existingHealth
		$ready = $true
	} else {
		$backendProcess = Start-Process -FilePath $backendPython -ArgumentList '-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8000' -WorkingDirectory $backendDir -WindowStyle Hidden -PassThru
		$ownsBackendProcess = $true
		$ready = $false
	}
	for ($attempt = 0; $attempt -lt 60; $attempt++) {
		if ($ready) {
			break
		}
		if ($backendProcess -and $backendProcess.HasExited) {
			throw "The local AI backend exited early with code $($backendProcess.ExitCode)."
		}
		try {
			$health = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/health' -TimeoutSec 2
			if ($health.status -eq 'ok' -and $health.backend_version -eq $expectedBackendVersion) {
				$ready = $true
				break
			}
        } catch {
            Start-Sleep -Seconds 1
        }
    }
    if (-not $ready) {
        throw 'The local AI backend did not become ready within 60 seconds.'
    }
    & $godotPath --path (Join-Path $projectRoot 'game')
} finally {
	if ($ownsBackendProcess -and $backendProcess -and -not $backendProcess.HasExited) {
		Stop-Process -Id $backendProcess.Id -Force
	}
}
