# Continuous sync loop: monitors local download folder and transfers new chapters as they finish
$localDir = "C:\Users\jfper\Downloads\Hunter x Hunter (PDF)"
$remoteHost = "joseph@192.168.16.9"
$remoteDir = "/home/joseph/anime-stream/videos/mangas/hunter-x-hunter"

Write-Host "Starting automated continuous sync daemon..." -ForegroundColor Cyan

$serverSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

while ($true) {
    try {
        $serverFiles = ssh -o StrictHostKeyChecking=no $remoteHost "ls -1 '$remoteDir'"
        $serverSet.Clear()
        foreach ($line in $serverFiles) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                [void]$serverSet.Add($line.Trim())
            }
        }

        $localFiles = Get-ChildItem -Path $localDir -Filter "*.pdf" -ErrorAction SilentlyContinue
        $pending = @()
        foreach ($file in $localFiles) {
            if (-not $serverSet.Contains($file.Name)) {
                $pending += $file
            }
        }

        if ($pending.Count -gt 0) {
            Write-Host "[Sync] Found $($pending.Count) new chapter(s). Uploading..." -ForegroundColor Yellow
            foreach ($file in $pending) {
                # Ensure file is not locked by downloader
                try {
                    $stream = [System.IO.File]::Open($file.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::None)
                    $stream.Close()
                    $stream.Dispose()
                } catch {
                    # Still downloading, skip for next iteration
                    continue
                }

                scp -o StrictHostKeyChecking=no -q $file.FullName "${remoteHost}:${remoteDir}/"
                Write-Host "  Uploaded: $($file.Name)" -ForegroundColor Green
            }
        }

        $nodeProc = Get-Process -Name "node" -ErrorAction SilentlyContinue
        if (-not $nodeProc -and $pending.Count -eq 0 -and $localFiles.Count -ge 400) {
            Write-Host "[Sync] All downloads and uploads completed successfully!" -ForegroundColor Green
            break
        }
    } catch {
        Write-Warning "Sync iteration error: $_"
    }

    Start-Sleep -Seconds 25
}
