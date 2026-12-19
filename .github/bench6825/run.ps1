param([string]$Mode)
$ErrorActionPreference = 'Stop'
$rounds = if ($Mode -eq 'counter') { 40 } else { 20 }
function Get-Median([double[]]$Values) {
    $ordered = @($Values | Sort-Object)
    $mid = [int]($ordered.Count / 2)
    ($ordered[$mid-1] + $ordered[$mid]) / 2
}
function Measure-Variant([string]$Version) {
    $exe = "$env:RUNNER_TEMP/$Mode-$Version.exe"
    $values = [ordered]@{}
    if ($Mode -eq 'counter') {
        $logLines = & $exe test examples/counter/App.tsx --trace 2>&1
        if ($LASTEXITCODE) { throw ($logLines | Out-String) }
        $trace = $logLines -join [Environment]::NewLine
        if ($trace -notmatch 'perf commit: (\d+) ops, (\d+).*?(\d+) mount items, (\d+) nodes') { throw $trace }
        $values.ops = [int]$Matches[1]
        $values.commit_us = [int]$Matches[2]
        $values.mount = [int]$Matches[3]
        $values.nodes = [int]$Matches[4]
        if ($trace -notmatch 'perf first frame: eval (\d+).*?total (\d+)') { throw $trace }
        $values.eval_us = [int]$Matches[1]
        $values.first_frame_us = [int]$Matches[2]
        if ($trace -notmatch 'perf phases: .*?layout (\d+).*?text (\d+)') { throw $trace }
        $values.layout_us = [int]$Matches[1]
        $values.text_us = [int]$Matches[2]
    } else {
        $logLines = & $exe --exact text::measure_6510_layout --nocapture 2>&1
        if ($LASTEXITCODE -or ($logLines -join ' ') -notmatch '1 passed') { throw ($logLines | Out-String) }
        foreach ($line in $logLines) {
            if ($line.ToString() -match 'SAMPLE (\w+) (\w+) ([\d.]+)') {
                $values["$($Matches[1])_$($Matches[2])_us"] = [double]$Matches[3]
            }
        }
        if ($values.Count -ne 16) { throw ($logLines | Out-String) }
    }
    $values
}
Write-Host "Measurements on $env:COMPUTERNAME"
foreach ($warmup in 'before','after','after','before') {
    $null = Measure-Variant $warmup
}
$rows = foreach ($round in 1..$rounds) {
    $order = if ($round % 2) { 'before','after' } else { 'after','before' }
    foreach ($version in $order) {
        $sample = Measure-Variant $version
        $sample.round = $round
        $sample.version = $version
        $sample.first = ($version -eq $order[0])
        [pscustomobject]$sample
    }
    if ($round % 5 -eq 0) { Write-Host "$round / $rounds pairs completed" }
}
$rows | Export-Csv -NoTypeInformation -LiteralPath "results/$Mode.csv"
$before = @($rows | Where-Object version -eq before)
$after = @($rows | Where-Object version -eq after)
$summary = @(
    "### $Mode ($rounds pairs, AB/BA, two warmups per version)"
    ''
    '| Metric | Before median | PR median | Median paired change | PR slower |'
    '| --- | ---: | ---: | ---: | ---: |'
)
foreach ($key in $rows[0].PSObject.Properties.Name) {
    if ($key -in 'round','version','first') { continue }
    $deltas = @(for ($i = 0; $i -lt $rounds; $i++) {
        100.0 * ($after[$i].$key / $before[$i].$key - 1)
    })
    $slower = @($deltas | Where-Object { $_ -gt 0 }).Count
    $summary += '| {0} | {1:F4} | {2:F4} | {3:F2}% | {4}/{5} |' -f $key,(Get-Median $before.$key),(Get-Median $after.$key),(Get-Median $deltas),$slower,$rounds
}
$summary | Tee-Object -FilePath "results/$Mode.md"
$summary >> $env:GITHUB_STEP_SUMMARY
'' >> $env:GITHUB_STEP_SUMMARY
