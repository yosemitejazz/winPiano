# Makes a self-signed code-signing certificate for the MSIX (Publisher CN=yosemitejazz).
# Writes winPiano.pfx (keep private) and winPiano.cer (publish with releases) to -OutDir,
# and removes the certificate from the store again.
param([string]$OutDir = "$PSScriptRoot\..\..\winPiano-signing", [Parameter(Mandatory)][string]$Password)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$cert = New-SelfSignedCertificate -Type Custom -Subject 'CN=yosemitejazz' -KeyUsage DigitalSignature -FriendlyName 'winPiano' `
    -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddYears(5) `
    -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
try {
    Export-PfxCertificate -Cert $cert -FilePath "$OutDir\winPiano.pfx" -Password (ConvertTo-SecureString $Password -AsPlainText -Force) | Out-Null
    Export-Certificate -Cert $cert -FilePath "$OutDir\winPiano.cer" | Out-Null
} finally {
    Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)"
}
"Wrote $OutDir\winPiano.pfx and winPiano.cer"
