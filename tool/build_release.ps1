# Quick runner for tool/build_release.dart on Windows
param(
    [switch]$Obfuscate = $false
)

$argsList = @("run", "tool/build_release.dart")
if ($Obfuscate) {
    $argsList += "--obfuscate"
}

dart @argsList
