param([string]$Server = $env:COMPUTERNAME)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
function Invoke-Dotnet {
    & dotnet @args
    if ($LASTEXITCODE -ne 0) { throw "dotnet failed with exit code $LASTEXITCODE" }
}
$solution = Get-ChildItem -File | Where-Object { $_.Extension -in '.sln', '.slnx' }
if (@($solution).Count -ne 1) { throw 'Expected exactly one solution in this folder.' }
$solution = $solution.FullName
if (!(Test-Path -LiteralPath $solution) -or !(Test-Path '.\ApprovalFlow.API\ApprovalFlow.API.csproj')) { throw 'Extract this package into the existing solution root.' }
$env:APPROVALFLOW_TEST_SQL = "Server=$Server;Integrated Security=True;Encrypt=True;TrustServerCertificate=True;"
$env:APPROVALFLOW_TEST_SCHEMA = (Resolve-Path '.\test-assets\ApprovalFlowDB_V2_Trusted.sql').Path
$projects = @('.\ApprovalFlow.UnitTests\ApprovalFlow.UnitTests.csproj', '.\ApprovalFlow.IntegrationTests\ApprovalFlow.IntegrationTests.csproj')
foreach ($project in $projects) {
    if (!(Test-Path $project)) { throw "Missing $project" }
    $listing = & dotnet sln $solution list
    if ($LASTEXITCODE -ne 0) { throw 'Unable to list solution projects.' }
    $name = [IO.Path]::GetFileName($project)
    if (($listing -join "`n") -notmatch [regex]::Escape($name)) { Invoke-Dotnet sln $solution add $project }
}
Invoke-Dotnet restore $solution
Invoke-Dotnet build $solution --no-restore
Invoke-Dotnet test $projects[0] --no-build --logger 'trx;LogFileName=unit.trx'
Invoke-Dotnet test $projects[1] --no-build --logger 'trx;LogFileName=integration.trx'
Invoke-Dotnet list $solution package --vulnerable --include-transitive
Write-Host 'Finished. Review test summaries and NuGet vulnerability output. Run HTTP separately while API is running.'
