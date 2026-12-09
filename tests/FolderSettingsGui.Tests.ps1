#requires -Version 5.1

$gui = Join-Path (Split-Path $PSScriptRoot -Parent) 'FolderSettingsGui.ps1'
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($gui, [ref] $tokens, [ref] $errors)
if ($errors.Count) { throw ($errors | Out-String) }
foreach ($name in 'ConvertTo-PowerShellLiteral', 'Get-NewBackupXmlPath', 'Get-FolderSettingsCommand',
        'Read-ProcessOutput', 'Add-LogRow', 'Write-OperationLog') {
    $definition = $ast.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true)
    if (-not $definition) { throw "Missing function: $name" }
    Invoke-Expression $definition.Extent.Text
}

function Invoke-TestCommand {
    param([string] $PowerShell, [string] $Command)
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $PowerShell
    $info.Arguments = "-NoProfile -NonInteractive -Command `"& ([scriptblock]::Create([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$encoded'))))`""
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()
    $result = [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = $stdout.GetAwaiter().GetResult()
        ErrorOutput = $stderr.GetAwaiter().GetResult()
    }
    $process.Dispose()
    return $result
}

$directory = Join-Path ([IO.Path]::GetTempPath()) ("folder-settings-test-" + [guid]::NewGuid().ToString('N'))
[void] [IO.Directory]::CreateDirectory($directory)
try {
    $script:logRows = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
    $Output = New-Object PSObject
    $Output | Add-Member -MemberType ScriptMethod -Name ScrollIntoView -Value { param($row) }
    $script:logError = $false
    $stream = New-Object IO.MemoryStream
    $script:logWriter = New-Object IO.StreamWriter($stream)
    Write-OperationLog -Source 'stderr' -Message 'Example error'
    $row = $script:logRows[0]
    if ($row.Time -notmatch '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$' -or
        $row.Source -ne 'stderr' -or $row.Message -ne 'Example error') {
        throw 'Log table must contain the timestamp, source and complete message.'
    }
    $stream.Position = 0
    $reader = New-Object IO.StreamReader($stream)
    if ($reader.ReadToEnd() -notmatch '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[stderr\] Example error') {
        throw 'The saved log must use the requested time format and contain the source and message.'
    }
    $reader.Dispose()
    Write-OperationLog -Message 'Write after close'
    if (-not $script:logError -or
        @($script:logRows | Where-Object { $_.Source -eq 'ERROR' -and $_.Message -like '*Cannot write*' }).Count -ne 1) {
        throw 'Log write errors must be visible in the table.'
    }
    $script:logWriter = $null
    for ($i = 0; $i -lt 5000; $i++) { Add-LogRow 'time' 'test' "line-$i" }
    if ($script:logRows.Count -ne 5000 -or $script:logRows[4999].Message -ne 'line-4999') {
        throw 'The log table must retain at most the latest 5000 rows.'
    }

    function Write-OperationLog {
        param([string] $Message, [string] $Source = 'GUI')
        [void] $script:capturedLines.Add("${Source}: $Message")
    }

    $names = @(
        @{ Folder = 'c:\test\test'; Expected = 'c-test.test.xml' },
        @{ Folder = 'D:\Folder Name\Sub.folder\'; Expected = 'd-Folder Name.Sub.folder.xml' },
        @{ Folder = 'C:\single'; Expected = 'c-single.xml' }
    )
    foreach ($case in $names) {
        $actual = Get-NewBackupXmlPath -Directory $directory -Folder $case.Folder
        if ($actual -cne (Join-Path $directory $case.Expected)) {
            throw "Unexpected backup XML path for $($case.Folder): $actual"
        }
    }

    $mock = Join-Path $directory "script's mock.ps1"
    @'
[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='High')]
param([string] $Mode, [string] $FolderPath, [string] $XmlPath, [switch] $IncludeAudit)
if ($Mode -eq 'Restore') { throw 'Mock restore failed' }
$result = @{
    Mode = $Mode
    FolderPath = $FolderPath
    XmlPath = $XmlPath
    IncludeAudit = [bool] $IncludeAudit
    Preview = [bool] $WhatIfPreference
    ShouldProcess = $PSCmdlet.ShouldProcess('example', 'mock change')
}
Write-Output ('RESULT:' + (ConvertTo-Json -Compress -InputObject $result))
'@ | Set-Content -LiteralPath $mock -Encoding UTF8

    $powershell = (Get-Process -Id $PID).Path
    $folder = "folder's path; `$notExecuted"
    $xml = Join-Path $directory "backup's file.xml"
    $command = Get-FolderSettingsCommand -ScriptPath $mock -Mode Backup -XmlFile $xml `
        -Folder $folder -Audit $true -Preview $true
    $child = Invoke-TestCommand -PowerShell $powershell -Command $command
    if ($child.ExitCode -ne 0) { throw "Backup invocation failed: $($child.ErrorOutput)" }
    $resultLine = @($child.Output -split '\r?\n' | Where-Object { $_ -match '^RESULT:' })
    if ($resultLine.Count -ne 1) { throw "Missing invocation output: $($child.Output)" }
    $result = "$($resultLine[0])".Substring(7) | ConvertFrom-Json
    if ($result.Mode -ne 'Backup' -or $result.FolderPath -cne $folder -or
        $result.XmlPath -cne $xml -or -not $result.IncludeAudit -or -not $result.Preview -or $result.ShouldProcess) {
        throw 'Invocation did not preserve paths or options.'
    }
    if ($child.Output -match 'DEBUG:' -or $child.ErrorOutput -match 'DEBUG:') {
        throw 'Normal logging must not include a PowerShell execution trace.'
    }

    $command = Get-FolderSettingsCommand -ScriptPath $mock -Mode Backup -XmlFile $xml `
        -Folder $folder -Audit $false -Preview $false -DetailedLog $true
    $child = Invoke-TestCommand -PowerShell $powershell -Command $command
    if ($child.ExitCode -ne 0) { throw "Non-preview invocation failed: $($child.ErrorOutput)" }
    $resultLine = @($child.Output -split '\r?\n' | Where-Object { $_ -match '^RESULT:' })
    if ($resultLine.Count -ne 1) { throw "Missing invocation output: $($child.Output)" }
    $result = "$($resultLine[0])".Substring(7) | ConvertFrom-Json
    if ($result.Preview -or $result.IncludeAudit -or -not $result.ShouldProcess) {
        throw 'Non-preview invocation must run without a confirmation prompt or audit switch.'
    }
    if ($child.Output -notmatch 'DEBUG:') {
        throw 'Detailed logging must include the PowerShell execution trace.'
    }

    foreach ($detailed in @($false, $true)) {
        $command = Get-FolderSettingsCommand -ScriptPath $mock -Mode Restore -XmlFile $xml `
            -Folder '' -Audit $false -Preview $false -DetailedLog $detailed
        $child = Invoke-TestCommand -PowerShell $powershell -Command $command
        if ($child.ExitCode -eq 0 -or $child.ErrorOutput -notmatch 'Mock restore failed') {
            throw "Script errors must be reported with a nonzero exit code: $($child.ErrorOutput)"
        }
        if (([bool] ($child.Output -match 'DEBUG:')) -ne $detailed) {
            throw 'Trace output must match the detailed logging selection on failure.'
        }
    }

    $streamCommand = '1..500 | ForEach-Object { [Console]::Out.WriteLine("out-$_"); [Console]::Error.WriteLine("err-$_") }'
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($streamCommand))
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $powershell
    $info.Arguments = "-NoProfile -NonInteractive -Command `"& ([scriptblock]::Create([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$encoded'))))`""
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $script:capturedLines = New-Object 'System.Collections.Generic.List[string]'
    $script:logError = $false
    $script:process = [Diagnostics.Process]::Start($info)
    try {
        $script:stdoutTask = $script:process.StandardOutput.ReadLineAsync()
        $script:stderrTask = $script:process.StandardError.ReadLineAsync()
        $watch = [Diagnostics.Stopwatch]::StartNew()
        while (-not $script:process.HasExited -or $null -ne $script:stdoutTask -or $null -ne $script:stderrTask) {
            if ($watch.Elapsed.TotalSeconds -gt 30) { throw 'Timed out draining child process output.' }
            Read-ProcessOutput 'stdout'
            Read-ProcessOutput 'stderr'
            Start-Sleep -Milliseconds 5
        }
        if ($script:logError -or $script:process.ExitCode -ne 0 -or
            @($script:capturedLines | Where-Object { $_ -match '^stdout: out-\d+$' }).Count -ne 500 -or
            @($script:capturedLines | Where-Object { $_ -match '^stderr: err-\d+$' }).Count -ne 500) {
            throw 'The output reader did not capture both process streams completely.'
        }
    } finally {
        if (-not $script:process.HasExited) { $script:process.Kill() }
        $script:process.Dispose()
    }
    Write-Output 'FolderSettings GUI helper tests passed.'
} finally {
    Remove-Item -LiteralPath $mock -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $directory -ErrorAction SilentlyContinue
}
