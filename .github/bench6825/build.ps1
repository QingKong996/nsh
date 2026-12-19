$ErrorActionPreference = 'Stop'
$source = 'crates/nsh-platform-windows/src'
$revisions = [ordered]@{base=$env:BASE_SHA; pr=$env:PR_SHA; uncached=$env:UNCACHED_SHA; cached=$env:CACHED_SHA}
foreach ($version in $revisions.Keys) {
    $revision = $revisions[$version]
    Write-Host "Building $version ($revision) on $env:COMPUTERNAME"
    git restore --source=$revision --worktree -- crates/nsh-core/src/text.rs crates/nsh-core/src/text_edit.rs "$source/text.rs" "$source/canvas.rs"
    if ($LASTEXITCODE) { throw "Cannot restore $revision" }
    git diff --exit-code $revision -- crates examples/counter Cargo.toml Cargo.lock
    if ($LASTEXITCODE) { throw "Source mismatch for $revision" }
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
    Copy-Item -LiteralPath $exe -Destination "$env:RUNNER_TEMP/native-$version.exe"
}
$hashes = Get-FileHash "$env:RUNNER_TEMP/native-*.exe"
$hashes | Format-List | Out-String | Tee-Object -FilePath results/host.txt -Append
if (@($hashes.Hash | Sort-Object -Unique).Count -ne 4) { throw 'Expected distinct binaries' }
