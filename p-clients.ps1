<#
.SYNOPSIS
Generates installation command lines for Visma PPP, PUD and PFH clients.
.DESCRIPTION
Builds command lines using the supplied customer, SQL server, version,
instance and base path. Prints the commands or writes them to a text file.
It does not run the installers.
.PARAMETER Customer
Customer name used in paths, connection names and database names.
.PARAMETER SqlServer
SQL server name for the PUD command. Default: SQL-SERVER-NAME.
.PARAMETER Version
Version used in the MSI filenames. Default: 26100.
.PARAMETER InstanceId
Instance ID used in the MSI properties and transform. Default: 1.
.PARAMETER BasePath
Base path for the client and Neptune folders. Default: C:\Visma\Programs.
.PARAMETER OutFile
Optional output file. Existing file contents are overwritten.
.EXAMPLE
.\p-clients.ps1 -Customer BIGRAM -SqlServer SQL01
.EXAMPLE
.\p-clients.ps1 -Customer BIGRAM -SqlServer SQL01 -OutFile .\client-params.txt
.NOTES
Creator: John Hammarroth
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$Customer,

    [string]$SqlServer = "SQL-SERVER-NAME",
    [string]$Version = "26100",
    [string]$InstanceId = "1",
    [string]$BasePath = "C:\Visma\Programs",
    [string]$OutFile
)

$neptune = "$BasePath\Neptune\"

$ppp = @(
    ".\PPPc_$Version.msi /qn /l*v `"PPP_Win.log`""
    "INSTALLDIR=`"$BasePath\$Customer\PPP`""
    "PERSONEC_P=`"$BasePath\$Customer\PPP\Personec_P\`""
    "ACI_NEPTUNE_CONFIGFILE_FOLDER=`"$neptune`""
    "ACI_NEPTUNE_CONNECTIONNAME=`"$Customer`""
    "APP_ODBCSOURCE=`"${Customer}_PPP`""
    "APP_SECNAME=`"$Customer`""
    "ADDSOURCE=`"Client,ClientConfig,Neptune`""
    "BIGRAM=`"$Customer`""
    "INSTANCENAME=`"$Customer`""
    "InstanceId=`"$InstanceId`""
    "TRANSFORMS=`":InstanceId$InstanceId.mst`""
    "MSINEWINSTANCE=`"$InstanceId`""
) -join " "

$pud = @(
    ".\PUDc_$Version.msi /qn /l*v `"PUD_Win.log`""
    "INSTALLDIR=`"$BasePath\$Customer\PUD`""
    "BIGRAM=`"$Customer`""
    "ACI_NEPTUNE_CONFIGFILE_FOLDER=`"$neptune`""
    "APP_SECPATH=`"$neptune`""
    "ACI_NEPTUNE_CONNECTIONNAME=`"$Customer`""
    "APP_SECNAME=`"$Customer`""
    "APP_U_SQLSERVER=`"$SqlServer`""
    "APP_U_DATABASE=`"${Customer}_PUD`""
    "APP_P_SQLSERVER=`"$SqlServer`""
    "APP_P_DATABASE=`"${Customer}_PPP`""
    "ADDLOCAL=`"Client,ClientConfig,Neptune`""
    "APP_DBMS=`"$SqlServer`""
    "INSTANCENAME=`"$Customer`""
    "InstanceId=`"$InstanceId`""
    "TRANSFORMS=`":InstanceId$InstanceId.mst`""
    "MSINEWINSTANCE=`"$InstanceId`""
) -join " "

$pfh = @(
    ".\PFHc_$Version.msi /qn /l*v `"PFH_Win.log`""
    "INSTALLDIR=`"$BasePath\$Customer\PFH`""
    "BIGRAM=`"$Customer`""
    "APP_SECPATH=`"$neptune`""
    "ACI_NEPTUNE_CONFIGFILE_FOLDER=`"$neptune`""
    "ACI_NEPTUNE_CONNECTIONNAME=`"$Customer`""
    "APP_ODBCSOURCE=`"${Customer}_PFH`""
    "APP_SECNAME=`"$Customer`""
    "ADDLOCAL=`"Client,ClientConfig,Neptune`""
    "APP_DBAPISECTION_PSF=`"${Customer}_PFH`""
    "INSTANCENAME=`"$Customer`""
    "InstanceId=`"$InstanceId`""
    "TRANSFORMS=`":InstanceId$InstanceId.mst`""
    "MSINEWINSTANCE=`"$InstanceId`""
) -join " "

$output = @("PPP", $ppp, "", "PUD", $pud, "", "PFH", $pfh)

if ($OutFile) {
    $output | Set-Content -Path $OutFile
} else {
    $output
}
