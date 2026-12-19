$ErrorActionPreference = 'Stop'
$rounds = 30
$orders = 'ABC','BCA','CAB','CBA','BAC','ACB'
$versions = @{A='base'; B='uncached'; C='cached'}
function Get-Median([double[]]$Values) {
    $ordered = @($Values | Sort-Object)
    $mid = [int]($ordered.Count / 2)
    ($ordered[$mid-1] + $ordered[$mid]) / 2
}
function Measure-Variant([string]$Version) {
    $exe = "$env:RUNNER_TEMP/native-$Version.exe"
    $logLines = & $exe --exact text::compare_6825_layout --nocapture 2>&1
    if ($LASTEXITCODE -or ($logLines -join ' ') -notmatch '1 passed') { throw ($logLines | Out-String) }
    $values = [ordered]@{}
    $outputs = foreach ($line in $logLines) {
        if ($line.ToString() -match 'SAMPLE (\w+) (\w+) ([\d.]+)') {
            $values["$($Matches[1])_$($Matches[2])_us"] = [double]$Matches[3]
        } elseif ($line.ToString() -match 'OUTPUT .+') {
            $Matches[0]
        }
    }
    if ($values.Count -ne 20 -or $outputs.Count -ne 10) { throw ($logLines | Out-String) }
    $file = "results/$Version-metrics.txt"
    if (!(Test-Path $file)) {
        $outputs | Set-Content $file -Encoding utf8
    } elseif (Compare-Object (Get-Content $file) $outputs) {
        throw "Inconsistent output for $Version"
    }
    $values
}
Write-Host "Measurements on $env:COMPUTERNAME"
foreach ($warmup in 'base','uncached','cached','cached','uncached','base') {
    $null = Measure-Variant $warmup
}
if (Compare-Object (Get-Content results/uncached-metrics.txt) (Get-Content results/cached-metrics.txt)) {
    throw 'Layout output changed after enabling the cache'
}
Write-Host 'Text size, glyph IDs and layer counts and Canvas metrics match for all 10 samples.'
$rows = foreach ($round in 1..$rounds) {
    $order = $orders[($round-1) % 6]
    foreach ($letter in $order.ToCharArray()) {
        $version = $versions[[string]$letter]
        $sample = Measure-Variant $version
        $sample.round = $round
        $sample.version = $version
        $sample.order = $order
        [pscustomobject]$sample
    }
    if ($round % 3 -eq 0) { Write-Host "$round / $rounds rounds completed" }
}
$rows | Export-Csv -NoTypeInformation -LiteralPath results/native.csv
$baseline = @($rows | Where-Object version -eq base)
$before = @($rows | Where-Object version -eq uncached)
$after = @($rows | Where-Object version -eq cached)
$summary = @(
    '### DirectWrite on one runner (30 rounds, all six orders, two warmups per version)'
    ''
    'Times in microseconds per new layout. The paired change compares cached with uncached in each round.'
    ''
    '| Metric | Baseline | Uncached | Cached | Median paired change | Cached faster |'
    '| --- | ---: | ---: | ---: | ---: | ---: |'
)
foreach ($key in $rows[0].PSObject.Properties.Name) {
    if ($key -in 'round','version','order') { continue }
    $deltas = @(for ($i = 0; $i -lt $rounds; $i++) {
        100.0 * ($after[$i].$key / $before[$i].$key - 1)
    })
    $faster = @($deltas | Where-Object { $_ -lt 0 }).Count
    $summary += '| {0} | {1:F4} | {2:F4} | {3:F4} | {4:F2}% | {5}/{6} |' -f $key,(Get-Median $baseline.$key),(Get-Median $before.$key),(Get-Median $after.$key),(Get-Median $deltas),$faster,$rounds
}
$summary | Tee-Object -FilePath results/native.md
$summary >> $env:GITHUB_STEP_SUMMARY
