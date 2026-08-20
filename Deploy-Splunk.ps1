# 1. UPDATE THIS VARIABLE BEFORE RUNNING
$SplFilePath = "C:\Users\SWR\Downloads\splunkclouduf.spl"  # Change to where your downloaded .spl is
# --- DO NOT EDIT BELOW THIS LINE ---
$SplunkHome = "C:\Program Files\SplunkUniversalForwarder"
$AppsDir = "$SplunkHome\etc\apps"
$LocalSystemDir = "$SplunkHome\etc\system\local"
$InputsFile = "$LocalSystemDir\inputs.conf"
$UserSeedFile = "$LocalSystemDir\user-seed.conf"
# ---------------------------------------------------------
# STEP 1: Parse the Hostname (SWR_ID) from Environment Variables
# ---------------------------------------------------------
Write-Host "Reading hostname from Environment Variable SWR_ID..." -ForegroundColor Cyan
# Check the current session environment variables
$RobotName = $env:SWR_ID
# If it wasn't found in the current session, check the system-wide machine variables
if ([string]::IsNullOrWhiteSpace($RobotName)) {
    $RobotName = [Environment]::GetEnvironmentVariable("SWR_ID", "Machine")
}
if ([string]::IsNullOrWhiteSpace($RobotName)) {
    Write-Host "ERROR: SWR_ID environment variable not found. Cannot configure." -ForegroundColor Red
    Exit
} else {
    Write-Host "Hostname (SWR_ID) found: $RobotName" -ForegroundColor Green
}
# ---------------------------------------------------------
# STEP 2: Stop Splunk and Extract the App
# ---------------------------------------------------------
Write-Host "Stopping SplunkForwarder service..." -ForegroundColor Cyan
Stop-Service -Name "SplunkForwarder" -Force -ErrorAction SilentlyContinue
Write-Host "Extracting the .spl app file..." -ForegroundColor Cyan
if (Test-Path $SplFilePath) {
    tar -xf $SplFilePath -C $AppsDir
    Write-Host "App extracted successfully to $AppsDir." -ForegroundColor Green
} else {
    Write-Host "ERROR: Could not find the .spl file at $SplFilePath. Cannot configure." -ForegroundColor Red
    Exit
}
# ---------------------------------------------------------
# STEP 3: Prompt for Credentials & Configure Splunk
# ---------------------------------------------------------
if (-not (Test-Path $LocalSystemDir)) {
    New-Item -ItemType Directory -Path $LocalSystemDir | Out-Null
}
# Prompt user for credentials
Write-Host "--- Splunk Admin Credential Setup ---" -ForegroundColor Yellow
$Username = Read-Host -Prompt "Enter Splunk Admin Username"
# Prompt for password securely (masked on screen)
$SecurePassword = Read-Host -Prompt "Enter Splunk Admin Password" -AsSecureString
$BSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecurePassword)
$Password = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($BSTR)
Write-Host "Applying strict bandwidth filters and index routing to inputs.conf..." -ForegroundColor Cyan
$InputsConfig = @"
[default]
host = $RobotName
[WinEventLog://Security]
disabled = 0
index = robots_audit
whitelist = 1102,4624,4625,4720,4732
[WinEventLog://System]
disabled = 0
index = robots_audit
whitelist = 1001,1074,6008,7031,7034,7045
"@
$InputsConfig | Out-File -FilePath $InputsFile -Encoding ASCII -Force
Write-Host "Setting internal Splunk Admin credentials (user-seed.conf)..." -ForegroundColor Cyan
$SeedConfig = @"
[user_info]
USERNAME = $Username
PASSWORD = $Password
"@
$SeedConfig | Out-File -FilePath $UserSeedFile -Encoding ASCII -Force
# Clear sensitive password variable from session memory
Remove-Variable Password, BSTR, SecurePassword -ErrorAction SilentlyContinue
# ---------------------------------------------------------
# STEP 4: Restart Service
# ---------------------------------------------------------
Write-Host "Starting SplunkForwarder service..." -ForegroundColor Cyan
Start-Service -Name "SplunkForwarder"
Write-Host "Deployment Complete! Logs are now routed to the 'robots_audit' index for $RobotName." -ForegroundColor Green
