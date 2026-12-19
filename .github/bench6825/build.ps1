param([string]$Mode)
$ErrorActionPreference = 'Stop'
$source = 'crates/nsh-platform-windows/src'
foreach ($version in 'before','after') {
    $revision = if ($version -eq 'before') { $env:BASE_SHA } else { $env:PR_SHA }
    Write-Host "Building $version ($revision) on $env:COMPUTERNAME"
    git restore --source=$revision --worktree -- crates/nsh-core/src/text.rs crates/nsh-core/src/text_edit.rs "$source/text.rs" "$source/canvas.rs"
    if ($LASTEXITCODE) { throw "Cannot restore $revision" }
    git diff --exit-code $revision -- crates examples/counter Cargo.toml Cargo.lock
    if ($LASTEXITCODE) { throw "Source mismatch for $revision" }
    if ($Mode -eq 'counter') {
        cargo build --locked -p nsh-cli
        if ($LASTEXITCODE) { throw "Counter build failed for $revision" }
        $exe = 'target/debug/nsh.exe'
    } else {
        foreach ($module in 'text','canvas') {
            $snippet = Get-Content -LiteralPath ".github/bench6825/$module.rs" -Raw -Encoding utf8
            Add-Content -LiteralPath "$source/$module.rs" -Value ([Environment]::NewLine + $snippet) -Encoding utf8
        }
        cargo test --locked --release --no-default-features -p nsh-platform-windows --lib --no-run --message-format=json-render-diagnostics > "$env:RUNNER_TEMP/build-$version.jsonl"
        if ($LASTEXITCODE) { throw "Native build failed for $revision" }
        $exe = @(Get-Content "$env:RUNNER_TEMP/build-$version.jsonl" | ForEach-Object {
            $record = $_ | ConvertFrom-Json
            if ($record.target.name -eq 'nsh_platform_windows' -and $record.executable) { $record.executable }
        })
        if ($exe.Count -ne 1) { throw "Expected one native executable" }
        $exe = $exe[0]
    }
    Copy-Item -LiteralPath $exe -Destination "$env:RUNNER_TEMP/$Mode-$version.exe"
}
$hashes = Get-FileHash "$env:RUNNER_TEMP/$Mode-*.exe"
$hashes | Format-List | Out-String | Tee-Object -FilePath results/host.txt -Append
if (@($hashes.Hash | Sort-Object -Unique).Count -ne 2) { throw 'Expected distinct binaries' }
