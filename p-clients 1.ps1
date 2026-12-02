# Example usage:
# .\p-clients.ps1 -Customer BIGRAM
# .\p-clients.ps1 -Customer BIGRAM -SqlServer SQL01 -OutFile ./client-params.txt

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
