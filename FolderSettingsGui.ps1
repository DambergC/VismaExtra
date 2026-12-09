<#
.SYNOPSIS
Graphical interface for backing up and restoring local folder security and direct SMB shares.
.DESCRIPTION
Runs FolderSettings.ps1 with the selected backup or restore options. The interface
supports optional SACL backup, WhatIf previews, generated backup filenames, and
timestamped operation logs.
.EXAMPLE
.\FolderSettingsGui.ps1
.NOTES
Author: Christian Damberg
Company: Telia Cygate AB
Date: 2026-12-09
Version: 1.0
Requires Windows PowerShell 5.1 on Windows. The GUI requests administrator
privileges when it is not already running elevated. Keep FolderSettings.ps1 in
the same directory as this script.
#>
#requires -Version 5.1

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') `
            -Verb RunAs `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    } catch {
        Write-Error "Folder Settings GUI must run as administrator. $($_.Exception.Message)"
        exit 1
    }
    exit
}

$scriptPath = Join-Path $PSScriptRoot 'FolderSettings.ps1'
if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
    throw "FolderSettings.ps1 must be in the same directory as this GUI: $PSScriptRoot"
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

[xml] $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Folder Settings" Height="680" Width="780"
        MinHeight="620" MinWidth="700" WindowStartupLocation="CenterScreen">
  <Grid Margin="18">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <TextBlock Grid.Row="0" Text="Back up or restore folder security and direct SMB shares."
               FontSize="16" FontWeight="SemiBold" Margin="0,0,0,14"/>
    <StackPanel Grid.Row="1" Orientation="Horizontal" Margin="0,0,0,14">
      <RadioButton x:Name="BackupMode" Content="Backup" IsChecked="True"
                   GroupName="Mode" Margin="0,0,24,0" FontSize="14"/>
      <RadioButton x:Name="RestoreMode" Content="Restore" GroupName="Mode" FontSize="14"/>
    </StackPanel>
    <Grid Grid.Row="2" Margin="0,0,0,12">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="145"/>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <TextBlock Grid.Column="0" Text="Folder path" VerticalAlignment="Center"/>
      <Grid Grid.Column="1" MinWidth="300">
        <TextBox x:Name="FolderPath" Padding="5"/>
        <TextBlock Text="Required for backup; optional for restore" Margin="6,0"
                   VerticalAlignment="Center" Foreground="Gray" IsHitTestVisible="False">
          <TextBlock.Style>
            <Style TargetType="TextBlock">
              <Setter Property="Visibility" Value="Collapsed"/>
              <Style.Triggers>
                <DataTrigger Binding="{Binding Text, ElementName=FolderPath}" Value="">
                  <Setter Property="Visibility" Value="Visible"/>
                </DataTrigger>
              </Style.Triggers>
            </Style>
          </TextBlock.Style>
        </TextBlock>
      </Grid>
      <Button x:Name="BrowseFolder" Grid.Column="2" Content="Browse..." Margin="8,0,0,0"
              Padding="12,5"/>
    </Grid>
    <Grid Grid.Row="3" Margin="0,0,0,8">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="145"/>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <TextBlock x:Name="XmlLabel" Grid.Column="0" Text="Backup directory" VerticalAlignment="Center"/>
      <TextBox x:Name="XmlPath" Grid.Column="1" MinWidth="300" Padding="5"/>
      <Button x:Name="BrowseXml" Grid.Column="2" Content="Browse..." Margin="8,0,0,0"
              Padding="12,5"/>
    </Grid>
    <StackPanel Grid.Row="4" Margin="145,0,0,12">
      <CheckBox x:Name="IncludeAudit" Content="Include auditing (SACL) in backup"/>
      <CheckBox x:Name="WhatIf" Content="Preview only (WhatIf)" Margin="0,8,0,0"/>
      <CheckBox x:Name="DetailedLog" Content="Detailed logging (includes PowerShell execution trace)" Margin="0,8,0,0"/>
    </StackPanel>
    <Border Grid.Row="5" Background="#FFF4E5" BorderBrush="#E6B566" BorderThickness="1"
            Padding="10" Margin="0,0,0,12">
      <TextBlock x:Name="WarningText" TextWrapping="Wrap"/>
    </Border>
    <GroupBox Grid.Row="6" Header="Operation log" Margin="0,0,0,12">
      <DataGrid x:Name="Output" IsReadOnly="True" AutoGenerateColumns="False"
                CanUserAddRows="False" CanUserDeleteRows="False"
                HeadersVisibility="Column" FontFamily="Consolas"
                EnableRowVirtualization="True" ScrollViewer.HorizontalScrollBarVisibility="Auto">
        <DataGrid.Columns>
          <DataGridTextColumn Header="Time" Binding="{Binding Time}" Width="165"/>
          <DataGridTextColumn Header="Source" Binding="{Binding Source}" Width="75"/>
          <DataGridTextColumn Header="Message" Binding="{Binding Message}" Width="*">
            <DataGridTextColumn.ElementStyle>
              <Style TargetType="TextBlock">
                <Setter Property="TextWrapping" Value="Wrap"/>
              </Style>
            </DataGridTextColumn.ElementStyle>
          </DataGridTextColumn>
        </DataGrid.Columns>
      </DataGrid>
    </GroupBox>
    <Grid Grid.Row="7">
      <TextBlock x:Name="Status" VerticalAlignment="Center" Text="Ready" Margin="0,0,180,0"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="Run" Content="Run" Width="70" Padding="8,4" FontWeight="SemiBold"/>
        <Button x:Name="Close" Content="Close" Width="70" Padding="8,4" Margin="8,0,0,0"/>
      </StackPanel>
    </Grid>
  </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
foreach ($name in 'BackupMode', 'RestoreMode', 'FolderPath', 'BrowseFolder', 'XmlLabel',
        'XmlPath', 'BrowseXml', 'IncludeAudit', 'WhatIf', 'DetailedLog', 'WarningText',
        'Output', 'Status', 'Run', 'Close') {
    Set-Variable -Name $name -Value $window.FindName($name)
}

function ConvertTo-PowerShellLiteral {
    param([string] $Value)
    return "'" + $Value.Replace("'", "''") + "'"
}

function Get-NewBackupXmlPath {
    param([string] $Directory, [string] $Folder)
    if ($Folder -notmatch '^[A-Za-z]:\\.+') {
        throw 'Use an absolute local folder path to generate the backup name.'
    }
    $filename = $Folder.Substring(0, 1).ToLowerInvariant() + '-' +
        ($Folder.Substring(3).TrimEnd('\') -replace '\\', '.') + '.xml'
    return Join-Path $Directory $filename
}

function Get-FolderSettingsCommand {
    param(
        [string] $ScriptPath,
        [string] $Mode,
        [string] $XmlFile,
        [string] $Folder,
        [bool] $Audit,
        [bool] $Preview,
        [bool] $DetailedLog
    )
    @"
`$parameters = @{
    Mode = $(ConvertTo-PowerShellLiteral $Mode)
    XmlPath = $(ConvertTo-PowerShellLiteral $XmlFile)
    Confirm = `$false
    WhatIf = `$$($Preview.ToString().ToLowerInvariant())
}
$(if ($Folder) { "`$parameters.FolderPath = $(ConvertTo-PowerShellLiteral $Folder)" })
$(if ($Audit) { '$parameters.IncludeAudit = $true' })
try {
    $(if ($DetailedLog) { 'Set-PSDebug -Trace 1' })
    & $(ConvertTo-PowerShellLiteral $ScriptPath) @parameters
} catch {
    [Console]::Error.WriteLine(`$_.ToString())
    [Console]::Error.WriteLine(`$_.ScriptStackTrace)
    exit 1
} finally {
    $(if ($DetailedLog) { 'Set-PSDebug -Off' })
}
"@
}

$script:backupDirectory = $PSScriptRoot
$script:restoreXml = ''
$script:displayedMode = 'Backup'
$XmlPath.Text = $script:backupDirectory
$script:process = $null
$script:logWriter = $null
$script:logError = $false
$script:currentPreview = $false
$script:stdoutTask = $null
$script:stderrTask = $null
$script:logRows = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
$Output.ItemsSource = $script:logRows
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)

function Add-LogRow {
    param([string] $Time, [string] $Source, [string] $Message)
    if ($script:logRows.Count -ge 5000) { $script:logRows.RemoveAt(0) }
    $row = [pscustomobject]@{ Time = $Time; Source = $Source; Message = $Message }
    $script:logRows.Add($row)
    $Output.ScrollIntoView($row)
}

function Write-OperationLog {
    param([string] $Message, [string] $Source = 'GUI')
    $time = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = '[{0}] [{1}] {2}' -f $time, $Source, $Message
    if ($script:logWriter -and -not $script:logError) {
        try {
            $script:logWriter.WriteLine($line)
            $script:logWriter.Flush()
        } catch {
            $script:logError = $true
            Add-LogRow $time 'ERROR' "Cannot write the operation log: $($_.Exception.Message)"
        }
    }
    Add-LogRow $time $Source $Message
}

function Update-Mode {
    $newMode = if ($BackupMode.IsChecked) { 'Backup' } else { 'Restore' }
    if ($newMode -ne $script:displayedMode) {
        if ($script:displayedMode -eq 'Backup') {
            $script:backupDirectory = $XmlPath.Text
            $XmlPath.Text = $script:restoreXml
        } else {
            $script:restoreXml = $XmlPath.Text
            $XmlPath.Text = $script:backupDirectory
        }
        $script:displayedMode = $newMode
    }
    $IncludeAudit.IsEnabled = $newMode -eq 'Backup'
    $XmlLabel.Text = if ($newMode -eq 'Backup') { 'Backup directory' } else { 'Settings XML' }
    $WarningText.Text = if ($newMode -eq 'Backup') {
        'The XML filename is based on the folder path. Choose a directory outside the folder being backed up; existing backups are not overwritten.'
    } else {
        'Restore changes permissions throughout the folder tree: explicit child permissions and blocked inheritance are removed. Review the backup carefully. Use Preview only before applying changes.'
    }
}

$BackupMode.add_Checked({ Update-Mode })
$RestoreMode.add_Checked({ Update-Mode })

$BrowseFolder.Add_Click({
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose an existing local folder'
    if ($FolderPath.Text) { $dialog.SelectedPath = $FolderPath.Text }
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $FolderPath.Text = $dialog.SelectedPath
    }
    $dialog.Dispose()
})

$BrowseXml.Add_Click({
    if ($BackupMode.IsChecked) {
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = 'Choose a directory for backup XML files'
        if ($XmlPath.Text) { $dialog.SelectedPath = $XmlPath.Text }
        if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $XmlPath.Text = $dialog.SelectedPath
        }
        $dialog.Dispose()
    } else {
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Choose a settings backup'
        $dialog.Filter = 'XML files (*.xml)|*.xml|All files (*.*)|*.*'
        $dialog.CheckFileExists = $true
        if ($dialog.ShowDialog() -eq $true) { $XmlPath.Text = $dialog.FileName }
    }
})

function Read-ProcessOutput {
    param([string] $Stream)
    $taskName = if ($Stream -eq 'stdout') { 'stdoutTask' } else { 'stderrTask' }
    $reader = if ($Stream -eq 'stdout') {
        $script:process.StandardOutput
    } else {
        $script:process.StandardError
    }
    for ($i = 0; $i -lt 200; $i++) {
        $task = Get-Variable -Name $taskName -Scope Script -ValueOnly
        if ($null -eq $task -or -not $task.IsCompleted) { break }
        try {
            $line = $task.GetAwaiter().GetResult()
            if ($null -eq $line) {
                Set-Variable -Name $taskName -Scope Script -Value $null
                break
            }
            Write-OperationLog -Source $Stream -Message $line
            Set-Variable -Name $taskName -Scope Script -Value $reader.ReadLineAsync()
        } catch {
            Write-OperationLog "ERROR reading ${Stream}: $($_.Exception.Message)"
            $script:logError = $true
            Set-Variable -Name $taskName -Scope Script -Value $null
            break
        }
    }
}

$timer.Add_Tick({
    Read-ProcessOutput 'stdout'
    Read-ProcessOutput 'stderr'
    if ($script:process.HasExited -and $null -eq $script:stdoutTask -and $null -eq $script:stderrTask) {
        $timer.Stop()
        $exitCode = $script:process.ExitCode
        Write-OperationLog "Process finished with exit code $exitCode."
        $script:process.Dispose()
        $script:process = $null
        if ($script:logWriter) {
            try { $script:logWriter.Dispose() }
            catch {
                $script:logError = $true
                Add-LogRow (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') 'ERROR' "Cannot close operation log: $($_.Exception.Message)"
            }
            $script:logWriter = $null
        }
        $Status.Text = if ($script:logError) { 'Finished; log or output error' }
            elseif ($exitCode -eq 0 -and $script:currentPreview) { 'Preview completed; no changes made' }
            elseif ($exitCode -eq 0) { 'Completed' }
            else { "Failed (exit code $exitCode)" }
        $Run.IsEnabled = $true
        $BackupMode.IsEnabled = $true
        $RestoreMode.IsEnabled = $true
        $DetailedLog.IsEnabled = $true
    }
})

$window.Add_Closing({
    param($sender, $eventArgs)
    if ($null -ne $script:process) {
        $eventArgs.Cancel = $true
        [System.Windows.MessageBox]::Show('Wait for the operation to finish before closing.',
            'Folder Settings', [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Information) | Out-Null
    }
})

$Close.Add_Click({ $window.Close() })

$Run.Add_Click({
    $mode = if ($BackupMode.IsChecked) { 'Backup' } else { 'Restore' }
    $folder = $FolderPath.Text.Trim()
    $destination = $XmlPath.Text.Trim()
    $preview = [bool] $WhatIf.IsChecked
    $audit = $mode -eq 'Backup' -and [bool] $IncludeAudit.IsChecked
    $detailed = [bool] $DetailedLog.IsChecked
    try {
        if (-not $destination) { throw 'Select a backup directory or an XML settings file.' }
        if ($mode -eq 'Backup') {
            if (-not $folder) { throw 'Select a folder to back up.' }
            if ($destination -notmatch '^[A-Za-z]:\\' -or $folder -notmatch '^[A-Za-z]:\\') {
                throw 'Use absolute local paths for the folder and backup directory.'
            }
            $directory = [IO.Path]::GetFullPath($destination)
            $target = [IO.Path]::GetFullPath($folder).TrimEnd('\')
            $item = Get-Item -LiteralPath $target -Force -ErrorAction Stop
            if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                $target -eq [IO.Path]::GetPathRoot($item.FullName).TrimEnd('\')) {
                throw 'The target must be an existing local directory, not a volume root, junction, or symbolic link.'
            }
            if ($directory.TrimEnd('\') -eq $target -or $directory.StartsWith(
                    $target + '\', [StringComparison]::OrdinalIgnoreCase)) {
                throw 'Choose a backup directory outside the folder being backed up.'
            }
            $xmlFile = Get-NewBackupXmlPath -Directory $directory -Folder $target
            if (Test-Path -LiteralPath $xmlFile) {
                throw "Backup already exists: $xmlFile. Move or rename it, or choose another backup directory."
            }
        } else {
            $xmlFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($destination)
            if (-not (Test-Path -LiteralPath $xmlFile -PathType Leaf)) {
                throw 'The selected XML backup does not exist.'
            }
        }
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Folder Settings',
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning) | Out-Null
        return
    }
    $message = if ($mode -eq 'Restore') {
        "Restore settings from:`n$xmlFile`n`nThis changes permissions on the folder and all existing children. Continue?"
    } else {
        "Back up settings for:`n$folder`n`nGenerated XML path:`n$xmlFile`n`nContinue?"
    }
    if ($preview) { $message = "PREVIEW ONLY - no backup or restore will be performed.`n`n" + $message }
    $answer = [System.Windows.MessageBox]::Show($message, 'Confirm ' + $mode,
        [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }

    $script:logRows.Clear()
    $script:logError = $false
    $script:currentPreview = $preview
    try {
        $logDirectory = Join-Path $env:ProgramData 'FolderSettings\Logs'
        [void] [IO.Directory]::CreateDirectory($logDirectory)
        $logPath = Join-Path $logDirectory ('FolderSettings-{0}-{1}.log' -f (Get-Date -Format 'yyyy-MM-dd-HH-mm-ss'), [guid]::NewGuid().ToString('N'))
        $file = New-Object IO.FileStream($logPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        $script:logWriter = New-Object IO.StreamWriter($file, (New-Object System.Text.UTF8Encoding($false)))
        Write-OperationLog "Log file: $logPath"
        if ($mode -eq 'Restore') {
            $action = if ($preview) { 'Previewing' } else { 'Starting' }
            Write-OperationLog "$action restore of NTFS security, inherited child permissions, and SMB shares from: $xmlFile"
        } else {
            $action = if ($preview) { 'Previewing' } else { 'Starting' }
            Write-OperationLog "$action backup of folder security and SMB shares for: $folder"
            Write-OperationLog "Backup XML: $xmlFile"
        }
        if ($detailed) {
            Write-OperationLog "Mode: $mode; preview: $preview; include audit: $audit"
            Write-OperationLog "Folder: $folder"
        }
        if ($script:logError) { throw 'Could not write the operation log.' }
        if ($mode -eq 'Backup' -and -not $preview) {
            if ($detailed) { Write-OperationLog "Creating backup directory if needed: $directory" }
            [void] [IO.Directory]::CreateDirectory($directory)
        }
        if ($script:logError) { throw 'Could not write the operation log.' }

        $command = Get-FolderSettingsCommand -ScriptPath $scriptPath -Mode $mode `
            -XmlFile $xmlFile -Folder $folder -Audit $audit -Preview $preview -DetailedLog $detailed
        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = Join-Path $PSHOME 'powershell.exe'
        $startInfo.Arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command `"& ([scriptblock]::Create([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$encodedCommand'))))`""
        $startInfo.WorkingDirectory = $PSScriptRoot
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        if ($detailed) { Write-OperationLog 'Starting original FolderSettings.ps1 with execution tracing.' }
        if ($script:logError) { throw 'Could not write the operation log.' }
        $script:process = New-Object System.Diagnostics.Process
        $script:process.StartInfo = $startInfo
        if (-not $script:process.Start()) { throw 'Could not start Windows PowerShell.' }
        $script:stdoutTask = $script:process.StandardOutput.ReadLineAsync()
        $script:stderrTask = $script:process.StandardError.ReadLineAsync()
        $Status.Text = 'Running...'
        $Run.IsEnabled = $false
        $BackupMode.IsEnabled = $false
        $RestoreMode.IsEnabled = $false
        $DetailedLog.IsEnabled = $false
        $timer.Start()
    } catch {
        Write-OperationLog "ERROR: $($_.Exception.Message)"
        if ($script:process) {
            $script:process.Dispose()
            $script:process = $null
        }
        if ($script:logWriter) {
            $script:logWriter.Dispose()
            $script:logWriter = $null
        }
        $Status.Text = 'Failed'
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Folder Settings',
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
    }
})

Update-Mode
$window.ShowDialog() | Out-Null
