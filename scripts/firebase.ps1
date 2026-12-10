param([Parameter(ValueFromRemainingArguments = $true)][string[]]$FirebaseArguments)
$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path $PSScriptRoot -Parent
$toolDirectory = Join-Path $projectDirectory '.tools'
$nodeDirectory = Get-ChildItem -LiteralPath $toolDirectory -Directory -Filter 'node-v*-win-x64' | Select-Object -First 1
$firebaseCli = Join-Path $toolDirectory 'firebase/node_modules/firebase-tools/lib/bin/firebase.js'
if (!$nodeDirectory -or !(Test-Path -LiteralPath $firebaseCli)) {
    throw 'Local tools are missing. Follow docs/FIREBASE_SETUP.md to install them.'
}
$env:PATH = "$($nodeDirectory.FullName);$env:PATH"
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
& (Join-Path $nodeDirectory.FullName 'node.exe') $firebaseCli @FirebaseArguments
exit $LASTEXITCODE
