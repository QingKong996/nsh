$ErrorActionPreference = 'Stop'
$rounds = 48
$orders = 'ABCD','ABDC','ACBD','ACDB','ADBC','ADCB','BACD','BADC','BCAD','BCDA','BDAC','BDCA','CABD','CADB','CBAD','CBDA','CDAB','CDBA','DABC','DACB','DBAC','DBCA','DCAB','DCBA'
$versions = @{A='base'; B='pr'; C='uncached'; D='cached'}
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
    $outputs = @($outputs | Sort-Object)
    $file = "results/$Version-metrics.txt"
    if (!(Test-Path $file)) {
        $outputs | Set-Content $file -Encoding utf8
    } elseif (Compare-Object (Get-Content $file) $outputs) {
        throw "Inconsistent output for $Version"
    }
    $values
}
Write-Host "Measurements on $env:COMPUTERNAME"
foreach ($warmup in 'base','pr','uncached','cached','cached','uncached','pr','base') {
    $null = Measure-Variant $warmup
}
if (Compare-Object (Get-Content results/uncached-metrics.txt) (Get-Content results/cached-metrics.txt)) {
    throw 'Layout output changed after enabling the cache'
}
if (Compare-Object (Get-Content results/pr-metrics.txt) (Get-Content results/cached-metrics.txt)) {
    Write-Host 'PR and cached metrics differ. See the uploaded metrics.'
}
Write-Host 'Text size, glyph IDs and layer counts and Canvas metrics match for all 10 samples.'
$rows = foreach ($round in 1..$rounds) {
    $index = ($round - 1) % 24
    if ($round -gt 24) { $index = 23 - $index }
    $order = $orders[$index]
    $env:BENCH_ASCII_FIRST = [string]($round % 2)
    foreach ($letter in $order.ToCharArray()) {
        $version = $versions[[string]$letter]
        $sample = Measure-Variant $version
        $sample.round = $round
        $sample.version = $version
        $sample.order = $order
        $sample.asciiFirst = $env:BENCH_ASCII_FIRST
        [pscustomobject]$sample
    }
    if ($round % 3 -eq 0) { Write-Host "$round / $rounds rounds completed" }
}
$rows | Export-Csv -NoTypeInformation -LiteralPath results/native.csv
$summary = @(
    '### DirectWrite on one Windows runner, 48 rounds'
    ''
    'Median microseconds per new layout. Changes are medians of paired differences in percent.'
    ''
    '| Metric | Baseline | PR | Uncached | Cached | vs baseline | vs PR | vs uncached |'
    '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |'
)
$after = @($rows | Where-Object version -eq cached)
foreach ($key in $rows[0].PSObject.Properties.Name) {
    if ($key -notlike '*_us') { continue }
    $medians = @()
    $changes = @()
    foreach ($version in 'base','pr','uncached') {
        $reference = @($rows | Where-Object version -eq $version)
        $medians += '{0:F4}' -f (Get-Median $reference.$key)
        $deltas = for ($i = 0; $i -lt $rounds; $i++) {
            100.0 * ($after[$i].$key / $reference[$i].$key - 1)
        }
        $changes += '{0:F2}%' -f (Get-Median $deltas)
    }
    $medians += '{0:F4}' -f (Get-Median $after.$key)
    $summary += "| $key | $($medians -join ' | ') | $($changes -join ' | ') |"
}
$summary | Tee-Object -FilePath results/native.md
$summary >> $env:GITHUB_STEP_SUMMARY
