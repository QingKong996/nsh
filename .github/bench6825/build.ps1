$ErrorActionPreference = 'Stop'
$ErrorActionPreference='Stop'
$source = 'crates/nsh-platform-windows/src'
$upload = '.github/bench6825'
function Add-AsciiProbe([string]$source, [string]$upload, [string]$version) {
    $text = Get-Content "$upload/text.rs" -Raw -Encoding utf8
    if ($version -eq 'cached') {
        $release = @"
                let mut cleared = 0;
                for face in engine.faces.borrow_mut().values_mut() {
                    if Rc::get_mut(face).unwrap().presentation.take().is_some() { cleared += 1; }
                }
                assert_eq!(cleared, 2);
"@
        $text = $text.Replace('// RELEASE_PRESENTATION', $release)
    }
    $canvas = Get-Content "$upload/canvas.rs" -Raw -Encoding utf8
    $code = (Get-Content "$source/canvas.rs" -Raw -Encoding utf8).Replace("`r","")
    $first = $code.IndexOf("fn make_layout(")
    $last = $code.IndexOf('/// The outlines of', $first)
    $raw = $code.Substring($first, $last-$first).Replace('fn make_layout(', 'fn timed_ascii_layout(')
    $raw = $raw.Replace('windows::core::Result<TextEntry>', 'windows::core::Result<(TextEntry, std::time::Instant, std::time::Instant, std::time::Instant, std::time::Instant)>')
    $raw = $raw.Replace('let layout = factory.CreateTextLayout', "let t1 = std::time::Instant::now();`n        let layout = factory.CreateTextLayout")
    $cut = $raw.IndexOf("`n", $raw.IndexOf('let layout = factory.CreateTextLayout'))
    $raw = $raw.Substring(0,$cut) + "`n        let t2 = std::time::Instant::now();`n        " + $raw.Substring($raw.IndexOf('let mut metrics = DWRITE_TEXT_METRICS'))
    $raw = $raw.Replace('let mut line =', "let t3 = std::time::Instant::now();`n        let mut line =")
    $raw = $raw.Replace('Ok(TextEntry {', "let t4 = std::time::Instant::now();`n        Ok((TextEntry {").Replace('        })', '        },t1,t2,t3,t4))')
    Add-Content "$source/text.rs" -Value ("`n"+$text) -Encoding utf8
    Add-Content "$source/canvas.rs" -Value ("`n"+$canvas+"`n#[cfg(test)]`n"+$raw) -Encoding utf8
}
$revisions = [ordered]@{uncached=$env:UNCACHED_SHA; cached=$env:CACHED_SHA}
foreach ($version in $revisions.Keys) {
    $revision = $revisions[$version]
    Write-Host "Building $version ($revision) on $env:COMPUTERNAME"
    git restore --source=$revision --worktree -- crates/nsh-core/src/text.rs crates/nsh-core/src/text_edit.rs "$source/text.rs" "$source/canvas.rs"
    if ($LASTEXITCODE) { throw "Cannot restore $revision" }
    git diff --exit-code $revision -- crates examples/counter Cargo.toml Cargo.lock
    if ($LASTEXITCODE) { throw "Source mismatch for $revision" }
    Add-AsciiProbe $source $upload $version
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
if (@($hashes.Hash | Sort-Object -Unique).Count -ne 2) { throw 'Expected distinct binaries' }
