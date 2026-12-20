$ErrorActionPreference = 'Stop'
$timerApp = 'examples/gallery/Timer.tsx'
$gallery = 'examples/gallery/App.tsx'
(Get-Content $gallery -Raw) + "`nsetInterval(() => console.log('timer-tick'), 1000);" | Set-Content $timerApp
$order = 'base','final','final','base','final','base','base','final'
foreach ($case in 'quick','timer','paused') {
    $app = if ($case -eq 'timer') { $timerApp } else { $gallery }
    $pause = if ($case -eq 'paused') { 6500 } else { 2200 }
    $entry = (Resolve-Path $app).Path.Replace('\','/')
    $steps = @"
import { open, test } from "nsh/test";
test("navigation", async () => {
const app = await open("$entry", { network: "live" });
await app.wait(1200);
await app.wait(1300);
await app.press("label:DataTable");
await app.wait(750);
await app.back();
await app.wait($pause);
await app.waitFor("label:Accordion");
await app.press("label:DataTable");
await app.wait(750);
await app.back();
await app.wait(7500);
await app.waitFor("label:Accordion");
}, 120000);
"@
    $steps | Set-Content examples/gallery/navigation.test.ts
    $round = 0
    foreach ($version in $order) {
        $round++
        $prefix = "$PWD/results/$case-$round-$version"
        $env:NSH_RUNTIME = "$PWD/results/$version"
        $env:GRAPH_LOG = "$prefix.stats"
        ./results/nsh.exe test examples/gallery/navigation.test.ts --target windows --trace *> "$prefix.log"
        if ($LASTEXITCODE) {
            Get-Content "$prefix.log" -Tail 20
            throw "$case $round failed"
        }
        $trace = Get-Content "$prefix.log" -Raw
        $opens = [regex]::Matches($trace, 'perf commit: (\d+) ops, (\d+)µs .*? (\d+) mount items, (\d+) nodes') |
            Where-Object { [int]$_.Groups[3].Value -gt 1500 -and [int]$_.Groups[4].Value -gt 1000 }
        if (@($opens).Count -ne 2) { throw "Unexpected open count for $prefix" }
        $sample = Import-Csv "$prefix.stats" -Header phase,live,slots,bytes | Select-Object -Last 1
        if (!$sample -or [int]$sample.live -gt 1000) { throw "Missing home sample for $prefix" }
        $row = [pscustomobject]@{
            scenario = $case
            round = $round
            version = $version
            first_us = $opens[0].Groups[2].Value
            reopen_us = $opens[1].Groups[2].Value
            mounts = $opens[1].Groups[3].Value
            nodes = $opens[1].Groups[4].Value
            live = $sample.live
            slots = $sample.slots
            retained_bytes = $sample.bytes
            last_sample = $sample.phase
            ticks = [regex]::Matches($trace,'timer-tick').Count
        }
        $row | Export-Csv results/samples.csv -Append -NoTypeInformation
        $row | ConvertTo-Json -Compress
    }
}
Get-Content results/samples.csv >> $env:GITHUB_STEP_SUMMARY

