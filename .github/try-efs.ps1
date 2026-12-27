# Run with pwsh on a disposable Windows runner. EFS may issue a certificate to its account.
$ErrorActionPreference = 'Stop'
$marrow = (Resolve-Path "$PSScriptRoot\..\marrow.exe").Path
$top = Join-Path ([IO.Path]::GetTempPath()) "marrow-efs-$([guid]::NewGuid())"
$plain = "$top\plain"
$private = "$top\encrypted"
$old = "$private\upgrade"
$source = "$top\projects\sample"
$previous = $env:MARROW_HOME

function Test-Tree($folder, $encrypted) {
    $entries = @(Get-Item -LiteralPath $folder -Force) + @(Get-ChildItem -LiteralPath $folder -Force -Recurse)
    foreach ($entry in $entries) {
        $marked = ($entry.Attributes -band [IO.FileAttributes]::Encrypted) -ne 0
        if ($marked -eq $encrypted) { continue }
        if ($encrypted -and -not $entry.PSIsContainer -and ($entry.Name -cin 'lock', 'opening') -and $entry.Length -eq 0) {
            "EFS flag absent on empty lock file $($entry.FullName) (0 bytes)"
            continue
        }
        throw "Expected Encrypted=$encrypted on $($entry.FullName), length $($entry.Length)"
    }
    "Checked $($entries.Count) files and folders under $folder (Encrypted=$encrypted)"
}

# Marrow opens its two lock files for reading and writing, creating them if absent.
# Compare a separate file opened that way with a new file written before the first close.
function Test-FirstWrite($folder, $mode, $reopen) {
    $path = "$folder\control-$mode-$reopen"
    $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
    if ($reopen) {
        [IO.File]::Open($path, $mode, 'ReadWrite', $share).Dispose()
        "Control $mode, empty after close. Attributes $([IO.File]::GetAttributes($path))"
    }
    $file = [IO.File]::Open($path, $mode, 'ReadWrite', $share)
    try { $file.WriteByte(1) } finally { $file.Dispose() }
    $item = Get-Item -LiteralPath $path -Force
    "Control $mode, reopened=$reopen. After writing one byte, attributes $($item.Attributes)"
    if ($item.Length -ne 1 -or -not ($item.Attributes -band [IO.FileAttributes]::Encrypted)) {
        throw "Expected EFS on a one-byte file ($mode, reopened=$reopen)"
    }
    Remove-Item -LiteralPath $path
}

function Invoke-Marrow($folder, [string[]]$words) {
    $env:MARROW_HOME = $folder
    $text = (& $marrow @words) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "marrow $words failed ($LASTEXITCODE)" }
    $text
}

function Measure-Search($folder, $phrase) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $result = Invoke-Marrow $folder @($phrase, '--limit', '1')
    $watch.Stop()
    if (-not $result.Contains($phrase)) { throw "Did not find '$phrase' in $folder" }
    $watch.Elapsed.TotalMilliseconds
}

function Add-Message($text) {
    $record = @{ type = 'user'; sessionId = '1234abcd-1'; entrypoint = 'cli'; cwd = 'C:\work\sample'
        timestamp = [DateTime]::UtcNow.ToString('o'); message = @{ role = 'user'; content = $text } }
    [IO.File]::AppendAllText("$source\1234abcd-1.jsonl", ($record | ConvertTo-Json -Compress) + "`n")
}

try {
    foreach ($folder in $source, $plain, $private) { [IO.Directory]::CreateDirectory($folder) | Out-Null }
    & cipher.exe /e /b $private
    if ($LASTEXITCODE -ne 0) { throw "cipher could not enable EFS ($LASTEXITCODE)" }
    Test-Tree $private $true
    Test-Tree $plain $false

    Add-Message 'the kestrel circles'
    foreach ($folder in $plain, $private) {
        [IO.File]::WriteAllText("$folder\roots", "test`tclaude`t$top\projects`n")
        Invoke-Marrow $folder @('index') | Out-Null
        $null = Measure-Search $folder 'the kestrel circles'
        if (-not (Test-Path "$folder\catalog") -or -not (Get-ChildItem "$folder\segments" -File)) {
            throw "Missing index files in $folder"
        }
        Test-Tree $folder ($folder -eq $private)
    }

    Add-Message 'a swift returns'
    foreach ($folder in $plain, $private) {
        $null = Measure-Search $folder 'a swift returns'
        $null = Measure-Search $folder 'the kestrel circles'
        Test-Tree $folder ($folder -eq $private)
    }

    # Same source, alternating order. Wall time includes starting a process and reading its output.
    $times = @{ $plain = @(); $private = @() }
    foreach ($i in 0..8) {
        $pair = if ($i % 2) { $plain, $private } else { $private, $plain }
        foreach ($folder in $pair) { $times[$folder] += Measure-Search $folder 'a swift returns' }
    }
    'Warm search, median of nine runs on two messages. Plain {0:N2} ms, EFS {1:N2} ms.' -f @(
        ($times[$plain] | Sort-Object)[4], ($times[$private] | Sort-Object)[4]
    )

    # Write inside EFS. Moving plaintext files here from outside could carry their old attributes.
    $fixture = "$PSScriptRoot\..\tests\format-7"
    [IO.Directory]::CreateDirectory("$old\segments") | Out-Null
    foreach ($name in 'catalog', 'segments\0w0-0') {
        [IO.File]::WriteAllBytes("$old\$name", [IO.File]::ReadAllBytes("$fixture\$name"))
    }
    [IO.File]::WriteAllText("$old\roots", "test`tclaude`t$top\projects`n")
    Test-Tree $old $true
    $current = Get-Content -LiteralPath "$private\catalog" -TotalCount 1
    if ((Get-Content -LiteralPath "$old\catalog" -TotalCount 1) -ne 'marrow 7' -or $current -eq 'marrow 7') {
        throw 'Expected the fixture to be older than the new index'
    }
    $null = Measure-Search $old 'look where the badger digs'
    $null = Measure-Search $old 'a swift returns'
    $null = Measure-Search $old 'the walrus watches while the marmot sleeps'
    $format = Get-Content -LiteralPath "$old\catalog" -TotalCount 1
    if ($format -ne $current) { throw "Expected an upgrade from format 7 to $current, got $format" }
    Test-Tree $private $true
    Test-Tree $plain $false
    'EFS kept every file with data encrypted through a new index, an append and an upgrade.'
    Test-FirstWrite $private 'CreateNew' $false
    Test-FirstWrite $private 'OpenOrCreate' $false
    Test-FirstWrite $private 'OpenOrCreate' $true
} finally {
    $env:MARROW_HOME = $previous
    if (Test-Path -LiteralPath $top) { Remove-Item -LiteralPath $top -Recurse -Force }
}
