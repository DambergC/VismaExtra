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
      <TextBlock Grid.Column="0" Text="Folder path (optional for restore)" VerticalAlignment="Center"/>
      <TextBox x:Name="FolderPath" Grid.Column="1" MinWidth="300" Padding="5"/>
      <Button x:Name="BrowseFolder" Grid.Column="2" Content="Browse..." Margin="8,0,0,0"
              Padding="12,5"/>
    </Grid>
    <Grid Grid.Row="3" Margin="0,0,0,8">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="145"/>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <TextBlock Grid.Column="0" Text="Settings XML" VerticalAlignment="Center"/>
      <TextBox x:Name="XmlPath" Grid.Column="1" MinWidth="300" Padding="5"/>
      <Button x:Name="BrowseXml" Grid.Column="2" Content="Browse..." Margin="8,0,0,0"
              Padding="12,5"/>
    </Grid>
    <StackPanel Grid.Row="4" Margin="145,0,0,12">
      <CheckBox x:Name="IncludeAudit" Content="Include auditing (SACL) in backup"/>
      <CheckBox x:Name="WhatIf" Content="Preview only (WhatIf)" Margin="0,8,0,0"/>
    </StackPanel>
    <Border Grid.Row="5" Background="#FFF4E5" BorderBrush="#E6B566" BorderThickness="1"
            Padding="10" Margin="0,0,0,12">
      <TextBlock x:Name="WarningText" TextWrapping="Wrap"/>
    </Border>
    <GroupBox Grid.Row="6" Header="Output" Margin="0,0,0,12">
      <TextBox x:Name="Output" IsReadOnly="True" TextWrapping="Wrap"
               VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
               FontFamily="Consolas" Padding="8"/>
    </GroupBox>
    <DockPanel Grid.Row="7">
      <TextBlock x:Name="Status" VerticalAlignment="Center" Text="Ready"/>
      <Button x:Name="Run" Content="Run" DockPanel.Dock="Right" MinWidth="110"
              Padding="18,7" FontWeight="SemiBold"/>
    </DockPanel>
  </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
foreach ($name in 'BackupMode', 'RestoreMode', 'FolderPath', 'BrowseFolder',
        'XmlPath', 'BrowseXml', 'IncludeAudit', 'WhatIf', 'WarningText',
        'Output', 'Status', 'Run') {
    Set-Variable -Name $name -Value $window.FindName($name)
}

function ConvertTo-ProcessArgument {
    param([Parameter(Mandatory = $true)][string] $Value)
    $builder = New-Object System.Text.StringBuilder
    [void] $builder.Append('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') {
            $slashes++
            continue
        }
        if ($character -eq '"') {
            [void] $builder.Append(('\' * (2 * $slashes + 1)))
            [void] $builder.Append('"')
        } else {
            if ($slashes -gt 0) {
                [void] $builder.Append(('\' * $slashes))
            }
            [void] $builder.Append($character)
        }
        $slashes = 0
    }
    if ($slashes -gt 0) {
        [void] $builder.Append(('\' * (2 * $slashes)))
    }
    [void] $builder.Append('"')
    return $builder.ToString()
}

function Update-Mode {
    $isBackup = [bool] $BackupMode.IsChecked
    $IncludeAudit.IsEnabled = $isBackup
    $WarningText.Text = if ($isBackup) {
        'Backups are saved as new files; an existing XML file is never overwritten. Keep the backup outside the folder.'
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
})

$BrowseXml.Add_Click({
    if ($BackupMode.IsChecked) {
        $dialog = New-Object Microsoft.Win32.SaveFileDialog
        $dialog.Title = 'Choose a new backup XML file'
        $dialog.Filter = 'XML files (*.xml)|*.xml|All files (*.*)|*.*'
        $dialog.DefaultExt = '.xml'
        $dialog.AddExtension = $true
        $dialog.OverwritePrompt = $false
    } else {
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Title = 'Choose a settings backup'
        $dialog.Filter = 'XML files (*.xml)|*.xml|All files (*.*)|*.*'
        $dialog.CheckFileExists = $true
    }
    if ($dialog.ShowDialog() -eq $true) {
        $XmlPath.Text = $dialog.FileName
    }
})

$worker = New-Object System.ComponentModel.BackgroundWorker
$worker.add_DoWork({
    param($sender, $eventArgs)
    $info = $eventArgs.Argument
    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $info.PowerShell
    $startInfo.Arguments = $info.Arguments
    $startInfo.WorkingDirectory = $info.WorkingDirectory
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    $output = New-Object System.Text.StringBuilder
    $outputLock = New-Object object
    $appendOutput = [System.Diagnostics.DataReceivedEventHandler] {
        param($processSender, $eventArgs)
        if ($null -ne $eventArgs.Data) {
            [System.Threading.Monitor]::Enter($outputLock)
            try { [void] $output.AppendLine($eventArgs.Data) }
            finally { [System.Threading.Monitor]::Exit($outputLock) }
        }
    }
    $process.add_OutputDataReceived($appendOutput)
    $process.add_ErrorDataReceived($appendOutput)
    if (-not $process.Start()) { throw 'Could not start Windows PowerShell.' }
    $process.BeginOutputReadLine()
    $process.BeginErrorReadLine()
    $process.WaitForExit()
    $process.WaitForExit()
    [System.Threading.Monitor]::Enter($outputLock)
    try { $text = $output.ToString() }
    finally { [System.Threading.Monitor]::Exit($outputLock) }
    $eventArgs.Result = [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = $text
    }
    $process.Dispose()
})

$worker.add_RunWorkerCompleted({
    param($sender, $eventArgs)
    $Run.IsEnabled = $true
    if ($eventArgs.Error) {
        $Status.Text = 'Failed'
        $Output.AppendText($eventArgs.Error.Exception.Message + [Environment]::NewLine)
    } elseif ($eventArgs.Result.ExitCode -eq 0) {
        $Status.Text = 'Completed'
        if ($eventArgs.Result.Output) { $Output.AppendText($eventArgs.Result.Output) }
    } else {
        $Status.Text = "Failed (exit code $($eventArgs.Result.ExitCode))"
        if ($eventArgs.Result.Output) { $Output.AppendText($eventArgs.Result.Output) }
    }
    $Output.ScrollToEnd()
})

$Run.Add_Click({
    $mode = if ($BackupMode.IsChecked) { 'Backup' } else { 'Restore' }
    $folder = $FolderPath.Text.Trim()
    $xmlFile = $XmlPath.Text.Trim()
    if (-not $xmlFile) {
        [System.Windows.MessageBox]::Show('Select an XML settings file.', 'Folder Settings',
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning) | Out-Null
        return
    }
    if ($mode -eq 'Backup' -and -not $folder) {
        [System.Windows.MessageBox]::Show('Select a folder to back up.', 'Folder Settings',
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning) | Out-Null
        return
    }
    if ($mode -eq 'Backup' -and (Test-Path -LiteralPath $xmlFile)) {
        [System.Windows.MessageBox]::Show('The selected XML file already exists. Choose a new filename; backups are never overwritten.',
            'Folder Settings', [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning) | Out-Null
        return
    }
    if ($mode -eq 'Restore' -and -not (Test-Path -LiteralPath $xmlFile -PathType Leaf)) {
        [System.Windows.MessageBox]::Show('The selected XML backup does not exist.', 'Folder Settings',
            [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning) | Out-Null
        return
    }
    $message = if ($mode -eq 'Restore') {
        "Restore settings from:`n$xmlFile`n`nThis changes permissions on the folder and all existing children. Continue?"
    } else {
        "Back up settings for:`n$folder`n`nSave a new backup to:`n$xmlFile`n`nContinue?"
    }
    $answer = [System.Windows.MessageBox]::Show($message, 'Confirm ' + $mode,
        [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }

    $arguments = @(
        '-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
        '-File', (ConvertTo-ProcessArgument $scriptPath),
        '-Mode', $mode,
        '-XmlPath', (ConvertTo-ProcessArgument $xmlFile),
        '-Confirm:$false'
    )
    if ($folder) {
        $arguments += @('-FolderPath', (ConvertTo-ProcessArgument $folder))
    }
    if ($mode -eq 'Backup' -and $IncludeAudit.IsChecked) { $arguments += '-IncludeAudit' }
    if ($WhatIf.IsChecked) { $arguments += '-WhatIf' }

    $Output.Clear()
    $Status.Text = 'Running...'
    $Run.IsEnabled = $false
    $worker.RunWorkerAsync([pscustomobject]@{
        PowerShell = Join-Path $PSHOME 'powershell.exe'
        Arguments = $arguments -join ' '
        WorkingDirectory = $PSScriptRoot
    })
})

Update-Mode
$window.ShowDialog() | Out-Null
