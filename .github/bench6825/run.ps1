$ErrorActionPreference = 'Stop'
$rounds = 16
$cases = 'isolated','original','release','hold','fresh'
function Measure-Case([string]$version, [string]$scenario) {
    $env:PROBE_CASE = $scenario
    $exe = "$env:RUNNER_TEMP/native-$version.exe"
    $logLines = & $exe --exact text::compare_6825_layout --nocapture 2>&1
    if ($LASTEXITCODE -or ($logLines -join ' ') -notmatch '1 passed') { throw ($logLines | Out-String) }
    $values = [ordered]@{scenario=$scenario;version=$version}
    $outputs = foreach ($line in $logLines) {
        if ($line.ToString() -match 'SAMPLE (ascii|short|letters|ui|repeat) (\w+) ([\d.]+)') {
            $values["$($Matches[1])_$($Matches[2])"] = [double]$Matches[3]
        } elseif ($line.ToString() -match 'PROBE (\w+) ([\d.]+)') {
            $values[$Matches[1]] = [double]$Matches[2]
        } elseif ($line.ToString() -match 'OUTPUT (ascii|short|letters|ui|repeat) .+') {
            $Matches[0]
        }
    }
    if ($values.Count -ne 22 -or $outputs.Count -ne 5) { throw ($logLines | Out-String) }
    $file = 'results/ascii-metrics.txt'
    if (!(Test-Path $file)) {
        $outputs | Set-Content $file -Encoding utf8
    } elseif (Compare-Object (Get-Content $file) $outputs) {
        throw "Inconsistent ASCII output for $version $scenario"
    }
    $values
}
foreach ($version in 'cached','uncached') {
    $null = Measure-Case $version original
    $null = Measure-Case $version isolated
}
$rows = foreach ($round in 1..$rounds) {
    for ($i=0; $i -lt $cases.Count; $i++) {
        $scenario = $cases[($i+[Math]::Floor(($round-1)/2)) % $cases.Count]
        $order = if (($round+$i) % 2) {'uncached','cached'} else {'cached','uncached'}
        foreach ($version in $order) {
            $sample = Measure-Case $version $scenario
            $sample.round = $round
            $sample.first = ($order[0] -eq $version)
            [pscustomobject]$sample
        }
    }
    Write-Host "$round / $rounds complete"
}
$rows | Export-Csv -NoTypeInformation -LiteralPath results/diagnostics.csv
function Get-Median([double[]]$Values) {
    $ordered = @($Values | Sort-Object)
    $mid = [int]($ordered.Count / 2)
    ($ordered[$mid-1] + $ordered[$mid]) / 2
}
$summary = @(
    '### Windows layout diagnostics'
    ''
    'Full layouts in microseconds, individual stages and scan in nanoseconds. Raw DirectWrite skips presentation entirely.'
    ''
    '| Scenario | Metric | Uncached | Cached | Median paired change | Cached slower |'
    '| --- | --- | ---: | ---: | ---: | ---: |'
)
foreach ($scenario in $cases) {
    $group = @($rows | Where-Object scenario -eq $scenario)
    $before = @($group | Where-Object version -eq uncached)
    $after = @($group | Where-Object version -eq cached)
    foreach ($key in $rows[0].PSObject.Properties.Name) {
        if ($key -in 'round','version','scenario','first') { continue }
        $deltas = @(for ($i=0; $i -lt $rounds; $i++) {
            100.0 * ($after[$i].$key / $before[$i].$key - 1)
        })
        $slower = @($deltas | Where-Object { $_ -gt 0 }).Count
        $summary += '| {0} | {1} | {2:F3} | {3:F3} | {4:F2}% | {5}/{6} |' -f $scenario,$key,(Get-Median $before.$key),(Get-Median $after.$key),(Get-Median $deltas),$slower,$rounds
    }
}
$summary | Tee-Object -FilePath results/diagnostics.md
$summary >> $env:GITHUB_STEP_SUMMARY
